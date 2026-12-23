# Findings — Olist E-Commerce SQL EDA

All numbers are outputs of the queries in `sql/`, exported to `results/`.
Revenue = item price (freight excluded), canceled/unavailable orders
excluded, unless stated otherwise. Currency: Brazilian reais (BRL).

## 1. Data quality first (`01_data_quality.sql`)

- 8 tables load with the exact published row counts (orders/customers
  99,441; items 112,650; payments 103,886; reviews 99,224; products
  32,951; sellers 3,095; translations 71).
- Order status: 97.02% delivered, 1.11% shipped, 0.63% canceled, 0.61%
  unavailable, the rest invoiced/processing/created/approved.
- Coverage: purchases 2016-09-04 to 2018-10-17, but 2016 contains only
  293 orders and Sep–Oct 2018 only a handful of rows — both edges are
  extract artifacts, so trends use Jan 2017 – Aug 2018.
- Missing timestamps are structural: 160 orders lack approval time,
  1,783 lack carrier handover, 2,965 lack customer delivery (mostly
  non-delivered statuses).
- Keys: `order_id` and `customer_id` are unique; `customer_unique_id`
  has 96,096 distinct people behind 99,441 customer rows — the gap is
  repeat buyers. Reviews repeat: 99,224 rows, 98,410 distinct review IDs,
  98,673 distinct orders.
- Referential integrity is clean: zero orphan items/payments/reviews.
  775 orders have no items and 1 order has items but no payment.
- 610 of 32,951 products (1.85%) have no category; 13 products carry a
  category with no English translation.

## 2. Sales overview (`02_sales_overview.sql`)

- Headline: 98,199 orders with items, 112,101 items sold,
  **R$ 13,494,400.74 revenue**, R$ 2,241,126.29 freight (16.61% of
  revenue), **AOV R$ 137.42**.
- Monthly revenue climbs from R$ 120,098 (Jan 2017, 787 orders) to a
  ~R$ 0.85–0.99M plateau in 2018; the best complete month is Apr 2018
  (R$ 993,592.98). AOV drifts down from ~R$ 152 in early 2017 to
  ~R$ 126–145 in 2018 — growth came from order volume, not basket size.
- Quarterly growth decelerates steadily: +75.47% (Q2 2017), +30.70%,
  +43.06%, +14.89%, +3.09% (Q2 2018).
- Weekday pattern (2017-01..2018-08): Monday is the biggest order day
  (16.27% of orders), Saturday the smallest (10.95%); Sunday takes 12.06%.
- Baskets are tiny: 90.06% of orders have exactly one item, 7.63% have
  two, and only ~0.5% have four or more.

## 3. Customers (`03_customers.sql`)

- **Repeat rate is 3.04%**: of 94,990 unique customers with a valid
  order, 92,102 bought once and 2,888 bought again; average orders per
  customer is 1.034. This is a one-and-done marketplace in this window.
- Cohort retention confirms it: the Jan 2017 cohort (752 customers) has
  at most 0.40% active in any of the following six months.
- Geography is concentrated: São Paulo state 38.27% of revenue
  (41,125 orders, AOV R$ 125.57 — the lowest of the top states), Rio de
  Janeiro 13.43% (AOV R$ 142.68), Minas Gerais 11.66%. Top cities:
  São Paulo (15,291 orders, R$ 1.90M), Rio de Janeiro (6,800), Belo
  Horizonte (2,737), Brasília (2,111), Curitiba (1,502).
- RFM-style segments (NTILE quintiles): "Champions" (recent + high spend)
  are 15,721 customers averaging R$ 271.14 and R$ 4.26M total;
  "At risk (was valuable)" 14,701 customers / R$ 4.12M; "Lapsed" is the
  largest group at 23,293 customers but only R$ 1.31M. Because frequency
  is ~1 for almost everyone, recency and spend do the real segmentation.

