# SQL Business Analysis (MySQL)

**48 business queries** on an e-commerce sales database, using **joins, CTEs (including a recursive CTE), window functions, subqueries, CASE pivots and a view**. Each query answers a specific business question and is tested end to end.

## Database
[Olist Brazilian E-Commerce Public Dataset](https://www.kaggle.com/datasets/olistbr/brazilian-ecommerce) (CC BY-NC-SA 4.0): ~100K orders, Sep 2016 to Oct 2018, loaded into 6 related tables.

```
customers 1──* orders 1──* order_items *──1 products
                   │                  *──1 sellers
                   └──* order_payments
```

| Table | Rows |
|---|---|
| customers | 99,441 |
| orders | 99,441 |
| order_items | 112,650 |
| order_payments | 103,886 |
| products | 32,951 |
| sellers | 3,095 |

Conventions: **revenue** = `SUM(order_items.price)` on `delivered` orders (freight excluded). Data before Jan 2017 and after Aug 2018 is sparse, so monthly trend queries use Jan 2017 to Aug 2018. `customer_id` is per order; `customer_unique_id` identifies the actual person.

## Project structure
```
.
├── clean_data.py              # raw CSVs -> MySQL-ready CSVs (dates, headers, NULLs)
├── database/
│   ├── 01_schema.sql          # tables, keys, indexes
│   └── 02_load_data.sql       # LOAD DATA + row-count check
├── queries/
│   ├── 01_joins_aggregations.sql   # Q1-Q14
│   ├── 02_ctes.sql                 # Q15-Q28
│   ├── 03_window_functions.sql     # Q29-Q42
│   └── 04_advanced_business.sql    # Q43-Q48
├── results/                   # captured output of every query
└── data/                      # CSVs go here (not committed)
```

## Setup
1. Download the Olist CSVs (orders, customers, order_items, order_payments, products, sellers) from [Kaggle](https://www.kaggle.com/datasets/olistbr/brazilian-ecommerce) into `data/`. Keep the original file names (`olist_orders_dataset.csv`, ...).
2. Clean and load:
```bash
pip install -r requirements.txt
python clean_data.py
mysql --local-infile=1 -u root -p < database/01_schema.sql
mysql --local-infile=1 -u root -p < database/02_load_data.sql
```
3. Run any section, e.g. `mysql -u root -p -t < queries/03_window_functions.sql`.

Requires MySQL 8.0+ (CTEs and window functions). The server must allow `local_infile`; if loading fails, run `SET GLOBAL local_infile = 1;` first.
Tested on MariaDB 10.11 (MySQL-compatible); I have not run it on Oracle MySQL itself.

## Query index
| Section | Queries | Topics |
|---|---|---|
| Joins & aggregations | Q1-Q14 | order status mix, monthly revenue, top categories/states/sellers, payment mix, delivery time and late rate, items per order, anti-join (unsold products), repeat buyers, freight share, same-state vs cross-state shipping, weekday pattern |
| CTEs | Q15-Q28 | AOV, category share, repeat rate, cohort retention, seller reliability, payment reconciliation, above-average customers, category growth, **recursive calendar**, Pareto (80/20), seller concentration, state vs national benchmark, installment bands |
| Window functions | Q29-Q42 | `ROW_NUMBER`/`RANK`/`DENSE_RANK`, top-N per group, `LAG` (MoM, YoY), running total, moving average, partitioned share, `FIRST_VALUE`/`LAST_VALUE`, `NTILE` deciles, `CUME_DIST` percentiles, gap to top seller |
| Advanced | Q43-Q48 | Black Friday spike vs trailing average, customer lifetime value ranking, CASE pivot, delivery bands, reusable **view** (`v_order_summary`) |

## Selected findings
- **Growth:** monthly revenue rose from ~112K BRL (Jan 2017) to ~975K (Apr-May 2018). November 2017 jumped 52% month over month, and **24 Nov 2017 (Black Friday) had 1,176 orders vs a trailing 7-day average of 207 (+469%).**
- **Concentration:** 18 of 72 categories make 80% of revenue. The top 10% of sellers earn **67%** of revenue; the top 10% of customers account for **41%**.
- **Top categories:** health_beauty (1.23M BRL), watches_gifts (1.17M), bed_bath_table (1.02M).
- **Geography:** São Paulo is 38% of revenue and gets the fastest delivery (8.7 days). Northern states are slowest (AM 26 days) and Alagoas has the highest late rate (23.9%).
- **Delivery:** the 12% of orders that take over 21 days are late 52% of the time, versus 1% for orders delivered within 7 days.
- **Retention:** only 3.0% of customers ordered twice, and just 1-2% of each monthly cohort returned within 90 days.
- **Payments:** credit card is about 80% of payment value (3.5 installments on average); 90% of orders contain a single item.
- **Data quality:** 0.25% of orders have payments that differ from items + freight by more than 1 BRL (Q20).

## Notes and limitations
- Source dates were `dd-mm-yyyy`; `clean_data.py` converts them to ISO format.
- Year-over-year growth for early 2018 (Q32) is inflated by the small Jan 2017 base.
- The dataset is a 2016-2018 sample from one marketplace, so results are historical.

## Credits
Data: Olist, Brazilian E-Commerce Public Dataset (CC BY-NC-SA 4.0).

## Author
Your Name · [LinkedIn](https://linkedin.com/in/your-profile) · [GitHub](https://github.com/your-username)
