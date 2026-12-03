-- =====================================================================
--  03_analysis.sql — SQL-аудит інтернет-магазину (Olist, PostgreSQL)
--
--  Домовленості для всіх запитів:
--   • враховуються лише замовлення зі статусом 'delivered';
--   • виручка = SUM(order_items.price), тобто вартість товарів без доставки;
--   • покупець = customer_unique_id (customer_id новий у кожному замовленні);
--   • для динаміки беремо повні місяці 2017-01 … 2018-08
--     (2016 рік і вересень–жовтень 2018 мають майже порожні дані).
-- =====================================================================


-- ---------------------------------------------------------------------
-- Q1. Загальні KPI магазину
-- Бізнес-питання: який масштаб бізнесу — виручка, замовлення, покупці, середній чек?
-- ---------------------------------------------------------------------
WITH order_totals AS (
    SELECT o.order_id,
           c.customer_unique_id,
           SUM(oi.price)  AS order_revenue,
           COUNT(*)       AS items
    FROM orders o
    JOIN customers   c  ON c.customer_id = o.customer_id
    JOIN order_items oi ON oi.order_id   = o.order_id
    WHERE o.order_status = 'delivered'
    GROUP BY o.order_id, c.customer_unique_id
)
SELECT COUNT(*)                                   AS orders,
       COUNT(DISTINCT customer_unique_id)         AS customers,
       ROUND(SUM(order_revenue), 0)               AS revenue_brl,
       ROUND(AVG(order_revenue), 2)               AS avg_order_value,
       ROUND(AVG(items), 2)                       AS avg_items_per_order
FROM order_totals;


-- ---------------------------------------------------------------------
-- Q2. Динаміка виручки по місяцях
-- Бізнес-питання: як росте магазин і чи є сезонність?
-- ---------------------------------------------------------------------
SELECT DATE_TRUNC('month', o.order_purchase_timestamp)::date AS month,
       COUNT(DISTINCT o.order_id)                            AS orders,
       ROUND(SUM(oi.price), 0)                               AS revenue_brl
FROM orders o
JOIN order_items oi ON oi.order_id = o.order_id
WHERE o.order_status = 'delivered'
  AND o.order_purchase_timestamp >= '2017-01-01'
  AND o.order_purchase_timestamp <  '2018-09-01'
GROUP BY 1
ORDER BY 1;


-- ---------------------------------------------------------------------
-- Q3. Зростання виручки місяць до місяця (MoM)
-- Бізнес-питання: у які місяці був стрибок або просідання?
-- ---------------------------------------------------------------------
WITH monthly AS (
    SELECT DATE_TRUNC('month', o.order_purchase_timestamp)::date AS month,
           SUM(oi.price)                                         AS revenue
    FROM orders o
    JOIN order_items oi ON oi.order_id = o.order_id
    WHERE o.order_status = 'delivered'
      AND o.order_purchase_timestamp >= '2017-01-01'
      AND o.order_purchase_timestamp <  '2018-09-01'
    GROUP BY 1
)
SELECT month,
       ROUND(revenue, 0)                                   AS revenue_brl,
       ROUND(LAG(revenue) OVER (ORDER BY month), 0)        AS prev_month_brl,
       ROUND(100.0 * (revenue - LAG(revenue) OVER (ORDER BY month))
                   / LAG(revenue) OVER (ORDER BY month), 1) AS mom_growth_pct
FROM monthly
ORDER BY month;


-- ---------------------------------------------------------------------
-- Q4. Топ-10 штатів за виручкою та їхня частка в загальній сумі
-- Бізнес-питання: наскільки бізнес залежить від кількох регіонів?
-- ---------------------------------------------------------------------
WITH state_revenue AS (
    SELECT c.customer_state AS state,
           SUM(oi.price)    AS revenue
    FROM orders o
    JOIN customers   c  ON c.customer_id = o.customer_id
    JOIN order_items oi ON oi.order_id   = o.order_id
    WHERE o.order_status = 'delivered'
    GROUP BY c.customer_state
)
SELECT state,
       ROUND(revenue, 0)                                              AS revenue_brl,
       ROUND(100.0 * revenue / SUM(revenue) OVER (), 1)               AS share_pct,
       ROUND(100.0 * SUM(revenue) OVER (ORDER BY revenue DESC)
                   / SUM(revenue) OVER (), 1)                         AS cumulative_share_pct
FROM state_revenue
ORDER BY revenue DESC
LIMIT 10;


