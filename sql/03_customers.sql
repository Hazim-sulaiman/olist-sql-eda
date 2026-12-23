-- =====================================================================
-- 03_customers.sql — Who buys, how often, and where.
-- CRITICAL: customer_id is regenerated for every order; the person is
-- customer_unique_id. All repeat-purchase logic uses the latter.
-- =====================================================================

-- @result: repeat_purchase
-- Q: How many customers ever buy twice?
-- Technique: aggregate orders per customer_unique_id, then bucket.
WITH per_customer AS (
    SELECT c.customer_unique_id, COUNT(DISTINCT o.order_id) AS orders
    FROM customers c
    JOIN orders o USING (customer_id)
    WHERE o.order_status NOT IN ('canceled', 'unavailable')
    GROUP BY c.customer_unique_id
)
SELECT COUNT(*) AS unique_customers,
       SUM(CASE WHEN orders = 1 THEN 1 ELSE 0 END) AS one_time_buyers,
       SUM(CASE WHEN orders >= 2 THEN 1 ELSE 0 END) AS repeat_buyers,
       ROUND(100.0 * SUM(CASE WHEN orders >= 2 THEN 1 ELSE 0 END) / COUNT(*), 2)
           AS repeat_rate_pct,
       ROUND(AVG(orders), 3) AS avg_orders_per_customer
FROM per_customer;

-- @result: orders_by_state
-- Q: Where are customers concentrated, and does AOV differ by state?
-- Technique: join customers->orders->items, share via window SUM.
SELECT c.customer_state AS state,
       COUNT(DISTINCT c.customer_unique_id) AS customers,
       COUNT(DISTINCT o.order_id) AS orders,
       ROUND(SUM(i.price), 2) AS revenue_brl,
       ROUND(SUM(i.price) / COUNT(DISTINCT o.order_id), 2) AS aov_brl,
       ROUND(100.0 * SUM(i.price) / SUM(SUM(i.price)) OVER (), 2) AS pct_of_revenue
FROM customers c
JOIN orders o USING (customer_id)
JOIN order_items i USING (order_id)
WHERE o.order_status NOT IN ('canceled', 'unavailable')
GROUP BY state
ORDER BY revenue_brl DESC;

-- @result: top_cities
-- Q: Which cities generate the most revenue?
-- Technique: GROUP BY city/state with RANK window, top 15.
WITH city_sales AS (
    SELECT c.customer_city AS city, c.customer_state AS state,
           COUNT(DISTINCT o.order_id) AS orders,
           SUM(i.price) AS revenue
    FROM customers c
    JOIN orders o USING (customer_id)
    JOIN order_items i USING (order_id)
    WHERE o.order_status NOT IN ('canceled', 'unavailable')
    GROUP BY city, state
)
SELECT RANK() OVER (ORDER BY revenue DESC) AS rank,
       city, state, orders, ROUND(revenue, 2) AS revenue_brl
FROM city_sales
ORDER BY revenue DESC
LIMIT 15;

-- @result: rfm_segments
-- Q: How do customers segment by recency, frequency, and monetary value?
-- Technique: NTILE(5) quintile scoring in a CTE, then segment counts.
-- Recency is measured against the last purchase date in the dataset.
WITH per_customer AS (
    SELECT c.customer_unique_id,
           MAX(o.order_purchase_timestamp) AS last_purchase,
           COUNT(DISTINCT o.order_id) AS frequency,
           SUM(i.price) AS monetary
    FROM customers c
    JOIN orders o USING (customer_id)
    JOIN order_items i USING (order_id)
    WHERE o.order_status NOT IN ('canceled', 'unavailable')
    GROUP BY c.customer_unique_id
),
scored AS (
    SELECT *,
           NTILE(5) OVER (ORDER BY last_purchase) AS recency_score,
           NTILE(5) OVER (ORDER BY frequency, monetary) AS frequency_score,
           NTILE(5) OVER (ORDER BY monetary) AS monetary_score
    FROM per_customer
)
SELECT CASE
           WHEN recency_score >= 4 AND monetary_score >= 4 THEN 'Champions'
           WHEN recency_score >= 4 THEN 'Recent buyers'
           WHEN recency_score <= 2 AND monetary_score >= 4 THEN 'At risk (was valuable)'
           WHEN recency_score <= 2 THEN 'Lapsed'
           ELSE 'Core'
       END AS segment,
       COUNT(*) AS customers,
       ROUND(AVG(frequency), 2) AS avg_orders,
       ROUND(AVG(monetary), 2) AS avg_spend_brl,
       ROUND(SUM(monetary), 2) AS segment_revenue_brl
FROM scored
GROUP BY segment
ORDER BY segment_revenue_brl DESC;

-- @result: cohort_retention
-- Q: Do monthly acquisition cohorts come back in later months?
-- Technique: first-order month per customer (MIN window via CTE),
-- then repeat orders by months-since-first-order.
WITH first_order AS (
    SELECT c.customer_unique_id,
           DATE_TRUNC('month', MIN(o.order_purchase_timestamp)) AS cohort_month
    FROM customers c JOIN orders o USING (customer_id)
    WHERE o.order_status NOT IN ('canceled', 'unavailable')
    GROUP BY c.customer_unique_id
),
activity AS (
    SELECT f.cohort_month,
           DATE_DIFF('month', f.cohort_month,
                     DATE_TRUNC('month', o.order_purchase_timestamp)) AS months_since_first,
           COUNT(DISTINCT c.customer_unique_id) AS active_customers
    FROM first_order f
    JOIN customers c USING (customer_unique_id)
    JOIN orders o USING (customer_id)
    WHERE o.order_status NOT IN ('canceled', 'unavailable')
    GROUP BY f.cohort_month, months_since_first
),
cohort_size AS (
    SELECT cohort_month, COUNT(*) AS customers FROM first_order GROUP BY cohort_month
)
SELECT CAST(a.cohort_month AS DATE) AS cohort_month,
       s.customers AS cohort_customers,
       a.months_since_first,
       a.active_customers,
       ROUND(100.0 * a.active_customers / s.customers, 2) AS pct_active
FROM activity a
JOIN cohort_size s USING (cohort_month)
WHERE a.cohort_month >= DATE '2017-01-01'
  AND a.cohort_month <  DATE '2018-06-01'
  AND a.months_since_first <= 6
ORDER BY a.cohort_month, a.months_since_first;
