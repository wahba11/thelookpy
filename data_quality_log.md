# Data Quality & Decisions Log – TheLook eCommerce

Covers both stages of the project: Python cleaning (sections 1-8) and SQL views / business logic (section 9).

Status: **Done** = applied. **No change** = checked, nothing to fix. **SQL** = handled in a SQL view rather than in Python.

## 1. Dates and time zones

| Table | Check | Finding | Decision | Status |
|---|---|---|---|---|
| events, inventory_items, order_items, orders, users | Date format | Two formats in the same column (with and without fractional seconds), all with a UTC offset | Parsed with `format='ISO8601'`, `utc=True`, without `errors='coerce'` | Done |
| same tables | Rows lost in conversion | Non-null counts before and after are identical in every date column | None | Done |
| order_items | `shipped_at` before `created_at` | 35,872 rows (about 30% of shipped rows) | `created_at` in order_items is not reliable. Renamed to `item_created_at`; the order date used everywhere is `orders.created_at` | Done |
| orders | `shipped_at` before `created_at` | 0 rows | None | No change |
| order_items vs orders | `orders.created_at` after item `shipped_at` | 0 rows | Confirms `orders.created_at` is the reliable date | No change |
| order_items, orders | `delivered_at` before `shipped_at`, `returned_at` before `delivered_at` | 0 rows | None | No change |
| all tables | Date range | Data runs from 2019 to about 2024-01-21 (orders) / 2024-01-27 (deliveries/returns of late orders) | January 2024 is a partial month; excluded or flagged in any month-over-month trend | SQL |
| all tables | Time zone for loading | Columns were timezone-aware (UTC) in pandas | Removed with `.dt.tz_localize(None)` before loading; stored as DATETIME2 in SQL, understood as UTC | Done |

## 2. Duplicates and keys

| Table | Check | Finding | Decision | Status |
|---|---|---|---|---|
| all tables | Fully duplicated rows | 0 | None | No change |
| all tables | ID uniqueness | Unique ids in every table | None | No change |
| users | `email` uniqueness | 84,011 unique values for 100,000 rows | Kept; never used as a key | No change |

## 3. Relationships (orphans)

| Child | Parent | Orphans | Status |
|---|---|---|---|
| events.user_id (non-null only) | users.id | 0 | No change |
| inventory_items.product_id | products.id | 0 | No change |
| order_items.order_id | orders.order_id | 0 | No change |
| order_items.user_id | users.id | 0 | No change |
| order_items.product_id | products.id | 0 | No change |
| order_items.inventory_item_id | inventory_items.id | 0 | No change |
| orders.user_id | users.id | 0 | No change |
| products.distribution_center_id | distribution_centers.id | 0 | No change |

Reverse direction (analysis, not cleaning): 74 products never sold, 19,956 users with no orders. Not corrected; available for SQL analysis.

## 4. Consistency between tables

| Check | Finding | Decision | Status |
|---|---|---|---|
| order_items.user_id vs orders.user_id | 0 mismatches | None | No change |
| order_items.status vs orders.status | 0 mismatches | None | No change |
| orders.gender vs users.gender | 0 mismatches | `orders.gender` kept as a denormalized copy of `users.gender` | No change |
| orders.num_of_item vs item rows per order | 0 mismatches (181,759 items total) | None | No change |
| order_items.status vs date columns | Consistent: Cancelled/Processing have no shipped date; Shipped has shipped only; Complete has shipped+delivered; Returned has all three | None | No change |

## 5. Values

| Table | Check | Finding | Decision | Status |
|---|---|---|---|---|
| order_items | `status` values | 5 clean values: Shipped, Complete, Processing, Cancelled, Returned | Revenue classification defined in section 9 | SQL |
| users | `age` | Range 12-70, evenly distributed; 10,150 users under 18 | Kept as is | No change |
| order_items, products | Prices below 1 USD | 10 order_items rows, all product 14235 (price 0.02); 13 products with cost below 1 | Kept; flagged as outliers | No change |
| users | `country` naming | `Brasil` (14,507), `Deutschland` (2), `Espana` (2) next to English names | Mapped to `Brazil`, `Germany`, `Spain` | Done |

## 6. Missing values and redundant columns