-- ---------------------------------------------------------------------
-- Q5. Топ-3 категорії товарів у кожному з 5 найбільших штатів
-- Бізнес-питання: чи відрізняється попит у різних регіонах?
-- ---------------------------------------------------------------------
WITH top_states AS (
    SELECT c.customer_state
    FROM orders o
    JOIN customers   c  ON c.customer_id = o.customer_id
    JOIN order_items oi ON oi.order_id   = o.order_id
    WHERE o.order_status = 'delivered'
    GROUP BY c.customer_state
    ORDER BY SUM(oi.price) DESC
    LIMIT 5
),
category_revenue AS (
    SELECT c.customer_state AS state,
           COALESCE(t.product_category_name_english,
                    p.product_category_name, 'unknown') AS category,
           SUM(oi.price)                                AS revenue
    FROM orders o
    JOIN customers   c  ON c.customer_id = o.customer_id
    JOIN order_items oi ON oi.order_id   = o.order_id
    JOIN products    p  ON p.product_id  = oi.product_id
    LEFT JOIN product_category_name_translation t
           ON t.product_category_name = p.product_category_name
    WHERE o.order_status = 'delivered'
      AND c.customer_state IN (SELECT customer_state FROM top_states)
    GROUP BY 1, 2
),
ranked AS (
    SELECT state, category, revenue,
           ROW_NUMBER() OVER (PARTITION BY state ORDER BY revenue DESC) AS rn
    FROM category_revenue
)
SELECT state, rn AS rank, category, ROUND(revenue, 0) AS revenue_brl
FROM ranked
WHERE rn <= 3
ORDER BY state, rn;


-- ---------------------------------------------------------------------
-- Q6. Сегментація покупців за сумою покупок (High / Medium / Low)
-- Бізнес-питання: яку частку виручки дають найцінніші клієнти?
-- Межі сегментів беремо з даних: 80-й і 50-й перцентилі витрат.
-- ---------------------------------------------------------------------
WITH customer_spend AS (
    SELECT c.customer_unique_id,
           SUM(oi.price) AS total_spent
    FROM orders o
    JOIN customers   c  ON c.customer_id = o.customer_id
    JOIN order_items oi ON oi.order_id   = o.order_id
    WHERE o.order_status = 'delivered'
    GROUP BY c.customer_unique_id
),
thresholds AS (
    SELECT PERCENTILE_CONT(0.8) WITHIN GROUP (ORDER BY total_spent) AS p80,
           PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY total_spent) AS p50
    FROM customer_spend
),
segmented AS (
    SELECT cs.*,
           CASE
               WHEN cs.total_spent >= t.p80 THEN 'High'
               WHEN cs.total_spent >= t.p50 THEN 'Medium'
               ELSE 'Low'
           END AS segment
    FROM customer_spend cs
    CROSS JOIN thresholds t
)
SELECT segment,
       COUNT(*)                                                    AS customers,
       ROUND(MIN(total_spent), 2)                                  AS min_spent,
       ROUND(AVG(total_spent), 2)                                  AS avg_spent,
       ROUND(SUM(total_spent), 0)                                  AS revenue_brl,
       ROUND(100.0 * SUM(total_spent) / SUM(SUM(total_spent)) OVER (), 1) AS revenue_share_pct
FROM segmented
GROUP BY segment
ORDER BY avg_spent DESC;


-- ---------------------------------------------------------------------
-- Q7. Повторні покупці
-- Бізнес-питання: скільки клієнтів повертаються і скільки виручки вони приносять?
-- ---------------------------------------------------------------------
WITH customer_orders AS (
    SELECT c.customer_unique_id,
           COUNT(DISTINCT o.order_id) AS orders,
           SUM(oi.price)              AS revenue
    FROM orders o
    JOIN customers   c  ON c.customer_id = o.customer_id
    JOIN order_items oi ON oi.order_id   = o.order_id
    WHERE o.order_status = 'delivered'
    GROUP BY c.customer_unique_id
),
repeaters AS (                       -- покупці з 2+ доставленими замовленнями
    SELECT c.customer_unique_id
    FROM orders o
    JOIN customers c ON c.customer_id = o.customer_id
    WHERE o.order_status = 'delivered'
    GROUP BY c.customer_unique_id
    HAVING COUNT(DISTINCT o.order_id) > 1
)
SELECT COUNT(*)                                                       AS total_customers,
       COUNT(r.customer_unique_id)                                    AS repeat_customers,
       ROUND(100.0 * COUNT(r.customer_unique_id) / COUNT(*), 2)       AS repeat_rate_pct,
       ROUND(100.0 * SUM(co.revenue) FILTER (WHERE r.customer_unique_id IS NOT NULL)
                   / SUM(co.revenue), 2)                              AS repeat_revenue_share_pct
