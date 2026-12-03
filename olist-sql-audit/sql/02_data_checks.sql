-- =====================================================================
--  02_data_checks.sql — перевірка якості даних перед аналізом
--  База: ecommerce (Olist Brazilian E-Commerce, PostgreSQL)
-- =====================================================================

-- 1. Період даних і розподіл замовлень за статусами
SELECT order_status,
       COUNT(*)                         AS orders,
       MIN(order_purchase_timestamp)::date AS first_order,
       MAX(order_purchase_timestamp)::date AS last_order
FROM orders
GROUP BY order_status
ORDER BY orders DESC;

-- 2. Кількість замовлень по місяцях: видно «хвости» з малою кількістю даних
--    (2016 рік і вересень–жовтень 2018), які виключаємо з аналізу динаміки
SELECT DATE_TRUNC('month', order_purchase_timestamp)::date AS month,
       COUNT(*) AS orders
FROM orders
GROUP BY 1
ORDER BY 1;

-- 3. Пропуски в датах доставки серед доставлених замовлень
SELECT COUNT(*) FILTER (WHERE order_delivered_customer_date IS NULL) AS no_delivery_date,
       COUNT(*) FILTER (WHERE order_approved_at IS NULL)             AS no_approval_date,
       COUNT(*)                                                      AS delivered_orders
FROM orders
WHERE order_status = 'delivered';

-- 4. customer_id vs customer_unique_id: один покупець має кілька customer_id
SELECT COUNT(DISTINCT customer_id)        AS customer_ids,
       COUNT(DISTINCT customer_unique_id) AS unique_customers
FROM customers;

-- 5. Товари без категорії та категорії без англійського перекладу
SELECT COUNT(*) FILTER (WHERE p.product_category_name IS NULL)            AS products_without_category,
       COUNT(DISTINCT p.product_category_name)
             FILTER (WHERE p.product_category_name IS NOT NULL
                       AND t.product_category_name IS NULL)               AS categories_without_translation
FROM products p
LEFT JOIN product_category_name_translation t
       ON t.product_category_name = p.product_category_name;

-- 6. Чи збігається сума оплат із сумою товарів + доставки (розбіжність > 1 BRL)
WITH items AS (
    SELECT order_id, SUM(price + freight_value) AS items_total
    FROM order_items GROUP BY order_id
), pays AS (
    SELECT order_id, SUM(payment_value) AS paid_total
    FROM order_payments GROUP BY order_id
)
SELECT COUNT(*)                                                    AS orders_compared,
       COUNT(*) FILTER (WHERE ABS(i.items_total - p.paid_total) > 1) AS orders_with_mismatch
FROM items i
JOIN pays  p USING (order_id);
