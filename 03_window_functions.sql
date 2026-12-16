-- =====================================================================
-- SECTION 3: WINDOW FUNCTIONS  (Q29-Q42)
-- =====================================================================
USE sales_db;

-- Q29. Rank categories by revenue: ROW_NUMBER vs RANK vs DENSE_RANK
WITH cat_rev AS (
    SELECT COALESCE(p.product_category_name, 'unknown') AS category,
           ROUND(SUM(oi.price)) AS revenue
    FROM order_items oi
    JOIN orders o ON o.order_id = oi.order_id AND o.order_status = 'delivered'
    JOIN products p ON p.product_id = oi.product_id
    GROUP BY category
)
SELECT category, revenue,
       ROW_NUMBER() OVER (ORDER BY revenue DESC) AS row_no,
       RANK()       OVER (ORDER BY revenue DESC) AS rnk,
       DENSE_RANK() OVER (ORDER BY revenue DESC) AS dense_rnk
FROM cat_rev ORDER BY revenue DESC LIMIT 10;

-- Q30. Top 3 products by revenue within each of the 5 biggest categories
WITH prod_rev AS (
    SELECT p.product_category_name AS cat, oi.product_id, SUM(oi.price) AS revenue
    FROM order_items oi
    JOIN orders o ON o.order_id = oi.order_id AND o.order_status = 'delivered'
    JOIN products p ON p.product_id = oi.product_id
    GROUP BY p.product_category_name, oi.product_id
),
ranked AS (
    SELECT cat, product_id, revenue,
           ROW_NUMBER() OVER (PARTITION BY cat ORDER BY revenue DESC) AS rn,
           SUM(revenue) OVER (PARTITION BY cat) AS cat_total
    FROM prod_rev
)
SELECT cat AS category, rn AS rank_in_category, product_id,
       ROUND(revenue, 2) AS revenue, ROUND(100 * revenue / cat_total, 1) AS pct_of_category
FROM ranked
WHERE rn <= 3 AND cat IN ('health_beauty', 'watches_gifts', 'bed_bath_table', 'sports_leisure', 'computers_accessories')
ORDER BY category, rn;

-- Q31. Month-over-month revenue growth (LAG)
WITH monthly AS (
    SELECT DATE_FORMAT(o.order_purchase_timestamp, '%Y-%m') AS month, SUM(oi.price) AS revenue
    FROM orders o JOIN order_items oi ON oi.order_id = o.order_id
    WHERE o.order_status = 'delivered'
      AND o.order_purchase_timestamp >= '2017-01-01' AND o.order_purchase_timestamp < '2018-09-01'
    GROUP BY month
)
SELECT month, ROUND(revenue, 0) AS revenue,
       ROUND(LAG(revenue) OVER (ORDER BY month), 0) AS prev_month,
       ROUND(100 * (revenue - LAG(revenue) OVER (ORDER BY month)) / LAG(revenue) OVER (ORDER BY month), 1) AS mom_growth_pct
FROM monthly ORDER BY month;

-- Q32. Year-over-year growth for Jan-Aug (self-join on month, robust to calendar gaps)
WITH monthly AS (
    SELECT DATE_FORMAT(o.order_purchase_timestamp, '%Y-%m-01') AS m, SUM(oi.price) AS revenue
    FROM orders o JOIN order_items oi ON oi.order_id = o.order_id
    WHERE o.order_status = 'delivered' GROUP BY m
)
SELECT DATE_FORMAT(cur.m, '%b') AS month, ROUND(prev.revenue, 0) AS rev_2017, ROUND(cur.revenue, 0) AS rev_2018,
       ROUND(100 * (cur.revenue - prev.revenue) / prev.revenue, 1) AS yoy_growth_pct
FROM monthly cur JOIN monthly prev ON prev.m = DATE_SUB(cur.m, INTERVAL 1 YEAR)
WHERE YEAR(cur.m) = 2018 AND MONTH(cur.m) <= 8
ORDER BY cur.m;

-- Q33. Running (cumulative) revenue by month
WITH monthly AS (
    SELECT DATE_FORMAT(o.order_purchase_timestamp, '%Y-%m') AS month, SUM(oi.price) AS revenue
    FROM orders o JOIN order_items oi ON oi.order_id = o.order_id
    WHERE o.order_status = 'delivered'
      AND o.order_purchase_timestamp >= '2017-01-01' AND o.order_purchase_timestamp < '2018-09-01'
    GROUP BY month
)
SELECT month, ROUND(revenue, 0) AS revenue,
       ROUND(SUM(revenue) OVER (ORDER BY month), 0) AS running_total
