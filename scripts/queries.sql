-- =====================================================================
-- Dawaya Pharmacy - answers to the 10 business questions
-- Run after schema.sql and seed.sql:   psql -d dawaya -f scripts/queries.sql
-- Revenue = quantity * unit_price_at_sale (EGP). Only joins and aggregations.
-- =====================================================================

-- ---------------------------------------------------------------------
-- Q1. Products with current unit price above EGP 300, with category,
--     most expensive first
-- ---------------------------------------------------------------------
SELECT p.sku,
       p.product_name,
       c.category_name,
       p.unit_price
FROM products p
JOIN categories c ON c.category_id = p.category_id
WHERE p.unit_price > 300
ORDER BY p.unit_price DESC, p.product_name;

-- ---------------------------------------------------------------------
-- Q2. All transactions at Dawaya Heliopolis in August 2026
--     (date, pharmacist, payment method), newest first
-- ---------------------------------------------------------------------
SELECT s.transaction_code,
       s.sale_date,
       ph.pharmacist_name,
       s.payment_method
FROM sales s
JOIN branches b     ON b.branch_id = s.branch_id
JOIN pharmacists ph ON ph.pharmacist_id = s.pharmacist_id
WHERE b.branch_name = 'Dawaya Heliopolis'
  AND s.sale_date >= '2026-08-01'
  AND s.sale_date <  '2026-09-01'
ORDER BY s.sale_date DESC;

-- ---------------------------------------------------------------------
-- Q3. Guest checkouts (no loyalty customer) paid in cash at
--     Dawaya Nasr City or Dawaya Dokki, sorted by date
-- ---------------------------------------------------------------------
SELECT s.transaction_code,
       s.sale_date,
       b.branch_name,
       s.payment_method
FROM sales s
JOIN branches b ON b.branch_id = s.branch_id
WHERE s.customer_id IS NULL
  AND s.payment_method = 'Cash'
  AND (b.branch_name = 'Dawaya Nasr City' OR b.branch_name = 'Dawaya Dokki')
ORDER BY s.sale_date;

-- ---------------------------------------------------------------------
-- Q4. Revenue and number of transactions per branch;
--     only branches with more than 35 transactions, highest revenue first
-- ---------------------------------------------------------------------
SELECT b.branch_name,
       SUM(si.quantity * si.unit_price_at_sale) AS total_revenue,
       COUNT(DISTINCT s.sale_id)                AS transactions
FROM branches b
JOIN sales s       ON s.branch_id = b.branch_id
JOIN sale_items si ON si.sale_id = s.sale_id
GROUP BY b.branch_name
HAVING COUNT(DISTINCT s.sale_id) > 35
ORDER BY total_revenue DESC;

-- ---------------------------------------------------------------------
-- Q5. Per category: total quantity sold and average unit price
--     (average of the price charged on each sold line);
--     only categories with more than 90 units sold
-- ---------------------------------------------------------------------
SELECT c.category_name,
       SUM(si.quantity)                      AS total_quantity,
       ROUND(AVG(si.unit_price_at_sale), 2)  AS avg_unit_price
FROM categories c
JOIN products p    ON p.category_id = c.category_id
JOIN sale_items si ON si.product_id = p.product_id
GROUP BY c.category_name
HAVING SUM(si.quantity) > 90
ORDER BY total_quantity DESC;

-- ---------------------------------------------------------------------
-- Q6. Per pharmacist: total revenue handled and average transaction value;
--     only pharmacists above EGP 15,000
-- ---------------------------------------------------------------------
SELECT ph.pharmacist_name,
       b.branch_name,
       SUM(si.quantity * si.unit_price_at_sale)                          AS total_revenue,
       ROUND(SUM(si.quantity * si.unit_price_at_sale)
             / COUNT(DISTINCT s.sale_id), 2)                             AS avg_transaction_value
FROM pharmacists ph
JOIN branches b    ON b.branch_id = ph.branch_id
JOIN sales s       ON s.pharmacist_id = ph.pharmacist_id
JOIN sale_items si ON si.sale_id = s.sale_id
GROUP BY ph.pharmacist_name, b.branch_name
HAVING SUM(si.quantity * si.unit_price_at_sale) > 15000
ORDER BY total_revenue DESC;

-- ---------------------------------------------------------------------
-- Q7. Top 10 loyalty customers by total spend
--     (name, phone, number of visits, total spent)
-- ---------------------------------------------------------------------
SELECT cu.customer_name,
       cu.customer_phone,
       COUNT(DISTINCT s.sale_id)                AS visits,
       SUM(si.quantity * si.unit_price_at_sale) AS total_spent
FROM customers cu
JOIN sales s       ON s.customer_id = cu.customer_id
JOIN sale_items si ON si.sale_id = s.sale_id
GROUP BY cu.customer_id, cu.customer_name, cu.customer_phone
ORDER BY total_spent DESC
LIMIT 10;

-- ---------------------------------------------------------------------
-- Q8. Itemized receipt for transaction TXN-7009
--     (LEFT JOIN customers so a guest checkout would still print)
-- ---------------------------------------------------------------------
SELECT s.transaction_code,
       s.sale_date,
       b.branch_name,
       ph.pharmacist_name,
       COALESCE(cu.customer_name, 'Guest') AS customer,
       p.product_name,
       si.quantity,
       si.unit_price_at_sale               AS unit_price,
       si.quantity * si.unit_price_at_sale AS line_total
FROM sales s
JOIN branches b        ON b.branch_id = s.branch_id
JOIN pharmacists ph    ON ph.pharmacist_id = s.pharmacist_id
LEFT JOIN customers cu ON cu.customer_id = s.customer_id
JOIN sale_items si     ON si.sale_id = s.sale_id
JOIN products p        ON p.product_id = si.product_id
WHERE s.transaction_code = 'TXN-7009'
ORDER BY p.product_name;

-- ---------------------------------------------------------------------
-- Q9. Dawaya Smouha: every product sold with category and total quantity,
--     sorted by category then quantity (highest first)
-- ---------------------------------------------------------------------
SELECT c.category_name,
       p.product_name,
       SUM(si.quantity) AS total_quantity
FROM sales s
JOIN branches b    ON b.branch_id = s.branch_id
JOIN sale_items si ON si.sale_id = s.sale_id
JOIN products p    ON p.product_id = si.product_id
JOIN categories c  ON c.category_id = p.category_id
WHERE b.branch_name = 'Dawaya Smouha'
GROUP BY c.category_name, p.product_name
ORDER BY c.category_name, total_quantity DESC, p.product_name;

-- ---------------------------------------------------------------------
-- Q10. Every branch with each of its pharmacists and the revenue each
--      handled; branches / pharmacists without sales show 0
--      (LEFT JOINs keep them; COALESCE turns NULL into 0)
-- ---------------------------------------------------------------------
SELECT b.branch_name,
       ph.pharmacist_name,
       COALESCE(SUM(si.quantity * si.unit_price_at_sale), 0) AS revenue
FROM branches b
LEFT JOIN pharmacists ph ON ph.branch_id = b.branch_id
LEFT JOIN sales s        ON s.pharmacist_id = ph.pharmacist_id
LEFT JOIN sale_items si  ON si.sale_id = s.sale_id
GROUP BY b.branch_name, ph.pharmacist_name
ORDER BY b.branch_name, revenue DESC;
