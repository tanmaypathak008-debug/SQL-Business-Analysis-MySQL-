-- =====================================================================
-- SECTION 4: ADVANCED BUSINESS QUESTIONS  (Q43-Q48)
-- =====================================================================
USE sales_db;

-- Q43. Black Friday 2017: daily orders vs trailing 7-day average
WITH daily AS (
    SELECT DATE(order_purchase_timestamp) AS d, COUNT(*) AS orders
    FROM orders
    WHERE order_purchase_timestamp >= '2017-11-01' AND order_purchase_timestamp < '2017-12-01'
    GROUP BY d
),
w AS (
    SELECT d, orders,
           AVG(orders) OVER (ORDER BY d ROWS BETWEEN 7 PRECEDING AND 1 PRECEDING) AS trailing_7d_avg
    FROM daily
)
SELECT d, orders, ROUND(trailing_7d_avg, 0) AS trailing_7d_avg,
       ROUND(100 * (orders - trailing_7d_avg) / trailing_7d_avg, 0) AS spike_pct
FROM w WHERE trailing_7d_avg IS NOT NULL
ORDER BY spike_pct DESC LIMIT 5;

-- Q44. Customer lifetime value: top 10 customers with rank and share of total
WITH clv AS (
    SELECT c.customer_unique_id, c.customer_state, COUNT(DISTINCT o.order_id) AS orders, SUM(oi.price) AS revenue
    FROM customers c JOIN orders o ON o.customer_id = c.customer_id AND o.order_status = 'delivered'
    JOIN order_items oi ON oi.order_id = o.order_id
    GROUP BY c.customer_unique_id, c.customer_state
)
SELECT RANK() OVER (ORDER BY revenue DESC) AS clv_rank, customer_unique_id, customer_state, orders,
       ROUND(revenue, 2) AS revenue,
       ROUND(100 * revenue / SUM(revenue) OVER (), 3) AS pct_of_total_revenue
FROM clv ORDER BY revenue DESC LIMIT 10;

-- Q45. Pivot with CASE: revenue by top-5 categories and year
SELECT COALESCE(p.product_category_name, 'unknown') AS category,
       ROUND(SUM(CASE WHEN YEAR(o.order_purchase_timestamp) = 2017 THEN oi.price END), 0) AS rev_2017,
       ROUND(SUM(CASE WHEN YEAR(o.order_purchase_timestamp) = 2018 THEN oi.price END), 0) AS rev_2018,
       ROUND(SUM(oi.price), 0) AS total
FROM order_items oi
JOIN orders o ON o.order_id = oi.order_id AND o.order_status = 'delivered'
JOIN products p ON p.product_id = oi.product_id
GROUP BY category ORDER BY total DESC LIMIT 5;

-- Q46. Delivery-time bands: share of orders and late-delivery rate in each band
SELECT CASE WHEN d <= 7 THEN '1) up to 7 days' WHEN d <= 14 THEN '2) 8-14 days'
            WHEN d <= 21 THEN '3) 15-21 days' ELSE '4) over 21 days' END AS delivery_band,
       COUNT(*) AS orders,
       ROUND(100 * COUNT(*) / SUM(COUNT(*)) OVER (), 1) AS pct_of_orders,
       ROUND(100 * AVG(late), 1) AS late_pct
FROM (
    SELECT DATEDIFF(order_delivered_customer_date, order_purchase_timestamp) AS d,
           (order_delivered_customer_date > order_estimated_delivery_date) AS late
    FROM orders WHERE order_status = 'delivered' AND order_delivered_customer_date IS NOT NULL
) x
GROUP BY delivery_band ORDER BY delivery_band;

-- Q47. Reusable VIEW for dashboards: order-level revenue summary
CREATE OR REPLACE VIEW v_order_summary AS
SELECT o.order_id, c.customer_unique_id, c.customer_state, o.order_status,
       o.order_purchase_timestamp AS purchased_at,
       COUNT(oi.order_item_id)  AS items,
       SUM(oi.price)            AS items_revenue,
       SUM(oi.freight_value)    AS freight
FROM orders o
JOIN customers c    ON c.customer_id = o.customer_id
LEFT JOIN order_items oi ON oi.order_id = o.order_id
GROUP BY o.order_id, c.customer_unique_id, c.customer_state, o.order_status, o.order_purchase_timestamp;

-- Q48. Using the view: top 5 states by revenue with each state's share and rank
SELECT customer_state,
       COUNT(*) AS orders, ROUND(SUM(items_revenue), 0) AS revenue,
       ROUND(100 * SUM(items_revenue) / SUM(SUM(items_revenue)) OVER (), 1) AS pct_of_revenue,
       RANK() OVER (ORDER BY SUM(items_revenue) DESC) AS state_rank
FROM v_order_summary WHERE order_status = 'delivered'
GROUP BY customer_state ORDER BY revenue DESC LIMIT 5;
