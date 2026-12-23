-- =====================================================================
-- 06_payments.sql — How customers pay, and whether payments reconcile
-- with item totals. An order can have several payment rows (vouchers,
-- split tenders), so payments are aggregated per order before comparing.
-- =====================================================================

-- @result: payment_type_mix
-- Q: Which payment methods do customers use?
-- Technique: GROUP BY payment_type with value share window.
SELECT payment_type,
       COUNT(*) AS payment_rows,
       COUNT(DISTINCT order_id) AS orders,
       ROUND(SUM(payment_value), 2) AS total_paid_brl,
       ROUND(100.0 * SUM(payment_value) / SUM(SUM(payment_value)) OVER (), 2)
           AS pct_of_value,
       ROUND(AVG(payment_value), 2) AS avg_payment_brl
FROM order_payments
GROUP BY payment_type
ORDER BY total_paid_brl DESC;

-- @result: installments_behavior
-- Q: How heavily do credit-card customers use installments?
-- Technique: installment buckets with average ticket size.
SELECT CASE
           WHEN payment_installments = 1 THEN '1x (no installments)'
           WHEN payment_installments BETWEEN 2 AND 3 THEN '2-3x'
           WHEN payment_installments BETWEEN 4 AND 6 THEN '4-6x'
           WHEN payment_installments BETWEEN 7 AND 10 THEN '7-10x'
           WHEN payment_installments >= 11 THEN '11x+'
           ELSE '0 (anomaly)'
       END AS installment_band,
       MIN(payment_installments) AS band_floor,
       COUNT(*) AS payments,
       ROUND(100.0 * COUNT(*) / SUM(COUNT(*)) OVER (), 2) AS pct_of_card_payments,
       ROUND(AVG(payment_value), 2) AS avg_payment_brl,
       ROUND(SUM(payment_value), 2) AS total_paid_brl
FROM order_payments
WHERE payment_type = 'credit_card'
GROUP BY installment_band
ORDER BY band_floor;

-- @result: installments_vs_ticket
-- Q: Do bigger tickets get split into more installments?
-- Technique: AVG installments by payment-value band (CASE).
SELECT CASE
           WHEN payment_value < 50 THEN 'Under R$50'
           WHEN payment_value < 100 THEN 'R$50-100'
           WHEN payment_value < 200 THEN 'R$100-200'
           WHEN payment_value < 500 THEN 'R$200-500'
           ELSE 'R$500+'
       END AS ticket_band,
       MIN(payment_value) AS band_floor,
       COUNT(*) AS card_payments,
       ROUND(AVG(payment_installments), 2) AS avg_installments,
       ROUND(100.0 * AVG(CASE WHEN payment_installments > 1 THEN 1 ELSE 0 END), 2)
           AS pct_using_installments
FROM order_payments
WHERE payment_type = 'credit_card'
GROUP BY ticket_band
ORDER BY band_floor;

-- @result: payment_reconciliation
-- Q: Do payments reconcile with item price + freight per order?
-- Technique: per-order CTEs on both sides, FULL OUTER JOIN, difference bands.
WITH item_totals AS (
    SELECT order_id, SUM(price) + SUM(freight_value) AS items_plus_freight
    FROM order_items GROUP BY order_id
),
payment_totals AS (
    SELECT order_id, SUM(payment_value) AS paid
    FROM order_payments GROUP BY order_id
),
joined AS (
    SELECT COALESCE(i.order_id, p.order_id) AS order_id,
           i.items_plus_freight, p.paid,
           p.paid - i.items_plus_freight AS difference
    FROM item_totals i
    FULL OUTER JOIN payment_totals p USING (order_id)
)
SELECT CASE
           WHEN items_plus_freight IS NULL THEN 'Payment without items'
           WHEN paid IS NULL THEN 'Items without payment'
           WHEN ABS(difference) <= 0.01 THEN 'Reconciled (<= R$0.01)'
           WHEN difference > 0 THEN 'Paid more than items+freight'
           ELSE 'Paid less than items+freight'
       END AS reconciliation,
       COUNT(*) AS orders,
       ROUND(100.0 * COUNT(*) / SUM(COUNT(*)) OVER (), 2) AS pct_of_orders,
       ROUND(AVG(difference), 2) AS avg_difference_brl,
       ROUND(SUM(difference), 2) AS total_difference_brl
FROM joined
GROUP BY reconciliation
ORDER BY orders DESC;

-- @result: multi_payment_orders
-- Q: How often is an order split across multiple payment rows/types?
-- Technique: per-order payment count and distinct types.
WITH per_order AS (
    SELECT order_id, COUNT(*) AS payment_rows,
           COUNT(DISTINCT payment_type) AS payment_types
    FROM order_payments GROUP BY order_id
)
SELECT payment_rows,
       COUNT(*) AS orders,
       ROUND(100.0 * COUNT(*) / SUM(COUNT(*)) OVER (), 2) AS pct_of_orders,
       SUM(CASE WHEN payment_types > 1 THEN 1 ELSE 0 END) AS mixed_type_orders
FROM per_order
GROUP BY payment_rows
ORDER BY payment_rows;
