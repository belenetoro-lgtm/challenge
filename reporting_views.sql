
-- -------------------------------------------------------------
-- VIEW 1: KPI Summary (single-row totals for KPI cards)
-- Definition decisions:
--   revenue     = SUM(line_revenue)  [net of discounts, per Finance/Exec def]
--   orders      = COUNT(DISTINCT order_id)
--   units_sold  = SUM(quantity)      [physical units, not order line count]
--   aov         = revenue / orders
-- -------------------------------------------------------------
CREATE OR REPLACE VIEW vw_kpi_summary AS
SELECT
    SUM(f.line_revenue)                          AS revenue,
    COUNT(DISTINCT f.order_id)                   AS orders,
    SUM(f.quantity)                              AS units_sold,
    SUM(f.line_revenue) / COUNT(DISTINCT f.order_id) AS aov,
    -- gross revenue retained for discount_rate reconciliation
    SUM(f.quantity * f.unit_price)               AS gross_revenue,
    1 - SUM(f.line_revenue) / NULLIF(SUM(f.quantity * f.unit_price), 0) AS discount_rate
FROM fact_orders f
WHERE f.line_revenue IS NOT NULL;


-- -------------------------------------------------------------
-- VIEW 2: Revenue Trend (monthly)
-- -------------------------------------------------------------
CREATE OR REPLACE VIEW vw_revenue_trend AS
SELECT
    d.year,
    d.month,
    d.month_name,
    -- sortable period key
    d.year * 100 + d.month                       AS period_key,
    SUM(f.line_revenue)                          AS revenue,
    COUNT(DISTINCT f.order_id)                   AS orders,
    SUM(f.quantity)                              AS units_sold
FROM fact_orders f
JOIN dim_date d ON f.date_key = d.date_key
GROUP BY d.year, d.month, d.month_name
ORDER BY period_key;


-- -------------------------------------------------------------
-- VIEW 3: Revenue by Customer Segment (monthly breakdown)
-- -------------------------------------------------------------
CREATE OR REPLACE VIEW vw_revenue_by_segment AS
SELECT
    d.year,
    d.month,
    d.month_name,
    d.year * 100 + d.month                       AS period_key,
    c.segment,
    SUM(f.line_revenue)                          AS revenue,
    COUNT(DISTINCT f.order_id)                   AS orders,
    SUM(f.quantity)                              AS units_sold,
    -- share of revenue within the month
    SUM(f.line_revenue) / NULLIF(
        SUM(SUM(f.line_revenue)) OVER (PARTITION BY d.year, d.month), 0
    )                                            AS revenue_share_pct
FROM fact_orders f
JOIN dim_date     d ON f.date_key     = d.date_key
JOIN dim_customer c ON f.customer_id  = c.customer_id
GROUP BY d.year, d.month, d.month_name, c.segment
ORDER BY period_key, c.segment;


-- -------------------------------------------------------------
-- VIEW 4: Top Products by Revenue and Units Sold
-- -------------------------------------------------------------
CREATE OR REPLACE VIEW vw_top_products AS
SELECT
    p.product_id,
    p.product_name,
    p.category,
    SUM(f.line_revenue)                          AS revenue,
    SUM(f.quantity)                              AS units_sold,
    COUNT(DISTINCT f.order_id)                   AS orders,
    -- rankings (BI tool can filter to Top N using these)
    RANK() OVER (ORDER BY SUM(f.line_revenue) DESC)  AS revenue_rank,
    RANK() OVER (ORDER BY SUM(f.quantity) DESC)      AS units_rank
FROM fact_orders f
JOIN dim_product p ON f.product_id = p.product_id
GROUP BY p.product_id, p.product_name, p.category
ORDER BY revenue DESC;


-- -------------------------------------------------------------
-- VIEW 5: Revenue by Category
-- Answers: Which categories drive revenue?
-- Grain: one row per category
-- -------------------------------------------------------------
CREATE OR REPLACE VIEW vw_revenue_by_category AS
SELECT
    p.category,
    SUM(f.line_revenue)                          AS revenue,
    SUM(f.quantity)                              AS units_sold,
    COUNT(DISTINCT f.order_id)                   AS orders,
    COUNT(DISTINCT f.product_id)                 AS product_count,
    SUM(f.line_revenue) / NULLIF(SUM(f.quantity), 0) AS revenue_per_unit
FROM fact_orders f
JOIN dim_product p ON f.product_id = p.product_id
GROUP BY p.category
ORDER BY revenue DESC;


-- -------------------------------------------------------------
-- RECONCILIATION QUERY
-- -------------------------------------------------------------
SELECT
    'vw_kpi_summary'           AS source,
    SUM(line_revenue)          AS revenue_total,
    COUNT(DISTINCT order_id)   AS order_count,
    SUM(quantity)              AS units_total
FROM fact_orders
WHERE line_revenue IS NOT NULL

UNION ALL

SELECT
    'raw fact_orders (all rows incl. nulls)' AS source,
    SUM(line_revenue)          AS revenue_total,
    COUNT(DISTINCT order_id)   AS order_count,
    SUM(quantity)              AS units_total
FROM fact_orders;
