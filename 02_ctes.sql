-- =====================================================================
-- SECTION 2: COMMON TABLE EXPRESSIONS  (Q15-Q28)
-- =====================================================================
USE sales_db;

-- Q15. Average order value by month using an order-level CTE
WITH order_totals AS (
    SELECT o.order_id, o.order_purchase_timestamp AS ts, SUM(oi.price) AS order_value
    FROM orders o JOIN order_items oi ON oi.order_id = o.order_id
    WHERE o.order_status = 'delivered'
    GROUP BY o.order_id, o.order_purchase_timestamp
)
SELECT DATE_FORMAT(ts, '%Y-%m') AS month, COUNT(*) AS orders,
       ROUND(AVG(order_value), 2) AS avg_order_value,
       ROUND(MAX(order_value), 2) AS max_order_value
FROM order_totals
WHERE ts >= '2017-01-01' AND ts < '2018-09-01'
GROUP BY month ORDER BY month;

-- Q16. Each category's share of total revenue
WITH cat_rev AS (
    SELECT COALESCE(p.product_category_name, 'unknown') AS category, SUM(oi.price) AS revenue
    FROM order_items oi
    JOIN orders o ON o.order_id = oi.order_id AND o.order_status = 'delivered'
    JOIN products p ON p.product_id = oi.product_id
    GROUP BY category
)
SELECT category, ROUND(revenue, 2) AS revenue,
       ROUND(100 * revenue / (SELECT SUM(revenue) FROM cat_rev), 2) AS pct_of_total
FROM cat_rev ORDER BY revenue DESC LIMIT 10;

-- Q17. Repeat purchase rate (people with 2+ delivered orders)
WITH per_customer AS (
    SELECT c.customer_unique_id, COUNT(DISTINCT o.order_id) AS orders
    FROM customers c JOIN orders o ON o.customer_id = c.customer_id AND o.order_status = 'delivered'
    GROUP BY c.customer_unique_id
)
SELECT COUNT(*) AS customers,
       SUM(orders > 1) AS repeat_customers,
       ROUND(100 * AVG(orders > 1), 2) AS repeat_rate_pct,
       MAX(orders) AS max_orders
FROM per_customer;

-- Q18. Monthly cohorts: customers by first-purchase month and how many returned within 90 days
WITH purchases AS (
    SELECT c.customer_unique_id, o.order_purchase_timestamp AS ts
    FROM orders o JOIN customers c ON c.customer_id = o.customer_id
    WHERE o.order_status = 'delivered'
),
first_p AS (
    SELECT customer_unique_id, MIN(ts) AS first_ts FROM purchases GROUP BY customer_unique_id
),
returned AS (
    SELECT DISTINCT f.customer_unique_id
    FROM first_p f JOIN purchases p
      ON p.customer_unique_id = f.customer_unique_id
     AND p.ts > f.first_ts AND p.ts <= DATE_ADD(f.first_ts, INTERVAL 90 DAY)
)
SELECT DATE_FORMAT(f.first_ts, '%Y-%m') AS cohort_month,
       COUNT(*) AS cohort_size,
       COUNT(r.customer_unique_id) AS returned_90d,
       ROUND(100 * COUNT(r.customer_unique_id) / COUNT(*), 2) AS retention_90d_pct
FROM first_p f LEFT JOIN returned r ON r.customer_unique_id = f.customer_unique_id
WHERE f.first_ts >= '2017-01-01' AND f.first_ts < '2018-05-01'
GROUP BY cohort_month ORDER BY cohort_month;

-- Q19. Seller reliability: late-delivery rate for sellers with 100+ delivered orders
WITH seller_orders AS (
    SELECT DISTINCT oi.seller_id, o.order_id,
           (o.order_delivered_customer_date > o.order_estimated_delivery_date) AS is_late
    FROM order_items oi JOIN orders o ON o.order_id = oi.order_id
    WHERE o.order_status = 'delivered' AND o.order_delivered_customer_date IS NOT NULL
)
SELECT seller_id, COUNT(*) AS orders, SUM(is_late) AS late_orders,
       ROUND(100 * AVG(is_late), 2) AS late_pct
