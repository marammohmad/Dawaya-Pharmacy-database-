# Dawaya Pharmacy - Business Questions

**From:** Tarek El-Sayed, VP of Operations  
**Data:** your normalized database, loaded from `flat_sales_export.csv` (1 July - 30 September 2026). All amounts are in Egyptian pounds (EGP).

For each question, write the SQL query (save all of them in `queries.sql`) and one or two sentences of business insight.

---

## Part 1: Filtering and sorting (`WHERE`, `AND`/`OR`, `ORDER BY`)

### Question 1
List every product whose current unit price is above EGP 300, with its category, sorted from the most expensive.

```sql
SELECT p.sku,
       p.product_name,
       c.category_name,
       p.unit_price
FROM products p
JOIN categories c ON c.category_id = p.category_id
WHERE p.unit_price > 300
ORDER BY p.unit_price DESC, p.product_name;
```

**Business insight:** Ten of the 32 products sell above EGP 300, and skin care, diabetes, baby care and vitamins are the categories that hold them. The two most expensive items are La Roche-Posay Anthelios (1,120) and Lantus SoloStar Pen (990), so stock counts on these deserve closer watching than on cheap items.

### Question 2
List all transactions at Dawaya Heliopolis in August 2026 with their date, pharmacist and payment method, newest first.

```sql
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
```

**Business insight:** Heliopolis rang up 21 transactions in August, and 13 of them were paid in cash. Amina Mansour served 12 and Mohamed Saber 9, so the two pharmacists share the counter fairly evenly.

### Question 3
List the guest checkouts (no loyalty customer) that were paid in cash at Dawaya Nasr City or Dawaya Dokki, sorted by date.

```sql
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
```

**Business insight:** There are 11 cash guest checkouts at these two branches, 8 at Nasr City and 3 at Dokki. These customers leave no phone number, so they are the group to target with a loyalty sign-up at the till.

---

## Part 2: Aggregation (`GROUP BY`, `HAVING`, `SUM`, `COUNT`, `AVG`)

### Question 4
For each branch, show the total revenue and the number of transactions. Show only branches with more than 35 transactions, highest revenue first.

```sql
SELECT b.branch_name,
       SUM(si.quantity * si.unit_price_at_sale) AS total_revenue,
       COUNT(DISTINCT s.sale_id)                AS transactions
FROM branches b
JOIN sales s       ON s.branch_id = b.branch_id
JOIN sale_items si ON si.sale_id = s.sale_id
GROUP BY b.branch_name
HAVING COUNT(DISTINCT s.sale_id) > 35
ORDER BY total_revenue DESC;
```

**Business insight:** Four branches clear the 35-transaction bar and together bring in about EGP 173,600 of the EGP 217,570 total. Nasr City leads with EGP 57,077 over 72 transactions, while Dokki and Smouha stay under the threshold.

### Question 5
For each product category, show the total quantity sold and the average unit price. Show only categories with more than 90 units sold.

```sql
SELECT c.category_name,
       SUM(si.quantity)                      AS total_quantity,
       ROUND(AVG(si.unit_price_at_sale), 2)  AS avg_unit_price
FROM categories c
JOIN products p    ON p.category_id = c.category_id
JOIN sale_items si ON si.product_id = p.product_id
GROUP BY c.category_name
HAVING SUM(si.quantity) > 90
ORDER BY total_quantity DESC;
```

**Business insight:** Cold & Flu moves the most units (137) at the lowest average price (EGP 55.41), while Diabetes sells only 96 units but at EGP 440.65 each. Volume leaders and value leaders are different categories, so stock planning should look at both.

### Question 6
For each pharmacist, show the total revenue they handled and their average transaction value. Show only pharmacists above EGP 15,000.

```sql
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
```

**Business insight:** Six pharmacists handled more than EGP 15,000, led by Amina Mansour at EGP 31,969. Karim Fathy has the highest average basket (EGP 967) but about 23 transactions against Amina's 43, so bigger baskets do not always mean more revenue.

---

## Part 3: Joins across three or more tables (`INNER JOIN`, `LEFT JOIN`, table aliases)

### Question 7
Who are the top 10 loyalty customers by total spend? Show name, phone, number of visits and total spent.

```sql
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
```

**Business insight:** Tarek Lotfy is the top spender (EGP 5,627 over 6 visits), but Rania Soliman reached EGP 5,464 in just 2 visits, about EGP 2,700 per visit. Both types of customer are worth a retention offer, one for frequency and one for basket size.

### Question 8
Print an itemized receipt for transaction `TXN-7009`: date, branch, pharmacist, customer, each product with quantity, unit price and line total.

```sql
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
```

**Business insight:** The receipt totals EGP 1,624 for four products. The La Roche-Posay sunscreen alone is EGP 1,120, about 69% of the bill.

### Question 9
For Dawaya Smouha, list every product sold with its category and total quantity, sorted by category and then by quantity (highest first).

```sql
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
```

**Business insight:** Smouha sold 26 different products. Otrivin nasal spray (8 units) and Nexium (7) lead, and pain relief is represented by only one product (Brufen), which may point to a gap in the range at this branch.

### Question 10
List every branch with each of its pharmacists and the revenue each pharmacist handled. Branches and pharmacists with no sales (such as the new Dawaya New Capital branch in `data_dictionary.md`) must still appear, with 0 revenue.

```sql
SELECT b.branch_name,
       ph.pharmacist_name,
       COALESCE(SUM(si.quantity * si.unit_price_at_sale), 0) AS revenue
FROM branches b
LEFT JOIN pharmacists ph ON ph.branch_id = b.branch_id
LEFT JOIN sales s        ON s.pharmacist_id = ph.pharmacist_id
LEFT JOIN sale_items si  ON si.sale_id = s.sale_id
GROUP BY b.branch_name, ph.pharmacist_name
ORDER BY b.branch_name, revenue DESC;
```

**Business insight:** Every branch is listed with its pharmacists, and Mai Hossam at the new Dawaya New Capital branch appears with 0 revenue as expected. In each of the other branches the top pharmacist handled more than the colleague, with the largest gap at Heliopolis (31,969 vs 18,537).
