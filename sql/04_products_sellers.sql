-- =====================================================================
-- 04_products_sellers.sql — What sells, and who sells it.
-- Category names are translated to English; untranslated/missing
-- categories are kept and labelled, never silently dropped.
-- =====================================================================

-- @result: top_categories
-- Q: Which product categories drive revenue, and how concentrated is it?
-- Technique: join items->products->translation; running-total window
-- over revenue share gives the cumulative concentration curve.
WITH category_sales AS (
    SELECT COALESCE(t.product_category_name_english,
                    p.product_category_name, '(missing category)') AS category,
           COUNT(*) AS items_sold,
           COUNT(DISTINCT i.order_id) AS orders,
           SUM(i.price) AS revenue,
           AVG(i.price) AS avg_item_price,
           AVG(i.freight_value) AS avg_freight
    FROM order_items i
    JOIN orders o USING (order_id)
    JOIN products p USING (product_id)
    LEFT JOIN category_translation t USING (product_category_name)
    WHERE o.order_status NOT IN ('canceled', 'unavailable')
    GROUP BY category
)
SELECT RANK() OVER (ORDER BY revenue DESC) AS rank,
       category, items_sold, orders,
       ROUND(revenue, 2) AS revenue_brl,
       ROUND(100.0 * revenue / SUM(revenue) OVER (), 2) AS pct_of_revenue,
       ROUND(100.0 * SUM(revenue) OVER (ORDER BY revenue DESC)
             / SUM(revenue) OVER (), 2) AS cumulative_pct,
       ROUND(avg_item_price, 2) AS avg_item_price_brl,
       ROUND(avg_freight, 2) AS avg_freight_brl
FROM category_sales
ORDER BY revenue DESC
LIMIT 20;

-- @result: top_sellers
-- Q: Who are the biggest sellers, and how concentrated is supply?
-- Technique: seller aggregates with RANK; share of revenue via window.
WITH seller_sales AS (
    SELECT i.seller_id, s.seller_state, s.seller_city,
           COUNT(*) AS items_sold,
           COUNT(DISTINCT i.order_id) AS orders,
           SUM(i.price) AS revenue
    FROM order_items i
    JOIN orders o USING (order_id)
    JOIN sellers s USING (seller_id)
    WHERE o.order_status NOT IN ('canceled', 'unavailable')
    GROUP BY i.seller_id, s.seller_state, s.seller_city
)
SELECT RANK() OVER (ORDER BY revenue DESC) AS rank,
       seller_id, seller_state, seller_city, items_sold, orders,
       ROUND(revenue, 2) AS revenue_brl,
       ROUND(100.0 * revenue / SUM(revenue) OVER (), 3) AS pct_of_revenue
FROM seller_sales
ORDER BY revenue DESC
LIMIT 15;

-- @result: seller_concentration
-- Q: What share of revenue do the top 1% / 5% / 10% of sellers control?
-- Technique: ROW_NUMBER + COUNT windows to bucket sellers by percentile.
WITH seller_sales AS (
    SELECT i.seller_id, SUM(i.price) AS revenue
    FROM order_items i JOIN orders o USING (order_id)
    WHERE o.order_status NOT IN ('canceled', 'unavailable')
    GROUP BY i.seller_id
),
ranked AS (
    SELECT revenue,
           ROW_NUMBER() OVER (ORDER BY revenue DESC) AS rn,
           COUNT(*) OVER () AS total_sellers,
           SUM(revenue) OVER () AS total_revenue
    FROM seller_sales
)
SELECT total_sellers,
       ROUND(100.0 * SUM(CASE WHEN rn <= total_sellers * 0.01 THEN revenue ELSE 0 END)
             / MAX(total_revenue), 2) AS top_1pct_revenue_share,
       ROUND(100.0 * SUM(CASE WHEN rn <= total_sellers * 0.05 THEN revenue ELSE 0 END)
             / MAX(total_revenue), 2) AS top_5pct_revenue_share,
       ROUND(100.0 * SUM(CASE WHEN rn <= total_sellers * 0.10 THEN revenue ELSE 0 END)
             / MAX(total_revenue), 2) AS top_10pct_revenue_share,
       ROUND(100.0 * SUM(CASE WHEN rn > total_sellers * 0.50 THEN revenue ELSE 0 END)
             / MAX(total_revenue), 2) AS bottom_half_revenue_share
FROM ranked
GROUP BY total_sellers;

-- @result: sellers_by_state
-- Q: Where are sellers located versus where customers are?
-- Technique: state aggregates; compare with orders_by_state in 03.
SELECT s.seller_state AS state,
       COUNT(DISTINCT s.seller_id) AS sellers,
       COUNT(*) AS items_sold,
       ROUND(SUM(i.price), 2) AS revenue_brl,
       ROUND(100.0 * SUM(i.price) / SUM(SUM(i.price)) OVER (), 2) AS pct_of_revenue
FROM order_items i
JOIN orders o USING (order_id)
JOIN sellers s USING (seller_id)
WHERE o.order_status NOT IN ('canceled', 'unavailable')
GROUP BY state
ORDER BY revenue_brl DESC;

-- @result: price_bands
-- Q: At what price points do items actually sell?
-- Technique: CASE banding of item price with revenue share window.
SELECT CASE
           WHEN i.price < 50 THEN 'Under R$50'
           WHEN i.price < 100 THEN 'R$50-100'
           WHEN i.price < 200 THEN 'R$100-200'
           WHEN i.price < 500 THEN 'R$200-500'
           WHEN i.price < 1000 THEN 'R$500-1000'
           ELSE 'R$1000+'
       END AS price_band,
       MIN(i.price) AS band_floor,
       COUNT(*) AS items_sold,
       ROUND(SUM(i.price), 2) AS revenue_brl,
       ROUND(100.0 * COUNT(*) / SUM(COUNT(*)) OVER (), 2) AS pct_of_items,
       ROUND(100.0 * SUM(i.price) / SUM(SUM(i.price)) OVER (), 2) AS pct_of_revenue
FROM order_items i
JOIN orders o USING (order_id)
WHERE o.order_status NOT IN ('canceled', 'unavailable')
GROUP BY price_band
ORDER BY band_floor;
