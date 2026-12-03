-- =====================================================================
--  Olist E-commerce: створення таблиць і завантаження даних (PostgreSQL)
--  Запускати в базі ecommerce (DBeaver: Alt+X — виконати весь скрипт)
-- =====================================================================

-- 0. Шлях до папки з CSV. Якщо файли переїдуть — змініть тільки ці рядки COPY нижче.
--    Папка: D:/_kaseo/DA/Sprint 2 SQL/archive/

-- 1. Видалити старі таблиці (щоб скрипт можна було запускати повторно)
DROP TABLE IF EXISTS order_reviews, order_payments, order_items, orders,
                     products, sellers, customers, geolocation,
                     product_category_name_translation CASCADE;

-- 2. Довідники
CREATE TABLE customers (
    customer_id              VARCHAR(32) PRIMARY KEY,   -- новий для кожного замовлення
    customer_unique_id       VARCHAR(32) NOT NULL,      -- справжня "людина"
    customer_zip_code_prefix VARCHAR(5),                -- текст, бо є провідні нулі
    customer_city            VARCHAR(100),
    customer_state           CHAR(2)
);

CREATE TABLE sellers (
    seller_id              VARCHAR(32) PRIMARY KEY,
    seller_zip_code_prefix VARCHAR(5),
    seller_city            VARCHAR(100),
    seller_state           CHAR(2)
);

CREATE TABLE product_category_name_translation (
    product_category_name         VARCHAR(100) PRIMARY KEY,
    product_category_name_english VARCHAR(100)
);

CREATE TABLE products (
    product_id                 VARCHAR(32) PRIMARY KEY,
    product_category_name      VARCHAR(100),
    product_name_lenght        INT,   -- орфографія як в оригінальному датасеті
    product_description_lenght INT,
    product_photos_qty         INT,
    product_weight_g           INT,
    product_length_cm          INT,
    product_height_cm          INT,
    product_width_cm           INT
);

CREATE TABLE geolocation (
    geolocation_zip_code_prefix VARCHAR(5),
    geolocation_lat             NUMERIC(18,15),
    geolocation_lng             NUMERIC(18,15),
    geolocation_city            VARCHAR(100),
    geolocation_state           CHAR(2)
);

-- 3. Факти
CREATE TABLE orders (
    order_id                      VARCHAR(32) PRIMARY KEY,
    customer_id                   VARCHAR(32) NOT NULL,
    order_status                  VARCHAR(20),
    order_purchase_timestamp      TIMESTAMP,
    order_approved_at             TIMESTAMP,
    order_delivered_carrier_date  TIMESTAMP,
    order_delivered_customer_date TIMESTAMP,
    order_estimated_delivery_date TIMESTAMP
);

CREATE TABLE order_items (
    order_id            VARCHAR(32),
    order_item_id       INT,
    product_id          VARCHAR(32),
    seller_id           VARCHAR(32),
    shipping_limit_date TIMESTAMP,
    price               NUMERIC(10,2),
    freight_value       NUMERIC(10,2),
    PRIMARY KEY (order_id, order_item_id)
);

CREATE TABLE order_payments (
    order_id             VARCHAR(32),
    payment_sequential   INT,
    payment_type         VARCHAR(20),
    payment_installments INT,
    payment_value        NUMERIC(10,2),
    PRIMARY KEY (order_id, payment_sequential)
);

CREATE TABLE order_reviews (
    review_id               VARCHAR(32),  -- НЕ унікальний сам по собі!
    order_id                VARCHAR(32),
    review_score            SMALLINT,
    review_comment_title    TEXT,
    review_comment_message  TEXT,
    review_creation_date    TIMESTAMP,
    review_answer_timestamp TIMESTAMP,
    PRIMARY KEY (review_id, order_id)
);

