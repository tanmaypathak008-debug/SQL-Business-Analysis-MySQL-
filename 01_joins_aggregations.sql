-- =====================================================================
-- SECTION 1: JOINS & AGGREGATIONS  (Q1-Q14)
-- Revenue = SUM(order_items.price) on delivered orders (freight excluded)
-- Data covers Sep-2016 to Oct-2018; Sep/Oct-2018 and 2016 are incomplete.
-- =====================================================================
USE sales_db;

-- Q1. How are orders distributed by status?
SELECT order_status,
       COUNT(*)                                            AS orders,
       ROUND(100 * COUNT(*) / (SELECT COUNT(*) FROM orders), 2) AS pct_of_orders
FROM orders
GROUP BY order_status
ORDER BY orders DESC;

-- Q2. Monthly revenue and order volume (complete months only)
SELECT DATE_FORMAT(o.order_purchase_timestamp, '%Y-%m') AS order_month,
       COUNT(DISTINCT o.order_id)                       AS orders,
       ROUND(SUM(oi.price), 2)                          AS revenue,
       ROUND(SUM(oi.price) / COUNT(DISTINCT o.order_id), 2) AS avg_order_value
FROM orders o
JOIN order_items oi ON oi.order_id = o.order_id
WHERE o.order_status = 'delivered'
  AND o.order_purchase_timestamp >= '2017-01-01' AND o.order_purchase_timestamp < '2018-09-01'
GROUP BY order_month
ORDER BY order_month;

-- Q3. Top 10 product categories by revenue
SELECT COALESCE(p.product_category_name, 'unknown') AS category,
       COUNT(*)                  AS items_sold,
       ROUND(SUM(oi.price), 2)   AS revenue,
       ROUND(AVG(oi.price), 2)   AS avg_price
FROM order_items oi
JOIN orders o   ON o.order_id = oi.order_id AND o.order_status = 'delivered'
JOIN products p ON p.product_id = oi.product_id
GROUP BY category
ORDER BY revenue DESC
LIMIT 10;

-- Q4. Revenue, orders and AOV by customer state
SELECT c.customer_state,
       COUNT(DISTINCT o.order_id)                           AS orders,
       ROUND(SUM(oi.price), 2)                              AS revenue,
       ROUND(SUM(oi.price) / COUNT(DISTINCT o.order_id), 2) AS avg_order_value
FROM orders o
JOIN customers c    ON c.customer_id = o.customer_id
JOIN order_items oi ON oi.order_id = o.order_id
WHERE o.order_status = 'delivered'
GROUP BY c.customer_state
ORDER BY revenue DESC;

-- Q5. Top 10 sellers by revenue
SELECT s.seller_id, s.seller_state,
       COUNT(DISTINCT oi.order_id) AS orders,
       ROUND(SUM(oi.price), 2)     AS revenue
FROM order_items oi
JOIN orders o  ON o.order_id = oi.order_id AND o.order_status = 'delivered'
JOIN sellers s ON s.seller_id = oi.seller_id
GROUP BY s.seller_id, s.seller_state
ORDER BY revenue DESC
LIMIT 10;

-- Q6. Payment method mix: orders, value and average installments
SELECT payment_type,
       COUNT(DISTINCT order_id)             AS orders,
       ROUND(SUM(payment_value), 2)         AS total_value,
       ROUND(AVG(payment_value), 2)         AS avg_payment,
       ROUND(AVG(payment_installments), 1)  AS avg_installments
FROM order_payments
GROUP BY payment_type
ORDER BY total_value DESC;

-- Q7. Average delivery time (days from purchase to customer) by state
SELECT c.customer_state,
       COUNT(*) AS delivered_orders,
       ROUND(AVG(DATEDIFF(o.order_delivered_customer_date, o.order_purchase_timestamp)), 1) AS avg_delivery_days
