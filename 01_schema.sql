-- Olist e-commerce sample sales database (MySQL 8 / MariaDB 10.5+)
DROP DATABASE IF EXISTS sales_db;
CREATE DATABASE sales_db CHARACTER SET utf8mb4;
USE sales_db;

CREATE TABLE customers (
    customer_id              CHAR(32) PRIMARY KEY,   -- one per order
    customer_unique_id       CHAR(32) NOT NULL,      -- the real person
    customer_zip_code_prefix CHAR(5),
    customer_city            VARCHAR(60),
    customer_state           CHAR(2),
    INDEX idx_unique (customer_unique_id),
    INDEX idx_state (customer_state)
);

CREATE TABLE sellers (
    seller_id              CHAR(32) PRIMARY KEY,
    seller_zip_code_prefix CHAR(5),
    seller_city            VARCHAR(60),
    seller_state           CHAR(2)
);

CREATE TABLE products (
    product_id                 CHAR(32) PRIMARY KEY,
    product_category_name      VARCHAR(60),
    product_name_length        INT,
    product_description_length INT,
    product_photos_qty         INT,
    product_weight_g           INT,
    product_length_cm          INT,
    product_height_cm          INT,
    product_width_cm           INT,
    INDEX idx_cat (product_category_name)
);

CREATE TABLE orders (
    order_id                      CHAR(32) PRIMARY KEY,
    customer_id                   CHAR(32) NOT NULL,
    order_status                  VARCHAR(20),
    order_purchase_timestamp      DATETIME,
    order_approved_at             DATETIME,
    order_delivered_carrier_date  DATETIME,
    order_delivered_customer_date DATETIME,
    order_estimated_delivery_date DATETIME,
    FOREIGN KEY (customer_id) REFERENCES customers(customer_id),
    INDEX idx_purchase (order_purchase_timestamp),
    INDEX idx_status (order_status)
);

CREATE TABLE order_items (
    order_id            CHAR(32) NOT NULL,
    order_item_id       INT NOT NULL,
    product_id          CHAR(32) NOT NULL,
    seller_id           CHAR(32) NOT NULL,
    shipping_limit_date DATETIME,
    price               DECIMAL(10,2),
    freight_value       DECIMAL(10,2),
    PRIMARY KEY (order_id, order_item_id),
    FOREIGN KEY (order_id)   REFERENCES orders(order_id),
    FOREIGN KEY (product_id) REFERENCES products(product_id),
    FOREIGN KEY (seller_id)  REFERENCES sellers(seller_id)
);

CREATE TABLE order_payments (
    order_id             CHAR(32) NOT NULL,
    payment_sequential   INT NOT NULL,
    payment_type         VARCHAR(20),
    payment_installments INT,
    payment_value        DECIMAL(10,2),
    PRIMARY KEY (order_id, payment_sequential),
    FOREIGN KEY (order_id) REFERENCES orders(order_id)
);
