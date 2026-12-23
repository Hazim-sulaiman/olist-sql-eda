-- =====================================================================
-- 05_delivery_reviews.sql — Delivery performance and customer reviews.
-- Delivered orders only. One review per order is kept (the latest),
-- because order_reviews contains duplicate rows per order.
-- =====================================================================

-- @result: delivery_time_distribution
-- Q: How long does delivery actually take?
-- Technique: DATE_DIFF day counts + percentile aggregates (quantile_cont).
WITH delivered AS (
    SELECT DATE_DIFF('day', order_purchase_timestamp,
                     order_delivered_customer_date) AS delivery_days,
           DATE_DIFF('day', order_estimated_delivery_date,
                     order_delivered_customer_date) AS days_vs_estimate
    FROM orders
    WHERE order_status = 'delivered'
      AND order_delivered_customer_date IS NOT NULL
)
SELECT COUNT(*) AS delivered_orders,
       ROUND(AVG(delivery_days), 2) AS avg_delivery_days,
       MEDIAN(delivery_days) AS median_delivery_days,
       QUANTILE_CONT(delivery_days, 0.9) AS p90_delivery_days,
       MAX(delivery_days) AS max_delivery_days,
       ROUND(100.0 * AVG(CASE WHEN days_vs_estimate > 0 THEN 1 ELSE 0 END), 2)
           AS late_pct,
       ROUND(AVG(CASE WHEN days_vs_estimate > 0 THEN days_vs_estimate END), 2)
           AS avg_days_late_when_late,
       ROUND(AVG(CASE WHEN days_vs_estimate <= 0 THEN -days_vs_estimate END), 2)
           AS avg_days_early_when_early
FROM delivered;

-- @result: review_score_distribution
-- Q: How satisfied are customers overall?
-- Technique: deduplicate reviews with ROW_NUMBER (latest per order),
-- then score distribution with share window.
WITH latest_review AS (
    SELECT order_id, review_score,
           ROW_NUMBER() OVER (PARTITION BY order_id
                              ORDER BY review_creation_date DESC) AS rn
    FROM order_reviews
)
SELECT review_score,
       COUNT(*) AS reviews,
       ROUND(100.0 * COUNT(*) / SUM(COUNT(*)) OVER (), 2) AS pct_of_reviews
FROM latest_review
WHERE rn = 1
GROUP BY review_score
ORDER BY review_score;

-- @result: delay_vs_review_score
-- Q: Does late delivery actually hurt review scores?
-- Technique: CASE delay bands joined to deduplicated reviews.
WITH latest_review AS (
    SELECT order_id, review_score,
           ROW_NUMBER() OVER (PARTITION BY order_id
                              ORDER BY review_creation_date DESC) AS rn
    FROM order_reviews
),
delivered AS (
    SELECT o.order_id,
           DATE_DIFF('day', o.order_estimated_delivery_date,
                     o.order_delivered_customer_date) AS days_vs_estimate,
           DATE_DIFF('day', o.order_purchase_timestamp,
                     o.order_delivered_customer_date) AS delivery_days
    FROM orders o
    WHERE o.order_status = 'delivered'
      AND o.order_delivered_customer_date IS NOT NULL
)
SELECT CASE
           WHEN d.days_vs_estimate <= -7 THEN '7+ days early'
           WHEN d.days_vs_estimate < 0 THEN '1-6 days early'
           WHEN d.days_vs_estimate = 0 THEN 'On estimate day'
           WHEN d.days_vs_estimate <= 3 THEN '1-3 days late'
           WHEN d.days_vs_estimate <= 7 THEN '4-7 days late'
           ELSE '8+ days late'
       END AS delay_band,
       MIN(d.days_vs_estimate) AS band_floor,
       COUNT(*) AS reviewed_orders,
       ROUND(AVG(d.delivery_days), 2) AS avg_delivery_days,
       ROUND(AVG(r.review_score), 3) AS avg_review_score,
       ROUND(100.0 * AVG(CASE WHEN r.review_score <= 2 THEN 1 ELSE 0 END), 2)
           AS pct_low_score_1_2
FROM delivered d
JOIN latest_review r ON r.order_id = d.order_id AND r.rn = 1
GROUP BY delay_band
ORDER BY band_floor;

-- @result: late_rate_by_state
-- Q: Which customer states suffer the worst delivery performance?
-- Technique: state aggregates over delivered orders, minimum-volume filter.
SELECT c.customer_state AS state,
       COUNT(*) AS delivered_orders,
       ROUND(AVG(DATE_DIFF('day', o.order_purchase_timestamp,
                           o.order_delivered_customer_date)), 2) AS avg_delivery_days,
       ROUND(100.0 * AVG(CASE WHEN o.order_delivered_customer_date
                                    > o.order_estimated_delivery_date
                              THEN 1 ELSE 0 END), 2) AS late_pct
FROM orders o
JOIN customers c USING (customer_id)
WHERE o.order_status = 'delivered'
  AND o.order_delivered_customer_date IS NOT NULL
GROUP BY state
HAVING COUNT(*) >= 500
ORDER BY late_pct DESC;

-- @result: freight_vs_review
-- Q: Do high freight charges relative to item price hurt satisfaction?
-- Technique: freight-to-price ratio bands via CASE on per-order aggregates.
WITH latest_review AS (
    SELECT order_id, review_score,
           ROW_NUMBER() OVER (PARTITION BY order_id
                              ORDER BY review_creation_date DESC) AS rn
    FROM order_reviews
),
order_value AS (
    SELECT order_id, SUM(price) AS price, SUM(freight_value) AS freight
    FROM order_items GROUP BY order_id
)
SELECT CASE
           WHEN v.freight / v.price < 0.10 THEN 'Freight <10% of price'
           WHEN v.freight / v.price < 0.25 THEN 'Freight 10-25%'
           WHEN v.freight / v.price < 0.50 THEN 'Freight 25-50%'
           WHEN v.freight / v.price < 1.00 THEN 'Freight 50-100%'
           ELSE 'Freight exceeds price'
       END AS freight_band,
       MIN(v.freight / v.price) AS band_floor,
       COUNT(*) AS reviewed_orders,
       ROUND(AVG(r.review_score), 3) AS avg_review_score
FROM order_value v
JOIN orders o USING (order_id)
JOIN latest_review r ON r.order_id = v.order_id AND r.rn = 1
WHERE o.order_status = 'delivered' AND v.price > 0
GROUP BY freight_band
ORDER BY band_floor;