| Table | Column | Count | Decision | Status |
|---|---|---|---|---|
| products | `name` | 2 | Filled with `Unknown` | Done |
| products | `brand` | 24 | Filled with `Unknown` | Done |
| inventory_items | `product_name`, `product_brand`, `product_category`, `product_department`, `product_sku`, `product_retail_price`, `product_distribution_center_id` | 29/401 nulls (same products as above) | All 7 columns verified as exact copies of `products` (0 mismatches each); dropped. Product details now come from a join on `product_id` | Done |
| users | `city` | 958 | Filled with `Unknown`; no source to recover it (checked postal code match: 0 recoverable) | Done |
| events | `city` | 23,080 | Filled with `Unknown`; no source to recover it | Done |
| events | `user_id` | 1,125,671 | Kept as NULL (anonymous visitors); converted to nullable integer | Done |
| inventory_items | `sold_at` | 308,946 | Kept (item not sold yet) | No change |
| orders, order_items | `shipped_at`, `delivered_at`, `returned_at` | various | Kept (order has not reached that stage) | No change |

## 7. Row counts after loading to SQL

| Table | Rows |
|---|---|
| distribution_centers | 10 |
| users | 100,000 |
| products | 29,120 |
| orders | 125,226 |
| inventory_items | 490,705 |
| order_items | 181,759 |
| events | 2,431,963 |

All matched on load; no rows lost or duplicated.

## 8. Design decisions (Python / loading)

- All timestamps stored in UTC, with the full time, as `DATETIME2`.
- Product details live only in `products`; other tables reference `product_id`.
- Prices rounded before loading: `retail_price` and `sale_price` to 2 decimals, `cost` to 4 decimals (floating-point noise, not real precision).
- Column names renamed to match the SQL schema (`id` to `user_id`/`dis_id`/`inv_id`, `name`/`brand` to `product_name`/`product_brand`) only at load time, keeping the original DataFrames unchanged.

## 9. SQL views - business logic decisions

