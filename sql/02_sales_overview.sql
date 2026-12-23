-- =====================================================================
-- 02_sales_overview.sql — Revenue, orders, and average order value.
-- Revenue definition: SUM(order_items.price) for orders whose status is
-- not canceled/unavailable. Freight is reported separately, never mixed
-- into revenue. The reliable trend window is 2017-01..2018-08:
-- 2016 is a launch stub and Sep-Oct 2018 are incomplete in the extract.
-- =====================================================================

-- @result: revenue_headline
-- Q: What are total revenue, orders, items, and AOV over the whole period?
-- Technique: CTE pre-aggregating items per order, then summary aggregates.
WITH order_totals AS (
    SELECT o.order_id,
           SUM(i.price) AS revenue,
           SUM(i.freight_value) AS freight,
           COUNT(*) AS items
    FROM orders o
    JOIN order_items i USING (order_id)
    WHERE o.order_status NOT IN ('canceled', 'unavailable')
    GROUP BY o.order_id
)
SELECT COUNT(*) AS orders_with_items,
       SUM(items) AS items_sold,
       ROUND(SUM(revenue), 2) AS total_revenue_brl,
       ROUND(SUM(freight), 2) AS total_freight_brl,
       ROUND(AVG(revenue), 2) AS avg_order_value_brl,
       ROUND(100.0 * SUM(freight) / SUM(revenue), 2) AS freight_pct_of_revenue
FROM order_totals;

-- @result: monthly_sales
-- Q: How do orders, revenue, and AOV evolve month by month?
-- Technique: DATE_TRUNC grouping + LAG window for month-over-month growth.
WITH monthly AS (
    SELECT DATE_TRUNC('month', o.order_purchase_timestamp) AS month,
           COUNT(DISTINCT o.order_id) AS orders,
           SUM(i.price) AS revenue,
           SUM(i.price) / COUNT(DISTINCT o.order_id) AS aov
    FROM orders o
    JOIN order_items i USING (order_id)
    WHERE o.order_status NOT IN ('canceled', 'unavailable')
    GROUP BY month
)
SELECT CAST(month AS DATE) AS month,
       orders,
       ROUND(revenue, 2) AS revenue_brl,
       ROUND(aov, 2) AS aov_brl,
       ROUND(100.0 * (revenue - LAG(revenue) OVER (ORDER BY month))
             / LAG(revenue) OVER (ORDER BY month), 2) AS revenue_mom_pct
FROM monthly
ORDER BY month;

-- @result: quarterly_growth
-- Q: What is the underlying growth once monthly noise is smoothed?
-- Technique: DATE_TRUNC('quarter') + LAG for quarter-over-quarter growth,
-- restricted to complete quarters inside the reliable window.
WITH quarterly AS (
    SELECT DATE_TRUNC('quarter', o.order_purchase_timestamp) AS quarter,
           COUNT(DISTINCT o.order_id) AS orders,
           SUM(i.price) AS revenue
    FROM orders o
    JOIN order_items i USING (order_id)
    WHERE o.order_status NOT IN ('canceled', 'unavailable')
      AND o.order_purchase_timestamp >= DATE '2017-01-01'
      AND o.order_purchase_timestamp <  DATE '2018-07-01'
    GROUP BY quarter
)
SELECT CAST(quarter AS DATE) AS quarter_start,
       orders,
       ROUND(revenue, 2) AS revenue_brl,
       ROUND(100.0 * (revenue - LAG(revenue) OVER (ORDER BY quarter))
             / LAG(revenue) OVER (ORDER BY quarter), 2) AS revenue_qoq_pct
FROM quarterly
ORDER BY quarter;

-- @result: weekday_seasonality
-- Q: Which weekdays drive orders and revenue?
-- Technique: EXTRACT(DOW) grouping with share-of-total window.
SELECT CASE EXTRACT(DOW FROM o.order_purchase_timestamp)
           WHEN 0 THEN 'Sunday' WHEN 1 THEN 'Monday' WHEN 2 THEN 'Tuesday'
           WHEN 3 THEN 'Wednesday' WHEN 4 THEN 'Thursday' WHEN 5 THEN 'Friday'
           ELSE 'Saturday' END AS weekday,
       EXTRACT(DOW FROM o.order_purchase_timestamp) AS dow,
       COUNT(DISTINCT o.order_id) AS orders,
       ROUND(SUM(i.price), 2) AS revenue_brl,
       ROUND(100.0 * COUNT(DISTINCT o.order_id)
             / SUM(COUNT(DISTINCT o.order_id)) OVER (), 2) AS pct_of_orders
FROM orders o
JOIN order_items i USING (order_id)
WHERE o.order_status NOT IN ('canceled', 'unavailable')
  AND o.order_purchase_timestamp >= DATE '2017-01-01'
  AND o.order_purchase_timestamp <  DATE '2018-09-01'
GROUP BY weekday, dow
ORDER BY dow;

-- @result: items_per_order
-- Q: Do customers buy single items or baskets?
-- Technique: per-order item count in a CTE, then distribution.
WITH per_order AS (
    SELECT o.order_id, COUNT(*) AS items
    FROM orders o JOIN order_items i USING (order_id)
    WHERE o.order_status NOT IN ('canceled', 'unavailable')
    GROUP BY o.order_id
)
SELECT items AS items_in_order,
       COUNT(*) AS orders,
       ROUND(100.0 * COUNT(*) / SUM(COUNT(*)) OVER (), 2) AS pct_of_orders
FROM per_order
GROUP BY items
ORDER BY items;