FROM monthly ORDER BY month;

-- Q34. 3-month moving average to smooth seasonality
WITH monthly AS (
    SELECT DATE_FORMAT(o.order_purchase_timestamp, '%Y-%m') AS month, SUM(oi.price) AS revenue
    FROM orders o JOIN order_items oi ON oi.order_id = o.order_id
    WHERE o.order_status = 'delivered'
      AND o.order_purchase_timestamp >= '2017-01-01' AND o.order_purchase_timestamp < '2018-09-01'
    GROUP BY month
)
SELECT month, ROUND(revenue, 0) AS revenue,
       ROUND(AVG(revenue) OVER (ORDER BY month ROWS BETWEEN 2 PRECEDING AND CURRENT ROW), 0) AS moving_avg_3m
FROM monthly ORDER BY month;

-- Q35. Payment type share within each month (partitioned SUM)
WITH pay AS (
    SELECT DATE_FORMAT(o.order_purchase_timestamp, '%Y-%m') AS month, p.payment_type, SUM(p.payment_value) AS value
    FROM order_payments p JOIN orders o ON o.order_id = p.order_id
    WHERE o.order_status = 'delivered'
      AND o.order_purchase_timestamp >= '2018-03-01' AND o.order_purchase_timestamp < '2018-09-01'
    GROUP BY month, p.payment_type
)
SELECT month, payment_type, ROUND(value, 0) AS value,
       ROUND(100 * value / SUM(value) OVER (PARTITION BY month), 1) AS pct_of_month
FROM pay ORDER BY month, value DESC;

-- Q36. Average days between a repeat customer's consecutive orders (LAG)
WITH seq AS (
    SELECT c.customer_unique_id, o.order_purchase_timestamp AS ts,
           LAG(o.order_purchase_timestamp) OVER (PARTITION BY c.customer_unique_id ORDER BY o.order_purchase_timestamp) AS prev_ts
    FROM orders o JOIN customers c ON c.customer_id = o.customer_id
    WHERE o.order_status = 'delivered'
)
SELECT COUNT(*) AS repeat_orders,
       ROUND(AVG(DATEDIFF(ts, prev_ts)), 1) AS avg_days_between_orders,
       SUM(DATEDIFF(ts, prev_ts) = 0) AS same_day_orders,
       SUM(DATEDIFF(ts, prev_ts) BETWEEN 1 AND 30) AS within_30_days
FROM seq WHERE prev_ts IS NOT NULL;

-- Q37. First and most recent order value per repeat customer (FIRST_VALUE / LAST_VALUE)
WITH ord AS (
    SELECT c.customer_unique_id, o.order_id, o.order_purchase_timestamp AS ts, SUM(oi.price) AS value
    FROM orders o JOIN customers c ON c.customer_id = o.customer_id
    JOIN order_items oi ON oi.order_id = o.order_id
    WHERE o.order_status = 'delivered'
    GROUP BY c.customer_unique_id, o.order_id, o.order_purchase_timestamp
),
w AS (
    SELECT customer_unique_id, ts, value,
           FIRST_VALUE(value) OVER (PARTITION BY customer_unique_id ORDER BY ts) AS first_value_,
           LAST_VALUE(value)  OVER (PARTITION BY customer_unique_id ORDER BY ts
                                    ROWS BETWEEN UNBOUNDED PRECEDING AND UNBOUNDED FOLLOWING) AS last_value_,
           ROW_NUMBER() OVER (PARTITION BY customer_unique_id ORDER BY ts) AS rn,
           COUNT(*) OVER (PARTITION BY customer_unique_id) AS n_orders
    FROM ord
)
SELECT COUNT(*) AS repeat_customers,
       ROUND(AVG(first_value_), 2) AS avg_first_order,
       ROUND(AVG(last_value_), 2)  AS avg_latest_order,
       ROUND(100 * AVG(last_value_ > first_value_), 1) AS pct_spending_more_over_time
FROM w WHERE rn = 1 AND n_orders > 1;