FROM customer_orders co
LEFT JOIN repeaters r USING (customer_unique_id);


-- ---------------------------------------------------------------------
-- Q8. Когортний retention: яка частка покупців повертається через N місяців
-- Бізнес-питання: чи утримує магазин клієнтів після першої покупки?
-- Формат «довгий» (cohort, month_number, retention) — зручно для BI.
-- ---------------------------------------------------------------------
WITH purchases AS (
    SELECT DISTINCT
           c.customer_unique_id,
           DATE_TRUNC('month', o.order_purchase_timestamp)::date AS order_month
    FROM orders o
    JOIN customers c ON c.customer_id = o.customer_id
    WHERE o.order_status = 'delivered'
      AND o.order_purchase_timestamp >= '2017-01-01'
      AND o.order_purchase_timestamp <  '2018-09-01'
),
with_cohort AS (
    SELECT customer_unique_id,
           order_month,
           MIN(order_month) OVER (PARTITION BY customer_unique_id) AS cohort_month
    FROM purchases
),
cohort_activity AS (
    SELECT cohort_month,
           (EXTRACT(YEAR  FROM AGE(order_month, cohort_month)) * 12
          + EXTRACT(MONTH FROM AGE(order_month, cohort_month)))::int AS month_number,
           COUNT(DISTINCT customer_unique_id)                       AS active_customers
    FROM with_cohort
    GROUP BY 1, 2
)
SELECT cohort_month,
       month_number,
       active_customers,
       FIRST_VALUE(active_customers) OVER (PARTITION BY cohort_month
                                           ORDER BY month_number)  AS cohort_size,
       ROUND(100.0 * active_customers
                   / FIRST_VALUE(active_customers) OVER (PARTITION BY cohort_month
                                                         ORDER BY month_number), 2) AS retention_pct
FROM cohort_activity
WHERE month_number <= 6
ORDER BY cohort_month, month_number;


-- ---------------------------------------------------------------------
-- Q9. Доставка: середній термін і частка запізнень по штатах
-- Бізнес-питання: де логістика працює найгірше?
-- ---------------------------------------------------------------------
SELECT c.customer_state                                               AS state,
       COUNT(*)                                                       AS delivered_orders,
       ROUND(AVG(EXTRACT(EPOCH FROM o.order_delivered_customer_date
                                  - o.order_purchase_timestamp) / 86400), 1) AS avg_delivery_days,
       ROUND(100.0 * COUNT(*) FILTER (WHERE o.order_delivered_customer_date::date
                                          > o.order_estimated_delivery_date::date)
                   / COUNT(*), 1)                                     AS late_pct
FROM orders o
JOIN customers c ON c.customer_id = o.customer_id
WHERE o.order_status = 'delivered'
  AND o.order_delivered_customer_date IS NOT NULL
GROUP BY c.customer_state
HAVING COUNT(*) >= 100            -- штати з малою кількістю замовлень не показові
ORDER BY late_pct DESC;


-- ---------------------------------------------------------------------
-- Q10. Як запізнення доставки впливає на оцінку у відгуку
-- Бізнес-питання: скільки коштує запізнення в задоволеності клієнтів?
-- ---------------------------------------------------------------------
WITH reviews_per_order AS (          -- одне замовлення може мати кілька відгуків
    SELECT order_id, AVG(review_score) AS score
    FROM order_reviews
    GROUP BY order_id
),
delays AS (
    SELECT o.order_id,
           o.order_delivered_customer_date::date
         - o.order_estimated_delivery_date::date AS days_late
    FROM orders o
    WHERE o.order_status = 'delivered'
      AND o.order_delivered_customer_date IS NOT NULL
)
SELECT CASE
           WHEN d.days_late <= 0 THEN '1. Вчасно або раніше'
           WHEN d.days_late <= 3 THEN '2. Запізнення 1–3 дні'
           WHEN d.days_late <= 7 THEN '3. Запізнення 4–7 днів'
           ELSE                       '4. Запізнення > 7 днів'
       END                                                     AS delivery_bucket,
       COUNT(*)                                                AS orders,
       ROUND(AVG(r.score), 2)                                  AS avg_review_score,
       ROUND(100.0 * COUNT(*) FILTER (WHERE r.score <= 2) / COUNT(*), 1) AS low_score_pct
FROM delays d
JOIN reviews_per_order r ON r.order_id = d.order_id
GROUP BY 1
ORDER BY 1;
