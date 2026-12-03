-- =====================================================================
-- Dawaya Pharmacy - physical schema (PostgreSQL), Third Normal Form
-- Run from psql:  \i scripts/schema.sql
-- Safe to re-run: existing tables are dropped first.
-- =====================================================================

DROP TABLE IF EXISTS sale_items  CASCADE;
DROP TABLE IF EXISTS sales       CASCADE;
DROP TABLE IF EXISTS products    CASCADE;
DROP TABLE IF EXISTS categories  CASCADE;
DROP TABLE IF EXISTS customers   CASCADE;
DROP TABLE IF EXISTS pharmacists CASCADE;
DROP TABLE IF EXISTS branches    CASCADE;

-- ---------------------------------------------------------------------
-- branches: one row per pharmacy branch (1 branch -> many pharmacists, sales)
-- ---------------------------------------------------------------------
CREATE TABLE branches (
    branch_id       SERIAL       PRIMARY KEY,
    branch_code     VARCHAR(10)  NOT NULL UNIQUE,      -- business key, e.g. BR-01
    branch_name     VARCHAR(100) NOT NULL UNIQUE,
    branch_address  VARCHAR(200) NOT NULL
);

-- ---------------------------------------------------------------------
-- pharmacists: each pharmacist belongs to one (home) branch
-- ---------------------------------------------------------------------
CREATE TABLE pharmacists (
    pharmacist_id    SERIAL       PRIMARY KEY,
    pharmacist_code  VARCHAR(10)  NOT NULL UNIQUE,     -- business key, e.g. PH-0101
    pharmacist_name  VARCHAR(100) NOT NULL,
    branch_id        INTEGER      NOT NULL REFERENCES branches (branch_id),
    -- lets "sales" prove that the pharmacist really works at the sale's branch
    CONSTRAINT uq_pharmacist_branch UNIQUE (pharmacist_id, branch_id)
);

-- ---------------------------------------------------------------------
-- customers: loyalty customers only (guest checkouts have no row)
-- ---------------------------------------------------------------------
CREATE TABLE customers (
    customer_id     SERIAL       PRIMARY KEY,
    customer_code   VARCHAR(10)  NOT NULL UNIQUE,      -- business key, e.g. CU-48235
    customer_name   VARCHAR(100) NOT NULL,
    customer_phone  VARCHAR(15)  NOT NULL UNIQUE,      -- one standard format: 01XXXXXXXXX
    CONSTRAINT ck_customer_phone CHECK (customer_phone ~ '^01[0-9]{9}$')
);

-- ---------------------------------------------------------------------
-- categories and products: a category has many products
-- ---------------------------------------------------------------------
CREATE TABLE categories (
    category_id    SERIAL       PRIMARY KEY,
    category_name  VARCHAR(60)  NOT NULL UNIQUE
);

CREATE TABLE products (
    product_id    SERIAL         PRIMARY KEY,
    sku           VARCHAR(12)    NOT NULL UNIQUE,      -- internal SKU, e.g. SKU-1002
    product_name  VARCHAR(100)   NOT NULL,
    category_id   INTEGER        NOT NULL REFERENCES categories (category_id),
    unit_price    NUMERIC(10,2)  NOT NULL CHECK (unit_price > 0)   -- CURRENT list price
);

-- ---------------------------------------------------------------------
-- sales: one row per checkout (transaction header)
-- ---------------------------------------------------------------------
CREATE TABLE sales (
    sale_id           SERIAL       PRIMARY KEY,
    transaction_code  VARCHAR(12)  NOT NULL UNIQUE,    -- e.g. TXN-7009
    sale_date         TIMESTAMP    NOT NULL,           -- local Cairo time
    branch_id         INTEGER      NOT NULL REFERENCES branches (branch_id),
    pharmacist_id     INTEGER      NOT NULL,
    customer_id       INTEGER      REFERENCES customers (customer_id),   -- NULL = guest checkout
    payment_method    VARCHAR(10)  NOT NULL,
    CONSTRAINT ck_payment_method CHECK (payment_method IN ('Cash', 'Card', 'InstaPay')),
    -- the pharmacist must belong to the branch where the sale happened
    CONSTRAINT fk_sale_pharmacist_branch FOREIGN KEY (pharmacist_id, branch_id)
        REFERENCES pharmacists (pharmacist_id, branch_id)
);

-- ---------------------------------------------------------------------
-- sale_items: one row per product on a receipt (M:N between sales and products)
-- The line total is NOT stored: it is quantity * unit_price_at_sale,
-- so it can never disagree with its inputs.
-- ---------------------------------------------------------------------
CREATE TABLE sale_items (
    sale_item_id       SERIAL         PRIMARY KEY,
    sale_id            INTEGER        NOT NULL REFERENCES sales (sale_id) ON DELETE CASCADE,
    product_id         INTEGER        NOT NULL REFERENCES products (product_id),
    quantity           INTEGER        NOT NULL CHECK (quantity >= 1),
    unit_price_at_sale NUMERIC(10,2)  NOT NULL CHECK (unit_price_at_sale > 0),
    CONSTRAINT uq_sale_product UNIQUE (sale_id, product_id)   -- blocks pasted-twice lines
);

-- Indexes on foreign keys used by the reporting joins
CREATE INDEX idx_pharmacists_branch ON pharmacists (branch_id);
CREATE INDEX idx_products_category  ON products (category_id);
CREATE INDEX idx_sales_branch_date  ON sales (branch_id, sale_date);
CREATE INDEX idx_sales_pharmacist   ON sales (pharmacist_id);
CREATE INDEX idx_sales_customer     ON sales (customer_id);
CREATE INDEX idx_sale_items_product ON sale_items (product_id);