-- Q38. Customer spend deciles (NTILE): who drives the revenue?
WITH spend AS (
    SELECT c.customer_unique_id, SUM(oi.price) AS spend
    FROM customers c JOIN orders o ON o.customer_id = c.customer_id AND o.order_status = 'delivered'
    JOIN order_items oi ON oi.order_id = o.order_id
    GROUP BY c.customer_unique_id
),
spend_dec AS (SELECT spend, NTILE(10) OVER (ORDER BY spend DESC) AS decile FROM spend)
SELECT decile, COUNT(*) AS customers, ROUND(MIN(spend), 0) AS min_spend, ROUND(MAX(spend), 0) AS max_spend,
       ROUND(100 * SUM(spend) / SUM(SUM(spend)) OVER (), 1) AS pct_of_revenue,
       ROUND(100 * SUM(SUM(spend)) OVER (ORDER BY decile) / SUM(SUM(spend)) OVER (), 1) AS cumulative_pct
FROM spend_dec GROUP BY decile ORDER BY decile;

-- Q39. Top 3 sellers in each of the 6 biggest seller states (DENSE_RANK)
WITH seller_rev AS (
    SELECT s.seller_state, s.seller_id, SUM(oi.price) AS revenue
    FROM order_items oi JOIN orders o ON o.order_id = oi.order_id AND o.order_status = 'delivered'
    JOIN sellers s ON s.seller_id = oi.seller_id
    GROUP BY s.seller_state, s.seller_id
),
ranked AS (
    SELECT seller_state, seller_id, revenue,
           DENSE_RANK() OVER (PARTITION BY seller_state ORDER BY revenue DESC) AS state_rank,
           SUM(revenue) OVER (PARTITION BY seller_state) AS state_total
    FROM seller_rev
)
SELECT seller_state, state_rank, seller_id, ROUND(revenue, 0) AS revenue,
       ROUND(100 * revenue / state_total, 1) AS pct_of_state
FROM ranked
WHERE state_rank <= 3 AND seller_state IN ('SP', 'PR', 'MG', 'RJ', 'SC', 'RS')
ORDER BY seller_state, state_rank;

-- Q40. Order value percentiles (PERCENT_RANK / CUME_DIST) at selected cut-offs
WITH ov AS (
    SELECT o.order_id, SUM(oi.price) AS value
    FROM orders o JOIN order_items oi ON oi.order_id = o.order_id WHERE o.order_status = 'delivered'
    GROUP BY o.order_id
),
pr AS (SELECT value, CUME_DIST() OVER (ORDER BY value) AS cd FROM ov)
SELECT ROUND(MIN(CASE WHEN cd >= .50 THEN value END), 2) AS median,
       ROUND(MIN(CASE WHEN cd >= .75 THEN value END), 2) AS p75,
       ROUND(MIN(CASE WHEN cd >= .90 THEN value END), 2) AS p90,
       ROUND(MIN(CASE WHEN cd >= .99 THEN value END), 2) AS p99,
       ROUND(MAX(value), 2) AS max_order
FROM pr;

-- Q41. Peak revenue month for each year (ROW_NUMBER per partition)
WITH monthly AS (
    SELECT YEAR(o.order_purchase_timestamp) AS yr, MONTH(o.order_purchase_timestamp) AS mth, SUM(oi.price) AS revenue
    FROM orders o JOIN order_items oi ON oi.order_id = o.order_id
    WHERE o.order_status = 'delivered' GROUP BY yr, mth
),
ranked AS (SELECT yr, mth, revenue, ROW_NUMBER() OVER (PARTITION BY yr ORDER BY revenue DESC) AS rn FROM monthly)
SELECT yr, mth AS peak_month, ROUND(revenue, 0) AS revenue FROM ranked WHERE rn = 1 ORDER BY yr;

-- Q42. Gap to the state's top seller (MAX OVER) for sellers in SP with 100+ orders
WITH seller_rev AS (
    SELECT s.seller_id, s.seller_state, COUNT(DISTINCT oi.order_id) AS orders, SUM(oi.price) AS revenue
    FROM order_items oi JOIN orders o ON o.order_id = oi.order_id AND o.order_status = 'delivered'
    JOIN sellers s ON s.seller_id = oi.seller_id
    GROUP BY s.seller_id, s.seller_state
)
SELECT seller_id, orders, ROUND(revenue, 0) AS revenue,
       ROUND(MAX(revenue) OVER (PARTITION BY seller_state) - revenue, 0) AS gap_to_top_seller,
       ROUND(100 * revenue / MAX(revenue) OVER (PARTITION BY seller_state), 1) AS pct_of_top_seller
FROM seller_rev WHERE seller_state = 'SP' AND orders >= 100
ORDER BY revenue DESC LIMIT 10;
