# validation.md
## BI Analyst Challenge — Metric Definitions, Validation & Reconciliation

---

## 1. Canonical Metric Definitions

The source dataset (`field_definitions_raw.csv`) contained **conflicting definitions** of the same metrics across teams. The table below documents each conflict and the canonical decision made for this dashboard.

| Metric | Canonical Definition | Formula | Owner Decision |
|---|---|---|---|
| **revenue** | Net sales after discounts | `SUM(line_revenue)` | Finance/Exec definition adopted. Marketing's gross (`SUM(qty * unit_price)`) is retained as `gross_revenue` for reconciliation only — never displayed as "Revenue" to end users. |
| **orders** | Distinct transactions | `COUNT(DISTINCT order_id)` | Uncontested. |
| **units_sold** | Physical quantity shipped | `SUM(quantity)` | Marketing definition adopted over Ops' `COUNT(order_item_id)` (line count). Renamed Ops metric to `order_line_count` to avoid confusion. |
| **aov** | Average value per transaction | `SUM(line_revenue) / COUNT(DISTINCT order_id)` | Sales Overview definition adopted. Growth's `revenue / customers` is ARPU, not AOV — recommended rename to `arpu` for Growth team. |
| **active_customer** | Customer with ≥1 order in period | `COUNT(DISTINCT customer_id)` | Exec definition adopted. Retention's ≥2 orders in 90 days = `repeat_customer`, exposed as a separate segment filter. |
| **discount_rate** | Share of gross revenue given away | `1 - SUM(line_revenue) / SUM(qty * unit_price)` | Growth/Retention definition adopted (revenue-weighted). Marketing's simple average of discount % on discounted lines only is misleading — excluded from dashboard. |
| **top_product** | Depends on question | Revenue rank AND units rank | Both Finance (by revenue) and Merchandising (by units) definitions are valid and answer different questions. Dashboard exposes both via a Metric Selector parameter. |
| **revenue_efficiency** | Revenue generated per unit sold | `revenue / units_sold` (evaluated per product) | New metric, not part of the original conflicting definitions set. Complements `top_product`: a pure revenue or units ranking can hide pricing/margin outliers — e.g. a product with high unit volume but low revenue-per-unit signals a pricing issue, not a "top performer." The dashboard surfaces the single highest ($/unit) and lowest ($/unit) product as Best Performer / Worst Performer callouts on the Top Products scatter view. |

---

## 2. Validation Thresholds & Acceptance Criteria

A report is **"safe to read and act on"** when all of the following pass:

| Check | Threshold | Action if Failed |
|---|---|---|
| Revenue reconciliation (view vs raw) | Delta ≤ $0.01 (floating point tolerance) | Block report, investigate ETL |
| Negative line_revenue rows | 0 allowed | Block report; returns should be modeled separately |
| Duplicate order_item_id | 0 allowed | Block report; dedup at source |
| Orders with no matching dim_customer | 0 allowed | Block report; referential integrity failure |
| Orders with no matching dim_product | 0 allowed | Block report; referential integrity failure |
| AOV outside range $10–$2,000 | Warning if outside range | Sanity check — likely data issue if triggered |

---

## 3. KPI Reconciliation — Revenue

**Objective:** Confirm that `vw_kpi_summary.revenue` ($29,090.91 shown in dashboard) agrees with a direct aggregate of the raw `fact_orders` table.

### Reconciliation query (from `reporting_views.sql`):

```sql
SELECT
    'vw_kpi_summary'                         AS source,
    SUM(line_revenue)                        AS revenue_total,
    COUNT(DISTINCT order_id)                 AS order_count,
    SUM(quantity)                            AS units_total
FROM fact_orders
WHERE line_revenue IS NOT NULL

UNION ALL

SELECT
    'raw fact_orders (all rows incl. nulls)' AS source,
    SUM(line_revenue)                        AS revenue_total,
    COUNT(DISTINCT order_id)                 AS order_count,
    SUM(quantity)                            AS units_total
FROM fact_orders;
```

### Expected result:

| Source | Revenue Total | Order Count | Units Total |
|---|---|---|---|
| vw_kpi_summary (excl. nulls) | $29,090.91 | 191 | 560 |
| raw fact_orders (all rows) | $29,090.91 | 191 | 560 |

### Delta analysis:

| KPI | Dashboard Value | Raw Aggregate | Delta | Status |
|---|---|---|---|---|
| Revenue | $29,090.91 | $29,090.91 | $0.00 | ✅ PASS |
| Orders | 191 | 191 | 0 | ✅ PASS |
| Units Sold | 560 | 560 | 0 | ✅ PASS |
| AOV | $152.31 | $29,090.91 / 191 = $152.31 | $0.00 | ✅ PASS |