FROM orders o
JOIN customers c ON c.customer_id = o.customer_id
WHERE o.order_status = 'delivered' AND o.order_delivered_customer_date IS NOT NULL
GROUP BY c.customer_state
HAVING delivered_orders >= 100
ORDER BY avg_delivery_days DESC;

-- Q8. Late-delivery rate by state (delivered after the estimated date)
SELECT c.customer_state,
       COUNT(*) AS delivered_orders,
       SUM(o.order_delivered_customer_date > o.order_estimated_delivery_date) AS late_orders,
       ROUND(100 * AVG(o.order_delivered_customer_date > o.order_estimated_delivery_date), 2) AS late_pct
FROM orders o
JOIN customers c ON c.customer_id = o.customer_id
WHERE o.order_status = 'delivered' AND o.order_delivered_customer_date IS NOT NULL
GROUP BY c.customer_state
HAVING delivered_orders >= 100
ORDER BY late_pct DESC;

-- Q9. Distribution of items per order
SELECT items_in_order, COUNT(*) AS orders,
       ROUND(100 * COUNT(*) / SUM(COUNT(*)) OVER (), 2) AS pct_of_orders
FROM (SELECT order_id, COUNT(*) AS items_in_order FROM order_items GROUP BY order_id) x
GROUP BY items_in_order
ORDER BY items_in_order;

-- Q10. Products that were never sold (anti-join)
SELECT COUNT(*) AS products_never_sold
FROM products p
LEFT JOIN order_items oi ON oi.product_id = p.product_id
WHERE oi.product_id IS NULL;

-- Q11. Repeat customers: people with more than one order
SELECT c.customer_unique_id,
       COUNT(DISTINCT o.order_id) AS orders,
       ROUND(SUM(oi.price), 2)    AS lifetime_revenue
FROM customers c
JOIN orders o       ON o.customer_id = c.customer_id AND o.order_status = 'delivered'
JOIN order_items oi ON oi.order_id = o.order_id
GROUP BY c.customer_unique_id
HAVING orders > 1
ORDER BY orders DESC, lifetime_revenue DESC
LIMIT 15;

-- Q12. Categories where freight is the heaviest share of price (min 200 items)
SELECT COALESCE(p.product_category_name, 'unknown') AS category,
       COUNT(*)                                             AS items,
       ROUND(AVG(oi.freight_value), 2)                      AS avg_freight,
       ROUND(100 * SUM(oi.freight_value) / SUM(oi.price), 1) AS freight_pct_of_price
FROM order_items oi
JOIN products p ON p.product_id = oi.product_id
GROUP BY category
HAVING items >= 200
ORDER BY freight_pct_of_price DESC
LIMIT 10;

-- Q13. How often does the seller ship within the customer's own state?
SELECT CASE WHEN s.seller_state = c.customer_state THEN 'Same state' ELSE 'Cross-state' END AS shipment_type,
       COUNT(*)                         AS items,
       ROUND(AVG(oi.freight_value), 2)  AS avg_freight,
       ROUND(AVG(DATEDIFF(o.order_delivered_customer_date, o.order_purchase_timestamp)), 1) AS avg_delivery_days
FROM order_items oi
JOIN orders o    ON o.order_id = oi.order_id
JOIN customers c ON c.customer_id = o.customer_id
JOIN sellers s   ON s.seller_id = oi.seller_id
WHERE o.order_status = 'delivered' AND o.order_delivered_customer_date IS NOT NULL
GROUP BY shipment_type;

-- Q14. Orders by day of week and hour of day (when do customers buy?)
SELECT DAYNAME(order_purchase_timestamp)  AS weekday,
       DAYOFWEEK(order_purchase_timestamp) AS dow_no,
       COUNT(*)                            AS orders,
       ROUND(100 * COUNT(*) / SUM(COUNT(*)) OVER (), 1) AS pct_of_orders
FROM orders
GROUP BY weekday, dow_no
ORDER BY dow_no;
