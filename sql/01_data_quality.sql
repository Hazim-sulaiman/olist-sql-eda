-- =====================================================================
-- 01_data_quality.sql — Audit before analysis: counts, keys, nulls,
-- statuses, and date coverage. No business conclusion is drawn until
-- these checks are understood.
-- =====================================================================

-- @result: table_row_counts
-- Q: How large is each table, and do row counts match the source files?
-- Technique: UNION ALL over per-table counts.
SELECT 'customers' AS table_name, COUNT(*) AS rows FROM customers
UNION ALL SELECT 'orders', COUNT(*) FROM orders
UNION ALL SELECT 'order_items', COUNT(*) FROM order_items
UNION ALL SELECT 'order_payments', COUNT(*) FROM order_payments
UNION ALL SELECT 'order_reviews', COUNT(*) FROM order_reviews
UNION ALL SELECT 'products', COUNT(*) FROM products
UNION ALL SELECT 'sellers', COUNT(*) FROM sellers
UNION ALL SELECT 'category_translation', COUNT(*) FROM category_translation
ORDER BY table_name;

-- @result: order_status_distribution
-- Q: Which order statuses exist, and how much of the data is usable revenue?
-- Technique: GROUP BY with share of total via window SUM.
SELECT order_status,
       COUNT(*) AS orders,
       ROUND(100.0 * COUNT(*) / SUM(COUNT(*)) OVER (), 2) AS pct_of_orders
FROM orders
GROUP BY order_status
ORDER BY orders DESC;

-- @result: date_coverage
-- Q: What period does the data cover, and where are the incomplete edges?
-- Technique: MIN/MAX aggregates; first/last months are partial (see 02).
SELECT MIN(order_purchase_timestamp) AS first_purchase,
       MAX(order_purchase_timestamp) AS last_purchase,
       MIN(order_delivered_customer_date) AS first_delivery,
       MAX(order_delivered_customer_date) AS last_delivery
FROM orders;

-- @result: null_profile_orders
-- Q: Where are the missing values in orders, and are they structural?
-- Technique: conditional COUNT of NULLs per column.
SELECT COUNT(*) AS orders,
       COUNT(*) - COUNT(order_approved_at) AS missing_approved_at,
       COUNT(*) - COUNT(order_delivered_carrier_date) AS missing_carrier_date,
       COUNT(*) - COUNT(order_delivered_customer_date) AS missing_delivered_date
FROM orders;

-- @result: duplicate_keys
-- Q: Are the supposed keys actually unique? (reviews are known to repeat)
-- Technique: COUNT vs COUNT DISTINCT comparison.
SELECT 'orders.order_id' AS key_checked, COUNT(*) AS rows,
       COUNT(DISTINCT order_id) AS distinct_keys FROM orders
UNION ALL
SELECT 'customers.customer_id', COUNT(*), COUNT(DISTINCT customer_id) FROM customers
UNION ALL
SELECT 'customers.customer_unique_id', COUNT(*), COUNT(DISTINCT customer_unique_id) FROM customers
UNION ALL
SELECT 'order_reviews.review_id', COUNT(*), COUNT(DISTINCT review_id) FROM order_reviews
UNION ALL
SELECT 'order_reviews.order_id', COUNT(*), COUNT(DISTINCT order_id) FROM order_reviews;

-- @result: orphan_keys
-- Q: Do foreign keys resolve, or are there orphan rows that joins would drop?
-- Technique: LEFT JOIN anti-pattern counting unmatched rows.
SELECT 'items_without_order' AS check_name, COUNT(*) AS orphans
FROM order_items i LEFT JOIN orders o USING (order_id) WHERE o.order_id IS NULL
UNION ALL
SELECT 'items_without_product', COUNT(*)
FROM order_items i LEFT JOIN products p USING (product_id) WHERE p.product_id IS NULL
UNION ALL
SELECT 'items_without_seller', COUNT(*)
FROM order_items i LEFT JOIN sellers s USING (seller_id) WHERE s.seller_id IS NULL
UNION ALL
SELECT 'payments_without_order', COUNT(*)
FROM order_payments p LEFT JOIN orders o USING (order_id) WHERE o.order_id IS NULL
UNION ALL
SELECT 'reviews_without_order', COUNT(*)
FROM order_reviews r LEFT JOIN orders o USING (order_id) WHERE o.order_id IS NULL
UNION ALL
SELECT 'orders_without_items', COUNT(*)
FROM orders o LEFT JOIN order_items i USING (order_id) WHERE i.order_id IS NULL
UNION ALL
SELECT 'orders_without_payment', COUNT(*)
FROM orders o LEFT JOIN order_payments p USING (order_id) WHERE p.order_id IS NULL;

-- @result: missing_categories
-- Q: How many products lack a category, and do all categories translate?
-- Technique: LEFT JOIN to translation table, count unmatched.
SELECT COUNT(*) AS products,
       SUM(CASE WHEN product_category_name IS NULL THEN 1 ELSE 0 END) AS missing_category,
       SUM(CASE WHEN product_category_name IS NOT NULL
                 AND t.product_category_name IS NULL THEN 1 ELSE 0 END) AS untranslated_category
FROM products p
LEFT JOIN category_translation t USING (product_category_name);