-- 4. Завантаження CSV (сервер PostgreSQL читає файли сам)
COPY customers   FROM 'D:/_kaseo/DA/Sprint 2 SQL/archive/olist_customers_dataset.csv'   WITH (FORMAT csv, HEADER true, ENCODING 'UTF8');
COPY sellers     FROM 'D:/_kaseo/DA/Sprint 2 SQL/archive/olist_sellers_dataset.csv'     WITH (FORMAT csv, HEADER true, ENCODING 'UTF8');
COPY product_category_name_translation
                 FROM 'D:/_kaseo/DA/Sprint 2 SQL/archive/product_category_name_translation.csv' WITH (FORMAT csv, HEADER true, ENCODING 'UTF8');
COPY products    FROM 'D:/_kaseo/DA/Sprint 2 SQL/archive/olist_products_dataset.csv'    WITH (FORMAT csv, HEADER true, ENCODING 'UTF8');
COPY geolocation FROM 'D:/_kaseo/DA/Sprint 2 SQL/archive/olist_geolocation_dataset.csv' WITH (FORMAT csv, HEADER true, ENCODING 'UTF8');
COPY orders      FROM 'D:/_kaseo/DA/Sprint 2 SQL/archive/olist_orders_dataset.csv'      WITH (FORMAT csv, HEADER true, ENCODING 'UTF8');
COPY order_items FROM 'D:/_kaseo/DA/Sprint 2 SQL/archive/olist_order_items_dataset.csv' WITH (FORMAT csv, HEADER true, ENCODING 'UTF8');
COPY order_payments FROM 'D:/_kaseo/DA/Sprint 2 SQL/archive/olist_order_payments_dataset.csv' WITH (FORMAT csv, HEADER true, ENCODING 'UTF8');
COPY order_reviews  FROM 'D:/_kaseo/DA/Sprint 2 SQL/archive/olist_order_reviews_dataset.csv'  WITH (FORMAT csv, HEADER true, ENCODING 'UTF8');

-- 5. Зовнішні ключі (додаємо після завантаження — так швидше)
ALTER TABLE orders         ADD CONSTRAINT fk_orders_customer  FOREIGN KEY (customer_id) REFERENCES customers (customer_id);
ALTER TABLE order_items    ADD CONSTRAINT fk_items_order      FOREIGN KEY (order_id)    REFERENCES orders (order_id);
ALTER TABLE order_items    ADD CONSTRAINT fk_items_product    FOREIGN KEY (product_id)  REFERENCES products (product_id);
ALTER TABLE order_items    ADD CONSTRAINT fk_items_seller     FOREIGN KEY (seller_id)   REFERENCES sellers (seller_id);
ALTER TABLE order_payments ADD CONSTRAINT fk_payments_order   FOREIGN KEY (order_id)    REFERENCES orders (order_id);
ALTER TABLE order_reviews  ADD CONSTRAINT fk_reviews_order    FOREIGN KEY (order_id)    REFERENCES orders (order_id);
-- products -> translation без FK: у products є 2 категорії, яких немає в перекладі (корисно знайти через LEFT JOIN!)

-- 6. Індекси під типові JOIN-и
CREATE INDEX idx_customers_unique ON customers (customer_unique_id);
CREATE INDEX idx_orders_customer  ON orders (customer_id);
CREATE INDEX idx_items_product    ON order_items (product_id);
CREATE INDEX idx_items_seller     ON order_items (seller_id);
CREATE INDEX idx_geo_zip          ON geolocation (geolocation_zip_code_prefix);

-- 7. Перевірка: скільки рядків завантажилось
SELECT 'customers' AS table_name, COUNT(*) AS rows_loaded, 99441 AS expected FROM customers
UNION ALL SELECT 'sellers',        COUNT(*), 3095    FROM sellers
UNION ALL SELECT 'translation',    COUNT(*), 71      FROM product_category_name_translation
UNION ALL SELECT 'products',       COUNT(*), 32951   FROM products
UNION ALL SELECT 'geolocation',    COUNT(*), 1000163 FROM geolocation
UNION ALL SELECT 'orders',         COUNT(*), 99441   FROM orders
UNION ALL SELECT 'order_items',    COUNT(*), 112650  FROM order_items
UNION ALL SELECT 'order_payments', COUNT(*), 103886  FROM order_payments
UNION ALL SELECT 'order_reviews',  COUNT(*), 99224   FROM order_reviews;
