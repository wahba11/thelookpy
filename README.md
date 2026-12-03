# TheLook eCommerce — Analytics Project

A portfolio project built on the TheLook eCommerce dataset (7 CSV files), covering the full
pipeline: data cleaning in Python, modeling and analysis in SQL Server, and a Power BI dashboard.

> **Note on the data:** This dataset is synthetic. User ages, order volumes, and in particular the
> `events` user-tracking behavior described below are generated, not real user behavior. The value
> of this project is in the method — data cleaning, modeling decisions, SQL logic, and dashboard
> design — not in the business conclusions themselves.

## Dashboard

### Overview
![Overview dashboard](images/overview.png)

### Customers (RFM)
![Customers RFM dashboard](images/customers-rfm.png)

### Retention (Cohort)
![Retention cohort dashboard](images/retention-cohort.png)

### Operations
![Operations dashboard](images/operations.png)

## Pipeline

```
7 CSV files  →  Python (pandas) cleaning  →  SQL Server (schema + views)  →  Power BI (model + dashboard)
```

1. **Python** — profiled and cleaned the 7 source files, then loaded them into SQL Server.
2. **SQL Server** — built a relational schema with primary/foreign keys, then layered business-logic
   views on top (revenue classification, time-series, RFM, cohort retention, operations).
3. **Power BI** — imported the views, built a star-schema model with a dedicated `Dates` table and a
   `_Measures` table, and designed a 4-page dashboard.

Full details of every decision and why it was made are in **`data_quality_log.md`**.

## Dataset

| Table | Rows (after cleaning) | Notes |
|---|---|---|
| distribution_centers | 10 | Dimension |
| users | 100,000 | Dimension |
| products | 29,120 | Dimension |
| orders | 125,226 | Fact |
| order_items | 181,759 | Fact |
| inventory_items | 490,705 | Fact |
| events | 2,431,963 | Fact (user behavior log) |

## 1. Python cleaning (`notebooks/thelookpy.ipynb`)

Key issues found and how they were handled (see the log for the full list):

- Two timestamp formats in the same column (with/without fractional seconds), all UTC — parsed
  with `format='ISO8601'` and verified zero rows lost.
- `order_items.created_at` was found to be unreliable (35,872 rows shipped *before* their own
  `created_at`); investigation showed `orders.created_at` is the trustworthy order date, confirmed
  by a 100% match on `shipped_at` between the two tables.
- Duplicate/inconsistent country names (`Brasil`, `Deutschland`, `España`) mapped to English.
- Missing `product.name` / `product.brand` filled with `Unknown`; 7 redundant `product_*` columns in
  `inventory_items` verified as exact copies of `products` and dropped.
- `events.user_id` is only populated for users who eventually converted or logged in — a key finding
  that shaped the SQL and Power BI work later (see Operations page).

## 2. SQL Server (`/sql`)

- `TheLookSQLQuery.sql` — the full SQL Server script: row-count and exploration queries plus
  12 views, in dependency order:

| View | Purpose |
|---|---|
| `vw_confirmed_revenue` | Complete + Shipped order_items — realized revenue |
| `vw_potential_revenue` | Processing order_items — could still be cancelled |
| `vw_returns` | Returned order_items — revenue realized then reversed |
| `vw_cancelled` | Cancelled order_items — no revenue, no cost |
| `vw_conf_revenue_growth_rate` | Monthly revenue with month-over-month growth % (`LAG`) |
| `vw_confirmedTopProductRevenue` | Top-revenue category per month (`RANK`) |
| `vw_RFM` / `RFM_Segment` | Recency, Frequency, Monetary scoring (`NTILE`) and segmentation |
| `vw_Cohort_Retention` | Customer retention by signup month and months-since-first-order |
| `vw_ReturnRate` | Monthly return rate (`FULL JOIN`, safe division) |
| `vw_Average_delivery_days` | Average days from shipped to delivered, by month |
| `vw_user_event_activity` | Per-stage event activity (replaces a conversion funnel — see below) |

- `01_monthly_revenue.sql` — monthly confirmed revenue from `vw_confirmed_revenue`,
  month labelled MM-YYYY (e.g. 01-2019).

### Notable finding: the conversion funnel isn't measurable

`events.user_id` is populated only for users who eventually converted or logged in. The distinct
user count is **identical (80,044)** across `product`, `department`, `cart`, and `purchase` —
a real funnel would show drop-off between stages, but this field can't show one. `vw_user_event_activity`
reports total events, distinct known users, and average events per user per stage instead of a funnel.

## 3. Power BI (`pbix/TheLook.pbix`)

**Model:** star schema — `Dates`, `products`, and `users` as dimensions, connected (single direction,
one-to-many) to the SQL views as facts. A `_Measures` table holds all DAX measures separately from
the data tables.

**Pages:**

1. **Overview** — confirmed/net revenue, orders, AOV, return rate; monthly revenue trend; top
   category by month; Month/Category/Country slicers.
2. **Customers (RFM)** — segment counts (Champion, New Customer, At Risk, Lost, Other); segment
   distribution; Recency-vs-Monetary scatter; sortable customer table.
3. **Retention (Cohort)** — cohort retention matrix (heatmap) and new-customers-per-cohort chart.
4. **Operations** — delivery time, cancellations, return rate trend, and user event activity.

### Key DAX measures

- `Total Confirmed Revenue`, `Total Returned Revenue`, `Net Revenue`, `Total Orders`, `Avg Order Price`
- `Overall Return Rate %` — `Returns ÷ (Confirmed + Returns)`, not `Returns ÷ Confirmed` (returned
  items were part of the shipments before being sent back)
- `RFM Champions/At Risk/Lost/New Customers Users` — `DISTINCTCOUNT` with a segment filter
- `Cohort Size` / `Retention %` — `CALCULATE` with `REMOVEFILTERS` on the index column, to compare
  each cohort against its own starting size rather than the whole table

## What this project demonstrates

- Investigating and resolving real data-quality issues (conflicting dates, denormalized duplicate
  columns, skewed distributions) rather than assuming clean input.
- Recognizing when a standard technique doesn't fit the data (`NTILE` on a heavily skewed `Frequency`
  column) and adjusting the method instead of forcing it.
- Defining business logic explicitly and documenting the reasoning (what counts as "revenue",
  why a funnel isn't measurable here) instead of presenting numbers without context.
- Building a maintainable Power BI model (star schema, separated measures table, verified
  relationships) rather than a flat, ad-hoc report.

## Files in this repository

```
notebooks/thelookpy.ipynb    (Python cleaning notebook)
sql/TheLookSQLQuery.sql      (SQL Server views and exploration queries)
sql/01_monthly_revenue.sql   (monthly confirmed revenue)
pbix/TheLook.pbix            (Power BI file, 4 pages)
images/                      (dashboard screenshots: Overview, Customers/RFM, Retention, Operations)
data_quality_log.md          (full decision log — Python, SQL, and modeling)
thelookpy.log                (verified notebook run log)
thelookpy_sql.log            (SQL analysis log)
logger.py                    (reusable logging setup for the notebook)
README.md                    (this file)
```