| View | Logic | Reason |
|---|---|---|
| `vw_confirmed_revenue` | `status IN ('Complete','Shipped')` | Shipped is treated as realized revenue: inventory left the warehouse and cost was incurred, even if not yet delivered |
| `vw_potential_revenue` | `status = 'Processing'` | Order could still be cancelled; not yet realized |
| `vw_cancelled` | `status = 'Cancelled'` | Cancelled before shipping; no revenue, no cost |
| `vw_returns` | `status = 'Returned'` | Revenue initially realized, later reversed; kept separate for gross/net analysis |
| Coverage check | confirmed(100,049) + potential(36,388) + returns(18,232) + cancelled(27,090) = 181,759 | Confirms the four views cover every order_items row exactly once |
| `vw_conf_revenue_growth_rate` | Monthly revenue with `LAG` over `Month_start` (a real date, not the text label) for growth %; `CAST ... AS DECIMAL(10,2)` to avoid trailing zeros from FLOAT display | Text month labels sort alphabetically, not chronologically - `Month_start` fixes that |
| `vw_confirmedTopProductRevenue` | Monthly revenue per `products.category`, `RANK() OVER (PARTITION BY Month_start ORDER BY Total_Revenue DESC)`, filtered to rank 1 | Top category changes month to month; window function computed in an inner CTE, filtered in an outer query (can't filter on a window function in the same SELECT) |
| `vw_RFM` | Recency = days between each customer's last confirmed order and the max order date in the whole table; Frequency = `COUNT(DISTINCT order_id)`; Monetary = `SUM(sale_price)`; `NTILE(5)` for R and M scores, with `user_id` as a tie-breaker for determinism | `NTILE` on Monetary is fine (continuous values, even distribution across all 5 tiers). `NTILE` on Frequency is NOT used for the final segment: 76% of customers have Frequency=1, so `NTILE(5)` split identical values across tiers 1-4 |
| `RFM_Segment` | Classification uses raw `Frequency` value directly (1 / 2-3 / 4+) instead of `F_Score`, combined with `R_Score` and `M_Score` in a `CASE WHEN` (Champion / New Customer / At Risk / Lost / Other) | Keeps the segment meaningful given the skewed Frequency distribution |
| `vw_Cohort_Retention` | Cohort month = month of each customer's first confirmed order (not first order regardless of status); `Cohort_Index = DATEDIFF(month, first_order, order_date)`, counted as `COUNT(DISTINCT user_id)` per (Cohort_Month, Cohort_Index) | Consistency: retention should reflect real purchase behavior, not orders that were later cancelled |
| `vw_ReturnRate` | `Return_Rate = Returned_Items / (Shipped_Items + Returned_Items)`, using `FULL JOIN` between the two monthly aggregates and `COALESCE`/`ISNULL` to avoid losing a month that exists in only one side | Denominator must include returned items, since they were part of the shipments before being sent back; `FULL JOIN` protects against a month appearing in only one of the two source views |
| `vw_Average_delivery_days` | `AVG(CAST(DATEDIFF(day, shipped_at, delivered_at) AS DECIMAL(10,2)))`, grouped by order month, only where `delivered_at IS NOT NULL` | `AVG` on an INT expression truncates the result (confirmed with a sanity check: individual day differences ranged 0-5, but un-cast AVG returned a flat 2 for nearly every month) |
| `vw_user_event_activity` | Replaces a planned conversion funnel. For `event_type IN ('product','department','cart','purchase')` with non-null `user_id`, the distinct user count is identical (80,044) in all four stages | `events.user_id` is populated only for users who eventually converted/logged in; anonymous sessions (46% of all events) never get a user_id and can't be tracked across stages. A real funnel isn't measurable with this field, so the view reports total events, distinct known users, and average events per user per stage instead. `events.cancel` has 0 non-null user_id (100%) and is excluded entirely |

## 10. Known limitation

The dataset is synthetic. Ages, order volumes, and especially the `events` user-tracking behavior described above are generated, not real user behavior. Conclusions describe patterns in this dataset and the method used to find them, not real business performance.

## 11. Power BI modeling decisions

| Area | Decision | Reason |
|---|---|---|
| Model shape | Star schema: `Dates`, `products`, `users` as dimensions; the 11 SQL views as facts; each connected to dimensions individually (single direction, one-to-many) | Avoids ambiguous paths that appear when two fact tables are related directly to each other |
| `Dates` table | Built with `CALENDAR` filtered to month-end dates only (`[Date] = EOMONTH([Date], 0)`), not every day | All source views are already monthly; a daily calendar made `Month_Start` non-unique, which flipped the relationship cardinality to Many-to-One on the wrong side |
| Date columns from SQL | Converted from `Date/Time` to `Date` type in Power Query before building relationships | Columns showed a full timestamp from SQL Server; relationships need to match on the date value only |
| Measures table | A separate `_Measures` table (empty except for one hidden key column, since Power BI won't load a table with zero columns) holds every DAX measure | Keeps calculation logic separate from the raw data tables, standard practice for maintainable models |
| `Overall Return Rate %` | `DIVIDE(COUNTROWS(Returns), COUNTROWS('Confirmed Revenue') + COUNTROWS(Returns))` | Same logic as `vw_ReturnRate` in SQL: returned items were part of the shipments before being reversed, so they belong in the denominator |
| `Confirmed Orders %` | Denominator is Confirmed + Potential + Returns revenue only, not + Cancelled Orders | Cancelled orders carry no revenue value (the view holds no `sale_price`), so including a count of cancelled orders in a revenue-based percentage would mix units |
| RFM Total Customers / segment counts | Used `DISTINCTCOUNT`, not `COUNT`, even though `RFM Segments` has one row per customer | `COUNT` happens to give the same answer here only because there's no duplication yet; `DISTINCTCOUNT` is correct regardless of future changes to the table |
| `Cohort Size` / `Retention %` | `CALCULATE(SUM(num_customers), REMOVEFILTERS(Cohort_Index), Cohort_Index = 0)` then `DIVIDE(current, Cohort Size)` | Needed to compare each cohort against its own size at Cohort_Index = 0, not the sum across all cohorts; tested inside a Matrix (with Cohort_Month on rows), since testing in a standalone Card has no row/column context and gives a meaningless result |
| Cohort retention heatmap | Conditional formatting (background color) with a custom Minimum/Maximum (0 to 0.1) instead of Lowest/Highest value | Index 0 is always 100%, so an auto-scaled gradient made every other cell look blank by comparison |
| Top Category By Month chart | Table/clustered bar needs `category` in the Legend, not just Month_Start on the axis | The view holds one winning category per month, which changes over time; without a Legend, months can't be told apart by category |
| Scatter chart (Recency vs Monetary) | Chart type must be an actual Scatter chart, not a chart that aggregates ("Sum of ..." in the title is the tell) | Scatter charts plot one point per row without needing a Details field, as long as the visual type is correct; a clustered/line chart type collapses all rows into one aggregated point per category |
| Country/Category slicers vs. Monthly Revenue Growth and Top Category charts | These two charts don't respond to `users`/`products` slicers, because the underlying SQL views are pre-aggregated by month (and have no `user_id`/`product_id` to join on) | Accepted as a model limitation for now; `Edit interactions` used to scope slicers to only the visuals they can actually filter, so the user isn't misled into thinking a slicer that has no effect is working |
