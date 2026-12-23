# Olist E-Commerce — SQL Exploratory Data Analysis

A SQL-first EDA of the **Olist Brazilian e-commerce dataset**: 99,441 real
marketplace orders (2016–2018) across 8 related tables. Every finding below
comes from a query in [`sql/`](sql/), executed against DuckDB and exported to
[`results/`](results/) — no spreadsheet pivots, no black boxes.

> **Scope:** historical, anonymized marketplace data in Brazilian reais (BRL).
> This is exploratory analysis, not a forecast of Olist's current business.

![Monthly revenue](reports/figures/monthly_revenue.svg)

## Headline findings

- **R$ 13.49M revenue** across **98,199 orders** with items; average order
  value **R$ 137.42**, and freight adds another **16.61%** on top of item
  prices. 90.06% of orders contain a single item.
- **Growth was explosive, then flattened.** Quarterly revenue grew +75.47%,
  +30.70%, +43.06%, +14.89%, then just +3.09% by Q2 2018 — from R$ 0.73M in
  Q1 2017 to R$ 2.85M in Q2 2018.
- **Almost nobody buys twice.** Only **3.04%** of 94,990 unique customers
  placed a second order (measured on `customer_unique_id` — `customer_id`
  is regenerated per order and would hide this completely). Cohort activity
  after month 0 never exceeds ~0.4% in the early cohorts.
- **São Paulo state is the market:** 38.27% of revenue, ahead of Rio de
  Janeiro (13.43%) and Minas Gerais (11.66%). São Paulo city alone is
  15,291 orders.
- **Supply is concentrated:** the top 1% of sellers control 25.77% of
  revenue and the top 10% control 67.43%, while the bottom half of sellers
  share just 3.25%. The largest category, `health_beauty`, is only 9.31% of
  revenue — categories are far less concentrated than sellers.
- **Late delivery destroys reviews.** Orders delivered 7+ days early average
  **4.31/5**; 8+ days late average **1.70/5**, with 79.29% scoring 1–2.
  Overall 6.77% of delivered orders arrive after the estimate, and the
  worst large state is Maranhão (MA) at 19.67% late vs São Paulo's 5.89%.
- **Credit cards dominate and installments matter:** 78.34% of payment value
  is credit card, 17.92% boleto. Two-thirds of card payments use
  installments, and average ticket rises from R$ 95.87 (single payment) to
  R$ 333.83 (7–10 installments).
- **Payments reconcile:** 98.91% of orders match item price + freight to the
  centavo; the exceptions are mostly 775 orders with payments but no items
  (canceled/unavailable) — found by the reconciliation query, not assumed.

![Delivery delay vs review score](reports/figures/delay_vs_review_score.svg)

## Business questions answered

| File | Questions |
|---|---|
| [`sql/01_data_quality.sql`](sql/01_data_quality.sql) | Row counts, nulls, duplicate keys, orphan foreign keys, status mix, date coverage |
| [`sql/02_sales_overview.sql`](sql/02_sales_overview.sql) | Revenue/orders/AOV by month and quarter, growth, weekday seasonality, basket size |
| [`sql/03_customers.sql`](sql/03_customers.sql) | Repeat-purchase rate, geography, RFM-style segments, cohort retention |
| [`sql/04_products_sellers.sql`](sql/04_products_sellers.sql) | Top categories (English), seller concentration, price bands |
| [`sql/05_delivery_reviews.sql`](sql/05_delivery_reviews.sql) | Delivery time, late rate, delay vs review score, freight vs satisfaction |
| [`sql/06_payments.sql`](sql/06_payments.sql) | Payment mix, installment behavior, payment-to-order reconciliation |

SQL techniques used throughout: CTEs, window functions (`ROW_NUMBER`,
`RANK`, `LAG`, `NTILE`, running totals), multi-table joins, `CASE` banding,
date truncation/differences, and percentile aggregates. Dialect: **DuckDB**
(mostly standard SQL).

## Schema

```mermaid
erDiagram
    customers ||--o{ orders : "customer_id (per order)"
    orders ||--o{ order_items : order_id
    orders ||--o{ order_payments : order_id
    orders ||--o{ order_reviews : order_id
    products ||--o{ order_items : product_id
    sellers ||--o{ order_items : seller_id
    category_translation ||--o{ products : product_category_name
```

| Table | Rows | Grain |
|---|---:|---|
| orders | 99,441 | one row per order |
| order_items | 112,650 | one row per item in an order |
| order_payments | 103,886 | one row per payment tender |
| order_reviews | 99,224 | reviews (duplicates per order exist) |
| customers | 99,441 | one row per order's customer record |
| products | 32,951 | one row per product |
| sellers | 3,095 | one row per seller |
| category_translation | 71 | Portuguese → English category names |

## Reproduce it

```bash
pip install -r requirements.txt
python scripts/build_database.py   # downloads data, builds DuckDB, runs all SQL
python scripts/make_charts.py      # renders reports/figures/*.svg
```

`build_database.py` verifies every table's row count against the known
source values and fails loudly on a mismatch. Each query is preceded by a
`-- @result: name` marker; outputs land in `results/<name>.csv`.

## Definitions and traps handled

- **Revenue** = `SUM(order_items.price)` excluding `canceled`/`unavailable`
  orders; freight is always reported separately.
- **Repeat customers** are counted on `customer_unique_id`, never
  `customer_id` (which is unique per order by construction).
- **Trend window:** 2016 is a launch stub (293 orders) and Sep–Oct 2018 are
  incomplete in the extract, so growth analysis uses Jan 2017 – Aug 2018.
- **Reviews** are deduplicated to the latest review per order before any
  satisfaction metric (99,224 review rows cover 98,673 orders).
- **Payments** are aggregated per order before reconciling against
  items + freight, because vouchers/split tenders create multiple rows.

## Limitations

- Snapshot ends in **2018**; nothing here describes today's marketplace.
- IDs are anonymized; no product names, no customer demographics beyond
  city/state, and the geolocation table is excluded from this project.
- Review scores are observational — late delivery correlates with low
  scores, but product quality and price also contribute.
- 610 products have no category and 13 category names have no English
  translation; they are kept and labelled, not dropped.

## Data source and license

Brazilian E-Commerce Public Dataset by Olist, via
[Kaggle](https://www.kaggle.com/datasets/olistbr/brazilian-ecommerce),
licensed **CC BY-NC-SA 4.0**. Raw CSVs are not committed to this repository;
see [`data/README.md`](data/README.md) for download instructions and SHA-256
hashes of the files behind these results. Full findings:
[`reports/findings.md`](reports/findings.md).

## Skills demonstrated

SQL EDA (CTEs, window functions, cohort and RFM analysis) · data-quality
auditing · multi-table relational modelling · payment reconciliation ·
reproducible pipelines (Python + DuckDB) · data visualization (matplotlib).