FROM seller_orders GROUP BY seller_id
HAVING orders >= 100
ORDER BY late_pct DESC LIMIT 10;

-- Q20. Payment reconciliation: orders where payments differ from items + freight by more than 1 BRL
WITH item_totals AS (
    SELECT order_id, SUM(price + freight_value) AS items_total FROM order_items GROUP BY order_id
),
pay_totals AS (
    SELECT order_id, SUM(payment_value) AS paid FROM order_payments GROUP BY order_id
)
SELECT COUNT(*) AS orders_compared,
       SUM(ABS(i.items_total - p.paid) > 1) AS mismatched_orders,
       ROUND(100 * AVG(ABS(i.items_total - p.paid) > 1), 3) AS mismatch_pct
FROM item_totals i JOIN pay_totals p ON p.order_id = i.order_id;

-- Q21. Customers who spent more than the average customer
WITH customer_spend AS (
    SELECT c.customer_unique_id, SUM(oi.price) AS spend
    FROM customers c
    JOIN orders o ON o.customer_id = c.customer_id AND o.order_status = 'delivered'
    JOIN order_items oi ON oi.order_id = o.order_id
    GROUP BY c.customer_unique_id
),
avg_spend AS (SELECT AVG(spend) AS avg_spend FROM customer_spend)
SELECT COUNT(*) AS above_average_customers,
       ROUND((SELECT avg_spend FROM avg_spend), 2) AS average_spend,
       ROUND(100 * COUNT(*) / (SELECT COUNT(*) FROM customer_spend), 1) AS pct_of_customers,
       ROUND(100 * SUM(spend) / (SELECT SUM(spend) FROM customer_spend), 1) AS pct_of_revenue
FROM customer_spend, avg_spend
WHERE spend > avg_spend.avg_spend;

-- Q22. Categories growing fastest: Jan-Aug 2018 vs Jan-Aug 2017 (min 100k BRL in 2017)
WITH cat_period AS (
    SELECT COALESCE(p.product_category_name, 'unknown') AS category,
           SUM(CASE WHEN YEAR(o.order_purchase_timestamp) = 2017 THEN oi.price END) AS rev_2017,
           SUM(CASE WHEN YEAR(o.order_purchase_timestamp) = 2018 THEN oi.price END) AS rev_2018
    FROM order_items oi
    JOIN orders o ON o.order_id = oi.order_id AND o.order_status = 'delivered'
    JOIN products p ON p.product_id = oi.product_id
    WHERE MONTH(o.order_purchase_timestamp) BETWEEN 1 AND 8
      AND YEAR(o.order_purchase_timestamp) IN (2017, 2018)
    GROUP BY category
)
SELECT category, ROUND(rev_2017, 0) AS rev_2017, ROUND(rev_2018, 0) AS rev_2018,
       ROUND(100 * (rev_2018 - rev_2017) / rev_2017, 1) AS growth_pct
FROM cat_period
WHERE rev_2017 >= 100000
ORDER BY growth_pct DESC LIMIT 10;

-- Q23. Recursive CTE: build a month calendar and find months with no orders
WITH RECURSIVE months AS (
    SELECT DATE('2016-09-01') AS m
    UNION ALL
    SELECT DATE_ADD(m, INTERVAL 1 MONTH) FROM months WHERE m < '2018-10-01'
)
SELECT DATE_FORMAT(m.m, '%Y-%m') AS month, COUNT(o.order_id) AS orders
FROM months m
LEFT JOIN orders o ON o.order_purchase_timestamp >= m.m
                  AND o.order_purchase_timestamp < DATE_ADD(m.m, INTERVAL 1 MONTH)
GROUP BY m.m
HAVING orders < 100
ORDER BY m.m;

-- Q24. Pareto: how many categories generate 80% of revenue?
WITH cat_rev AS (
    SELECT COALESCE(p.product_category_name, 'unknown') AS category, SUM(oi.price) AS revenue
    FROM order_items oi
    JOIN orders o ON o.order_id = oi.order_id AND o.order_status = 'delivered'
    JOIN products p ON p.product_id = oi.product_id
    GROUP BY category
),
cum AS (
    SELECT category, revenue,
           100 * SUM(revenue) OVER (ORDER BY revenue DESC) / SUM(revenue) OVER () AS cum_pct
    FROM cat_rev
)
SELECT COUNT(*) AS categories_for_80pct, (SELECT COUNT(*) FROM cat_rev) AS total_categories
FROM cum
WHERE cum_pct - 100 * revenue / (SELECT SUM(revenue) FROM cat_rev) < 80;

