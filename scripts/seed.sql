-- =====================================================================
-- Dawaya Pharmacy - data migration (flat_sales_export.csv -> 3NF tables)
-- Run AFTER schema.sql, from the project root folder (the folder that
-- contains data/ and scripts/):
--     psql -d dawaya -f scripts/schema.sql
--     psql -d dawaya -f scripts/seed.sql
-- =====================================================================
-- How the known data problems are handled:
--  1. Same branch/product/pharmacist typed differently
--       -> branches and pharmacists are loaded once from reference data with
--          one canonical spelling; the SKU / ID is the key, never the typed name.
--          Product name = the fullest spelling seen for that SKU.
--  2. Phone numbers in two formats  -> normalised to 01XXXXXXXXX.
--  3. Hand-overridden prices        -> price at sale is replaced by the official
--          list price valid on the sale date (list changed on 15 Aug 2026).
--  4. Wrong typed line totals       -> total is not stored; it is always
--          quantity * unit_price_at_sale.
--  5. Lines pasted twice            -> SELECT DISTINCT + UNIQUE (sale_id, product_id).
-- =====================================================================

BEGIN;

-- ---------------------------------------------------------------------
-- 1. Staging table: raw CSV, every column as text, nothing trusted yet
-- ---------------------------------------------------------------------
DROP TABLE IF EXISTS stg_flat_sales;
CREATE TABLE stg_flat_sales (
    transaction_id    TEXT,
    transaction_date  TEXT,
    branch_id         TEXT,
    branch_name       TEXT,
    branch_address    TEXT,
    pharmacist_id     TEXT,
    pharmacist_name   TEXT,
    customer_id       TEXT,
    customer_name     TEXT,
    customer_phone    TEXT,
    payment_method    TEXT,
    product_id        TEXT,
    product_name      TEXT,
    category_name     TEXT,
    unit_price        TEXT,
    quantity_sold     TEXT,
    total_line_price  TEXT
);

-- \copy is a psql command: the path is relative to where psql was started
\copy stg_flat_sales FROM 'data/flat_sales_export.csv' WITH (FORMAT csv, HEADER true)

-- ---------------------------------------------------------------------
-- 2. Reference data: branches (6 in the export + the new BR-07)
-- ---------------------------------------------------------------------
INSERT INTO branches (branch_code, branch_name, branch_address) VALUES
    ('BR-01', 'Dawaya Heliopolis', '12 El-Merghany St, Heliopolis, Cairo'),
    ('BR-02', 'Dawaya Maadi',      '27 Road 9, Maadi, Cairo'),
    ('BR-03', 'Dawaya Nasr City',  '71 Abbas El-Akkad St, Nasr City, Cairo'),
    ('BR-04', 'Dawaya Dokki',      '40 Tahrir St, Dokki, Giza'),
    ('BR-05', 'Dawaya Smouha',     '8 Victor Emmanuel Sq, Smouha, Alexandria'),
    ('BR-06', 'Dawaya Mansoura',   '55 El-Gomhoria St, Mansoura'),
    ('BR-07', 'Dawaya New Capital','Downtown Mall, R7, New Administrative Capital');

-- ---------------------------------------------------------------------
-- 3. Reference data: pharmacists (12 in the export + Mai Hossam at BR-07)
--    PH-0102 is spelled "Mohamed" on 33 rows and "Mohammed" on 7: the majority
--    spelling is used.
-- ---------------------------------------------------------------------
INSERT INTO pharmacists (pharmacist_code, pharmacist_name, branch_id)
SELECT v.code, v.name, b.branch_id
FROM (VALUES
    ('PH-0101', 'Amina Mansour',     'BR-01'),
    ('PH-0102', 'Mohamed Saber',     'BR-01'),
    ('PH-0103', 'Nourhan Adel',      'BR-02'),
    ('PH-0104', 'Karim Fathy',       'BR-02'),
    ('PH-0105', 'Heba Lotfy',        'BR-03'),
    ('PH-0106', 'Mostafa Ramadan',   'BR-03'),
    ('PH-0107', 'Rana Shawky',       'BR-04'),
    ('PH-0108', 'Ahmed Zaki',        'BR-04'),
    ('PH-0109', 'Dina El-Gamal',     'BR-05'),
    ('PH-0110', 'Youssef Hamdy',     'BR-05'),
    ('PH-0111', 'Salma Abdelrahman', 'BR-06'),
    ('PH-0112', 'Omar Khalil',       'BR-06'),
    ('PH-0113', 'Mai Hossam',        'BR-07')
) AS v(code, name, branch_code)
JOIN branches b ON b.branch_code = v.branch_code;

-- ---------------------------------------------------------------------
-- 4. Customers: one row per loyalty customer, phone normalised.
--    '+20 10 0434 5976' and '01004345976' both become '01004345976'.
-- ---------------------------------------------------------------------
INSERT INTO customers (customer_code, customer_name, customer_phone)
SELECT DISTINCT d.customer_id,
       d.customer_name,
       CASE WHEN d.digits LIKE '20%' AND length(d.digits) = 12
            THEN '0' || substr(d.digits, 3)
            ELSE d.digits
       END AS customer_phone
