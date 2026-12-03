# Dawaya Pharmacy: Database Migration and SQL Reporting

Migration of Dawaya's single flat sales spreadsheet into a normalized (3NF) PostgreSQL database, plus ten business reports written with plain joins and aggregations.

Data covers 1 July to 30 September 2026 for six branches, plus the new Dawaya New Capital branch (BR-07), which has no sales yet. All amounts are in EGP.

## Folder contents

```
dawaya_project_deliverables/
├── scripts/
│   ├── schema.sql      creates the 7 tables (DDL)
│   ├── seed.sql        loads and cleans flat_sales_export.csv into those tables
│   └── queries.sql     answers to the 10 business questions
├── docs/
│   ├── Dawaya_Database_Architecture_and_Insights.pdf   report: justification, ERD, 3NF, answers
│   ├── data_dictionary.md
│   └── business_questions.md                          questions with queries and insights
├── data/
│   └── flat_sales_export.csv
└── README.md
```

## How to run

You need PostgreSQL 14 or newer with the `psql` command line tool. Open a terminal (or Command Prompt on Windows) **in this project's root folder**, the one that contains `data/` and `scripts/`. This matters because `seed.sql` reads `data/flat_sales_export.csv` by relative path.

```
createdb dawaya
psql -d dawaya -f scripts/schema.sql
psql -d dawaya -f scripts/seed.sql
psql -d dawaya -f scripts/queries.sql
```

If your PostgreSQL needs a user name, add `-U your_user` to each command (for example `-U postgres`).

`seed.sql` prints the row count of every table at the end. Expected: branches 7, pharmacists 13, customers 95, categories 9, products 32, sales 281, sale_items 571. It also prints three orphan checks, which must all show 0.

Both `schema.sql` and `seed.sql` can be run again; `schema.sql` drops the old tables first.

## Tables

| Table | One row per | Key columns |
| :--- | :--- | :--- |
| branches | pharmacy branch | branch_id (PK), branch_code (unique) |
| pharmacists | pharmacist | pharmacist_id (PK), branch_id (FK) |
| customers | loyalty customer | customer_id (PK), customer_phone (unique) |
| categories | product category | category_id (PK) |
| products | product (SKU) | product_id (PK), category_id (FK), unit_price (current list price) |
| sales | checkout / transaction | sale_id (PK), branch_id, pharmacist_id, customer_id (FK, null for guests) |
| sale_items | product on a receipt | sale_item_id (PK), sale_id (FK), product_id (FK), quantity, unit_price_at_sale |

The line total is not stored. It is `quantity * unit_price_at_sale`, so it cannot be typed wrongly.

## How the known data problems were handled

| Problem in the sheet | Handling |
| :--- | :--- |
| Same branch, product or pharmacist typed differently | One canonical value per ID or SKU. The ID is the key, never the typed name. |
| Phone numbers in two formats | Normalized to 01XXXXXXXXX, with a CHECK constraint. |
| Prices overridden by hand | 5 lines replaced by the official list price valid on the sale date (the list changed on 15 Aug 2026 for 5 products). |
| Wrong typed line totals | 4 lines. Totals are computed, not stored. |
| Lines pasted twice | 2 duplicate lines removed. A UNIQUE (sale_id, product_id) rule prevents more. |

The report (section 2) lists each case and reconciles the sheet total (EGP 216,525.60) to the database total (EGP 217,570.00).

## Assumptions

- A price that differs from the official list on its date is treated as a till error, not a discount. If any were real discounts, change `seed.sql` step 9 to keep the typed price for those lines.
- "Average unit price" in Question 5 is the average price charged on each sold line.
- "Average transaction value" in Question 6 is revenue divided by the number of distinct transactions.
- Each pharmacist belongs to one branch, as in the export. The database enforces that a sale's pharmacist works at the sale's branch.
