# design_process.md
## BI Analyst Challenge
---

## 1. Translating Business Questions into Reporting Requirements
This is how I turned each requirement into a clear specification:

### Q1: "Which products are the top performers in terms of sales volume and revenue?"

| Dimension | Decision |
|---|---|
| **Grain** | One row per product, aggregated across the full period |
| **"Top performer"** | This could be ambiguous, so it's resolved by exposing **both** revenue rank and units rank via a Metric Selector parameter (dropdown: Revenue / Units Sold). |
| **"Top N"** | Set to Top 10 by default (conventional BI standard; enough to see the story without overwhelming). Parameter is ready for stakeholder to adjust. |
| **Filter** | No date filter applied by default so is filtering the full period performance. Dashboard date filter propagates here when user applies it. |
| **Volume vs revenue correlation** | Added a second view — a scatter plot (Units Sold vs Revenue, one point per product) — because a ranked bar chart alone hides the relationship between the two metrics. A product can sell a lot of units at a low price (high volume, low revenue) or the reverse, and that combination is exactly what the stakeholder question is asking about. The scatter highlights the single product with the best revenue-per-unit ("Best Performer") and the single product with the worst ("Worst Performer"), calculated automatically from the data rather than picked by hand — so the callout stays correct if the data changes. |

### Q2: "How is revenue trending over time, and how does it break down by customer segment?"

| Dimension | Decision |
|---|---|
| **Grain (trend)** | Monthly, because daily is too noisy for 6 months of data; quarterly collapses too much signal. |
| **Grain (segment)** | Month × Segment: 100% stacked bar to show share shift over time, not just absolute values. Share is more actionable than absolute when segments grow together. |
| **"Customer segment"** | Used `dim_customer.segment` field: Consumer / Corporate / Home Office. This is the only segmentation available in the schema. A richer segmentation (e.g. by region) would require additional modeling. |
| **Revenue definition** | `SUM(line_revenue)`: net of discounts. See `validation.md` for full conflict resolution. |

---

## 2. Assumptions

- **All data is 2024.** No year-over-year comparison is possible with this dataset. YoY would be the first thing to add with a second year of data.
- **AOV denominator = orders, not customers.** `revenue / COUNT(DISTINCT order_id)` — the standard definition. Growth team's `revenue / customers` (ARPU) is a different metric, not an alternative AOV.
- **Segment is static.** A customer's segment is assumed not to change over time (Type 1 SCD). If segments can change, the join with dim_customer needs to use the correct segment for that date.

---

## 3. Dashboard Design Decisions

- **KPI strip first**: gives the reader the headline numbers before they see the detail. Standard executive dashboard convention.
- **Revenue Trend left, Segment right**: trend answers "what happened" (chronological read = left to right); segment breakdown answers "who drove it" (context after the trend).
- **100% stacked bar for segment**: chosen over absolute stacked bar because the business question is about _composition_ ("how does it break down"), not absolute contribution. Easier to spot share shifts (e.g. Corporate dominating March at 57%).
- **Removed the treemap for Revenue by Category.** A treemap is good at showing relative size, but with only 3-4 categories, a simple bar chart shows the same information more clearly, and it was using a different color palette than the rest of the dashboard, which looked inconsistent. Time was better spent on the scatter view instead, since it answers the business question more directly.
- **Metric Selector parameter on Top 10 Products**: one chart answers both "top by revenue" and "top by units" without duplicating the view. Reduces dashboard clutter.
- **Scatter + Best/Worst Performer callout cards**: the two cards below the scatter surface the single best and worst product by revenue-per-unit as plain text (not chart annotations), colored green/orange to match a semantic "good/needs attention" meaning rather than the categorical palette used elsewhere. This intentionally breaks from the main color palette so these two callouts read as flags, not as another data series.
- **Color palette**: Tableau default categorical palette for the main charts (Trend, Segment, Top Products bar); green/orange reserved specifically for the Best/Worst Performer cards as described above.

---

## 4. SQL Design Decisions

- **Views, not CTEs in a single query**: views are the right handoff boundary with data engineering. A DE can swap the underlying table, add a partition, or optimize without touching BI logic.
- **NULLIF denominators**: prevents division-by-zero on AOV and discount_rate without hiding the error (returns NULL, which surfaces visibly in the dashboard rather than silently returning 0 or infinity).
- **Window function for revenue_share_pct**: computed in SQL rather than in Tableau to make the business logic explicit and testable outside the BI tool.
- **Reconciliation query included**: the last query in `reporting_views.sql` is not a view but a validation query, runnable by a DE or QA analyst to confirm the view matches raw source totals.

---

## 5. Stretch: Canonical Data Dictionary

Resolved from `field_definitions_raw.csv`

| Metric | Canonical Name | Formula | Retired Aliases | Notes |
|---|---|---|---|---|
| revenue | `net_revenue` | `SUM(line_revenue)` | `revenue` (Marketing gross def) | Marketing's gross is now `gross_revenue` |
| net_revenue (post-returns) | `net_revenue_after_returns` | `SUM(line_revenue) - returns` | — | Not computable until returns table exists |
| aov | `aov` | `SUM(line_revenue) / COUNT(DISTINCT order_id)` | — | Growth's version renamed to `arpu` |
| active_customer | `active_customer` | `COUNT(DISTINCT customer_id)` with ≥1 order | — | Retention's version renamed to `repeat_customer` |
| units_sold | `units_sold` | `SUM(quantity)` | `order_line_count` (Ops) | Ops metric retained as `order_line_count` |
| top_product | `top_product_by_revenue` / `top_product_by_units` | `RANK() OVER revenue` / `RANK() OVER units` | `top_product` (ambiguous) | Two separate metrics, not one |
| discount_rate | `discount_rate` | `1 - SUM(line_revenue)/SUM(qty*unit_price)` | AVG(discount_pct) WHERE >0 (Marketing) | Revenue-weighted is correct; Marketing version biased |