FROM (
    SELECT customer_id,
           customer_name,
           regexp_replace(customer_phone, '[^0-9]', '', 'g') AS digits
    FROM stg_flat_sales
    WHERE customer_id IS NOT NULL
) AS d
ORDER BY d.customer_id;

-- ---------------------------------------------------------------------
-- 5. Categories
-- ---------------------------------------------------------------------
INSERT INTO categories (category_name)
SELECT DISTINCT category_name
FROM stg_flat_sales
ORDER BY category_name;

-- ---------------------------------------------------------------------
-- 6. Official price list per SKU.
--    The most common price (mode) before / from 15 Aug 2026 is the official
--    one; one-off hand overrides (e.g. 6.40 instead of 64.00) are outvoted.
-- ---------------------------------------------------------------------
CREATE TEMP TABLE price_list AS
SELECT product_id AS sku,
       mode() WITHIN GROUP (ORDER BY unit_price::NUMERIC)
           FILTER (WHERE transaction_date::TIMESTAMP <  '2026-08-15') AS price_before,
       mode() WITHIN GROUP (ORDER BY unit_price::NUMERIC)
           FILTER (WHERE transaction_date::TIMESTAMP >= '2026-08-15') AS price_after
FROM stg_flat_sales
GROUP BY product_id;

-- ---------------------------------------------------------------------
-- 7. Products: SKU is the key; name = fullest spelling; price = current list price
-- ---------------------------------------------------------------------
INSERT INTO products (sku, product_name, category_id, unit_price)
SELECT s.product_id,
       MAX(s.product_name),                       -- longest spelling sorts last
       c.category_id,
       COALESCE(pl.price_after, pl.price_before)
FROM stg_flat_sales s
JOIN categories c ON c.category_name = s.category_name
JOIN price_list pl ON pl.sku = s.product_id
GROUP BY s.product_id, c.category_id, pl.price_after, pl.price_before
ORDER BY s.product_id;

-- ---------------------------------------------------------------------
-- 8. Sales: one row per transaction (customer stays NULL for guests)
-- ---------------------------------------------------------------------
INSERT INTO sales (transaction_code, sale_date, branch_id, pharmacist_id, customer_id, payment_method)
SELECT t.transaction_id,
       t.sale_date,
       b.branch_id,
       ph.pharmacist_id,
       cu.customer_id,
       t.payment_method
FROM (
    SELECT DISTINCT transaction_id,
           transaction_date::TIMESTAMP AS sale_date,
           branch_id, pharmacist_id, customer_id, payment_method
    FROM stg_flat_sales
) AS t
JOIN branches b       ON b.branch_code     = t.branch_id
JOIN pharmacists ph   ON ph.pharmacist_code = t.pharmacist_id
LEFT JOIN customers cu ON cu.customer_code = t.customer_id
ORDER BY t.transaction_id;

-- ---------------------------------------------------------------------
-- 9. Sale items: duplicates removed, price = official price on the sale date
-- ---------------------------------------------------------------------
INSERT INTO sale_items (sale_id, product_id, quantity, unit_price_at_sale)
SELECT DISTINCT
       sa.sale_id,
       p.product_id,
       s.quantity_sold::INTEGER,
       CASE WHEN sa.sale_date < '2026-08-15'
            THEN COALESCE(pl.price_before, pl.price_after)
            ELSE COALESCE(pl.price_after,  pl.price_before)
       END
FROM stg_flat_sales s
JOIN sales sa      ON sa.transaction_code = s.transaction_id
JOIN products p    ON p.sku = s.product_id
JOIN price_list pl ON pl.sku = s.product_id
ORDER BY sa.sale_id, p.product_id;

-- ---------------------------------------------------------------------
-- 10. Clean up and check the load
-- ---------------------------------------------------------------------
DROP TABLE stg_flat_sales;

COMMIT;

-- Row counts (expected: 7 / 13 / 95 / 9 / 32 / 281 / 571)
SELECT 'branches' AS table_name, COUNT(*) AS rows FROM branches
UNION ALL SELECT 'pharmacists', COUNT(*) FROM pharmacists
UNION ALL SELECT 'customers',   COUNT(*) FROM customers
UNION ALL SELECT 'categories',  COUNT(*) FROM categories
UNION ALL SELECT 'products',    COUNT(*) FROM products
UNION ALL SELECT 'sales',       COUNT(*) FROM sales
UNION ALL SELECT 'sale_items',  COUNT(*) FROM sale_items;

-- Orphan check: every query below must return 0
SELECT COUNT(*) AS items_without_sale FROM sale_items si
LEFT JOIN sales s ON s.sale_id = si.sale_id WHERE s.sale_id IS NULL;
SELECT COUNT(*) AS items_without_product FROM sale_items si
LEFT JOIN products p ON p.product_id = si.product_id WHERE p.product_id IS NULL;
SELECT COUNT(*) AS sales_without_items FROM sales s
LEFT JOIN sale_items si ON si.sale_id = s.sale_id WHERE si.sale_id IS NULL;
