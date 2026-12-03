# Olist E-commerce SQL Analysis

[Українська версія](README.md)

A SQL portfolio project on data from Olist, a Brazilian marketplace: 99,441 orders placed between September 2016 and October 2018. I loaded 9 CSV files into PostgreSQL, checked data quality, and used the database to answer 10 questions about sales, customers, and delivery.

Tools: PostgreSQL, DBeaver.

## What the data shows

Customers rarely come back. Out of 93,358 buyers, 2,801 placed a second order. That is 3% of customers, and they account for only 5.5% of revenue. Across monthly cohorts, 0.2% to 0.7% of customers return in the month after their first purchase.

Review scores depend heavily on whether the parcel arrived by the promised date:

| Delivery | Orders | Avg. score | Scores of 1–2 |
|---|---:|---:|---:|
| on time or early | 89,443 | 4.29 | 9.2% |
| 1–3 days late | 1,852 | 3.29 | 32.2% |
| 4–7 days late | 1,748 | 2.11 | 67.6% |
| more than 7 days late | 2,781 | 1.70 | 79.2% |

Late deliveries are most common in the northeastern states: Alagoas (21.4%), Maranhão (17.4%), Sergipe (15.2%). In São Paulo only 4.5% of orders arrive late, and delivery takes 8.8 days on average.

São Paulo brings in 38% of revenue. Together with Rio de Janeiro and Minas Gerais, it is 63%.

Customers who spent 180 BRL or more (the top 20%) generated 57% of revenue.

Monthly revenue grew from 112K BRL in January 2017 to 925K in January 2018. From then until August 2018 it stayed between 826K and 978K. The biggest jump came in November 2017 (Black Friday, +52% over October), followed by a 27% drop in December.

## What could be done about it

These are my assumptions based on the numbers above. Testing them takes an experiment, not a SQL query.

Repeat purchases. Right now almost every order comes from a new customer the store had to pay to acquire. I would start small: a discount code for a second order sent in the post-delivery email, compared against a control group.

Delivery estimates for the northeast. Scores drop when a parcel arrives later than promised. In Amazonas delivery takes 26 days on average, yet only 2.8% of orders are late because the estimate there is realistic. So for Alagoas or Maranhão it is cheaper to first make the promised date more honest, and only then look for another carrier.

November. Sales peak around Black Friday, so stock and ad budget should be planned for it in advance.

## Data

[Brazilian E-Commerce Public Dataset by Olist](https://www.kaggle.com/datasets/olistbr/brazilian-ecommerce) on Kaggle: 9 tables, about 100K orders, and a million rows of geolocation data.

![ER diagram](images/er_diagram.png)

Things to know before reading the queries:

- Only delivered orders (`delivered`) are counted: 96,478 out of 99,441.
- Revenue is the sum of `price` from `order_items` and does not include shipping.
- A customer is identified by `customer_unique_id`. Olist creates a new `customer_id` for every order, so using it would make every buyer look new.
- Monthly trends cover January 2017 to August 2018. The dataset has only a few hundred orders for 2016 and for September–October 2018.

## Files

- `sql/01_create_and_load_olist.sql`: tables with primary and foreign keys, CSV loading with `COPY`, indexes.
- `sql/02_data_checks.sql`: order statuses, missing dates, duplicate customers, mismatches between payments and item totals.
- `sql/03_analysis.sql`: 10 queries, each with the question it answers written above it.

## Questions and queries

| # | Question | SQL | Answer |
|---|---|---|---|
| 1 | Overall metrics | CTE, `COUNT(DISTINCT)` | 96,478 orders, 13.2M BRL, average order 137 BRL |
| 2 | Revenue by month | `DATE_TRUNC`, `GROUP BY` | from 112K to 988K BRL per month |
| 3 | Month-over-month change | `LAG` | Nov 2017 +52%, Dec 2017 −27% |
| 4 | Revenue share by state | `SUM() OVER ()`, running total | SP 38%, top three states 63% |
| 5 | Top 3 categories in the five largest states | `ROW_NUMBER() OVER (PARTITION BY)` | mostly bed_bath_table, health_beauty, watches_gifts |
| 6 | Customer segments by total spend | `PERCENTILE_CONT`, `CASE WHEN` | top 20% bring 57% of revenue |
| 7 | Repeat customers | `HAVING`, `LEFT JOIN`, `FILTER` | 3% of customers, 5.5% of revenue |
| 8 | Cohort retention | `MIN() OVER`, `FIRST_VALUE`, `AGE` | 0.2–0.7% after one month |
| 9 | Late deliveries by state | `EXTRACT(EPOCH)`, `FILTER`, `HAVING` | AL 21.4%, SP 4.5% |
| 10 | Late delivery vs. review score | `CASE WHEN`, CTE | 4.29 on time, 1.70 when over a week late |

## How to run

1. Install PostgreSQL and create a database called `ecommerce`.
2. Download the CSV files from Kaggle and set your folder path in `01_create_and_load_olist.sql`.
3. Run `01`, `02`, `03` in order. In DBeaver, Alt+X runs the whole script.

## Next steps

A Power BI dashboard built on these queries. I also want to look at sellers: `order_items` has `shipping_limit_date`, which makes it possible to find the sellers who most often hand parcels to the carrier late. And I plan to replace the single-metric spend segmentation with RFM segmentation.