-- Q25. Seller concentration: revenue share of the top 10% of sellers
WITH seller_rev AS (
    SELECT oi.seller_id, SUM(oi.price) AS revenue
    FROM order_items oi JOIN orders o ON o.order_id = oi.order_id AND o.order_status = 'delivered'
    GROUP BY oi.seller_id
),
bucketed AS (SELECT seller_id, revenue, NTILE(10) OVER (ORDER BY revenue DESC) AS decile FROM seller_rev)
SELECT decile, COUNT(*) AS sellers, ROUND(SUM(revenue), 0) AS revenue,
       ROUND(100 * SUM(revenue) / SUM(SUM(revenue)) OVER (), 1) AS pct_of_revenue
FROM bucketed GROUP BY decile ORDER BY decile;

-- Q26. State delivery performance versus the national average
WITH state_perf AS (
    SELECT c.customer_state,
           AVG(DATEDIFF(o.order_delivered_customer_date, o.order_purchase_timestamp)) AS avg_days,
           COUNT(*) AS orders
    FROM orders o JOIN customers c ON c.customer_id = o.customer_id
    WHERE o.order_status = 'delivered' AND o.order_delivered_customer_date IS NOT NULL
    GROUP BY c.customer_state
),
national AS (
    SELECT AVG(DATEDIFF(order_delivered_customer_date, order_purchase_timestamp)) AS nat_days
    FROM orders WHERE order_status = 'delivered' AND order_delivered_customer_date IS NOT NULL
)
SELECT s.customer_state, s.orders, ROUND(s.avg_days, 1) AS avg_days,
       ROUND(n.nat_days, 1) AS national_avg_days,
       ROUND(s.avg_days - n.nat_days, 1) AS diff_days
FROM state_perf s CROSS JOIN national n
WHERE s.orders >= 100
ORDER BY diff_days DESC LIMIT 10;

-- Q27. Products bought by many different customers but priced above their category average
WITH prod AS (
    SELECT p.product_id, p.product_category_name AS cat,
           COUNT(DISTINCT c.customer_unique_id) AS buyers, AVG(oi.price) AS avg_price
    FROM order_items oi
    JOIN orders o ON o.order_id = oi.order_id AND o.order_status = 'delivered'
    JOIN customers c ON c.customer_id = o.customer_id
    JOIN products p ON p.product_id = oi.product_id
    GROUP BY p.product_id, p.product_category_name
),
cat_avg AS (SELECT cat, AVG(avg_price) AS cat_avg_price FROM prod GROUP BY cat)
SELECT pr.product_id, pr.cat AS category, pr.buyers,
       ROUND(pr.avg_price, 2) AS avg_price, ROUND(ca.cat_avg_price, 2) AS category_avg_price
FROM prod pr JOIN cat_avg ca ON ca.cat = pr.cat
WHERE pr.buyers >= 50 AND pr.avg_price > ca.cat_avg_price
ORDER BY pr.buyers DESC LIMIT 10;

-- Q28. Orders paid in installments: share of orders and value by number of installments
WITH pay AS (
    SELECT order_id, MAX(payment_installments) AS inst, SUM(payment_value) AS value
    FROM order_payments WHERE payment_type = 'credit_card' GROUP BY order_id
)
SELECT CASE WHEN inst = 1 THEN '1 (upfront)' WHEN inst <= 3 THEN '2-3'
            WHEN inst <= 6 THEN '4-6' ELSE '7+' END AS installment_band,
       COUNT(*) AS orders, ROUND(AVG(value), 2) AS avg_order_value,
       ROUND(100 * COUNT(*) / SUM(COUNT(*)) OVER (), 1) AS pct_of_card_orders
FROM pay GROUP BY installment_band ORDER BY MIN(inst);
