-- =====================================================================
-- 00_schema.sql — Table definitions for the Olist e-commerce dataset
-- Dialect: DuckDB (mostly standard SQL). Run by scripts/build_database.py,
-- which then loads the CSVs from data/raw/ into these tables.
-- =====================================================================

CREATE TABLE customers (
    customer_id              VARCHAR PRIMARY KEY,  -- unique per ORDER, not per person
    customer_unique_id       VARCHAR NOT NULL,     -- identifies the actual person
    customer_zip_code_prefix INTEGER,
    customer_city            VARCHAR,
    customer_state           VARCHAR(2)
);

CREATE TABLE orders (
    order_id                      VARCHAR PRIMARY KEY,
    customer_id                   VARCHAR REFERENCES customers(customer_id),
    order_status                  VARCHAR NOT NULL,
    order_purchase_timestamp      TIMESTAMP NOT NULL,
    order_approved_at             TIMESTAMP,
    order_delivered_carrier_date  TIMESTAMP,
    order_delivered_customer_date TIMESTAMP,
    order_estimated_delivery_date TIMESTAMP
);

CREATE TABLE products (
    product_id                 VARCHAR PRIMARY KEY,
    product_category_name      VARCHAR,  -- Portuguese; translate via category_translation
    product_name_lenght        INTEGER,  -- (sic) column name as supplied
    product_description_lenght INTEGER,
    product_photos_qty         INTEGER,
    product_weight_g           INTEGER,
    product_length_cm          INTEGER,
    product_height_cm          INTEGER,
    product_width_cm           INTEGER
);

CREATE TABLE sellers (
    seller_id              VARCHAR PRIMARY KEY,
    seller_zip_code_prefix INTEGER,
    seller_city            VARCHAR,
    seller_state           VARCHAR(2)
);

CREATE TABLE order_items (
    order_id            VARCHAR REFERENCES orders(order_id),
    order_item_id       INTEGER NOT NULL,
    product_id          VARCHAR REFERENCES products(product_id),
    seller_id           VARCHAR REFERENCES sellers(seller_id),
    shipping_limit_date TIMESTAMP,
    price               DECIMAL(10,2) NOT NULL,  -- item revenue (BRL), freight excluded
    freight_value       DECIMAL(10,2) NOT NULL,
    PRIMARY KEY (order_id, order_item_id)
);

CREATE TABLE order_payments (
    order_id             VARCHAR REFERENCES orders(order_id),
    payment_sequential   INTEGER NOT NULL,
    payment_type         VARCHAR NOT NULL,  -- credit_card, boleto, voucher, debit_card, not_defined
    payment_installments INTEGER NOT NULL,
    payment_value        DECIMAL(10,2) NOT NULL,
    PRIMARY KEY (order_id, payment_sequential)
);

CREATE TABLE order_reviews (
    review_id              VARCHAR NOT NULL,  -- not unique: an order can have several reviews
    order_id               VARCHAR REFERENCES orders(order_id),
    review_score           INTEGER NOT NULL,  -- 1..5
    review_comment_title   VARCHAR,
    review_comment_message VARCHAR,
    review_creation_date   TIMESTAMP,
    review_answer_timestamp TIMESTAMP
);

CREATE TABLE category_translation (
    product_category_name         VARCHAR PRIMARY KEY,  -- Portuguese
    product_category_name_english VARCHAR NOT NULL
);