## 4. Products and sellers (`04_products_sellers.sql`)

- Top categories by revenue: health_beauty R$ 1,255,695 (9.31%),
  watches_gifts R$ 1,198,185 (8.88%, highest average item price in the
  top 10 at R$ 200.70), bed_bath_table R$ 1,035,964 (7.68%, most items
  at 11,097), sports_leisure 7.26%, computers_accessories 6.70%.
  The top 10 categories together are 62.37% of revenue.
- Seller concentration is much sharper than category concentration:
  top 1% of 3,053 active sellers take 25.77% of revenue, top 5% take
  53.15%, top 10% take 67.43%; the bottom half share 3.25%. The single
  largest seller is 1.70% of revenue (R$ 229,238, Guariba/SP).
- Sellers cluster in São Paulo state even more than customers do:
  São Paulo state hosts 1,822 of 3,053 active sellers and 64.38% of
  seller revenue, versus 38.27% of customer-side revenue.
- Price bands: items under R$ 100 are 64.09% of items but only 27.30%
  of revenue; items at R$ 500+ are 2.86% of items and 21.89% of revenue.

## 5. Delivery and reviews (`05_delivery_reviews.sql`)

- Delivered orders (96,470 with a delivery date): average delivery
  12.5 days, median 10, p90 23, max 210. **6.77% arrive late** versus
  the estimate; when late, they are late by 10.62 days on average.
  Estimates are conservative — early orders beat them by 13.51 days.
- Review scores (latest review per order, 98,673 orders): 57.77% five
  stars, 19.30% four, 8.24% three, 3.17% two, 11.52% one.
- Delay vs score is the strongest relationship in the dataset:
  7+ days early → 4.31 average, 9.00% low scores; on estimate day →
  4.03; 1–3 days late → 3.29 (32.13% low); 4–7 days late → 2.11
  (67.62% low); 8+ days late → **1.70 (79.29% low)**.
- Late rate by state (≥500 delivered orders): Maranhão 19.67% (avg
  21.51 days), Ceará 15.32%, Bahia 14.04%, Rio de Janeiro 13.47% —
  versus São Paulo 5.89% (8.70 days) and Paraná 5.00%. Distance from
  the São Paulo seller base shows up directly in customer experience.
- Freight burden matters much less: average score only falls from 4.21
  (freight <10% of price) to 4.03 (freight exceeds price).

## 6. Payments (`06_payments.sql`)

- Mix by value: credit card 78.34% (R$ 12.54M, 76,505 orders), boleto
  17.92% (R$ 2.87M), voucher 2.37%, debit card 1.36%, 3 not_defined
  rows worth R$ 0.
- Installments: 33.15% of card payments are single-payment (avg
  R$ 95.87); 29.79% use 2–3x (R$ 134.23); 21.17% use 4–6x
  (R$ 181.32); 15.45% use 7–10x (R$ 333.83); 0.44% use 11x+.
  Bigger tickets are split more (see `installments_vs_ticket.csv`).
  Two card rows have 0 installments — a data anomaly, kept visible.
- Reconciliation: 98.91% of orders (98,362) reconcile payments to
  items + freight within R$ 0.01. 264 orders overpay by R$ 11.63 on
  average (vouchers/fees), 39 underpay, 775 have payments but no items
  (the canceled/unavailable tail), 1 has items but no payment.
- Split tenders are rare: 97.02% of orders have a single payment row;
  2.40% have two, and most of those mix types (1,870 of 2,382).

## What I would do next

- Retention is the obvious lever: with a 3.04% repeat rate, even a small
  improvement outweighs acquisition growth at the 2018 plateau.
- Delivery promises by state: estimates are padded nationally (13.51
  days early on average) yet still missed in the North/Northeast —
  state-level estimate calibration would cut both padding and lateness.
- Seller risk: two-thirds of revenue depends on the top 10% of sellers;
  churn or quality issues there are marketplace-level risks.
