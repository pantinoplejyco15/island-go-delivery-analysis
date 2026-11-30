# island-go-delivery-analysis

# Island Go: Delivery Performance Analysis (SQL)

An end-to-end SQL project that cleans and analyzes delivery data for **Island Go**, a delivery and logistics business. The goal is to find out which carriers deliver on time, why deliveries get delayed, and where damage and claim costs come from.

## Business Questions

1. Which carrier has the best on-time delivery rate?
2. What are the most common reasons for delivery delays?
3. Which carriers have the highest damage rates and claim costs?
4. Which damage types cost the most?
5. How large are claims overall (smallest, largest, top 10)?

## Dataset

Source data was imported from Excel into MySQL.

| Table | Rows (raw) | Description |
|---|---|---|
| `deliveries` | 10,465 | One row per delivery: carrier, ship/promised/delivered dates, status, cost, delay reason, damage, claim |
| `orders` | 9,813 | Order details: date, customer, destination city, product category, payment method, order value |
| `carriers` | 4 | Carrier name, service level, base fee |
| `regions` | 12 | Region reference table |

## Tools

- **MySQL** and **MySQL Workbench** (cleaning and analysis)

## Data Cleaning Summary

All raw columns arrived as text, so most of the work was standardizing and converting them. Original columns were kept and cleaned values were written to new columns wherever possible.

| Problem found | What I did | Result |
|---|---|---|
| Extra whitespace in text columns | `TRIM()` on every column | Clean text values |
| Two date formats (`m/d/Y` and `d-Mon-yy`) | `STR_TO_DATE()` with `CASE` into new `DATE` columns: `shipout_date`, `estdelivery_date`, `actualdelivery_date` | 10,374 ship dates converted (91 blank in source) |
| 45 deliveries dated *before* their ship date | Added `date_conflict_flag` and kept the dates unchanged | Flagged rows excluded from the on-time calculation |
| Inconsistent `delivery_status` spellings | Standardized to Delivered / Failed / Returned | 13 "In Transit" rows left as is |
| Misspelled or blank `carrier_name` | Standardized to 4 carriers; blanks tagged `Others` | Consistent carrier names |
| 8,391 empty-string `delay_reason` values | Converted to real `NULL`; merged "Wrong address" into "Address issue" | Reliable counts by reason |
| `damage_reported` written as Yes/No/TRUE/FALSE | Standardized to Yes / No | Consistent flag |
| `damage_type` blanks and mismatches with `damage_reported` | Blanks to `NULL`; 462 inconsistent rows resolved (10 tagged `Others`, 9 set to Yes, 443 set to No) | Consistent damage fields |
| 38 rows with a claim but `damage_reported = 'No'` | Set to Yes with type `Others` | Claims and damage flag agree |
| 49 negative `delivery_cost_php` values | Treated as sign typos, fixed with `ABS()` and added `cost_sign_flag` | No negative costs |
| `claim_amount_php` stored as text with garbled peso signs and commas (35 rows) | Stripped symbols with `REGEXP_REPLACE()` and cast to `DECIMAL(10,2)` as `claim_amount` | 449 numeric claims |
| Duplicate `delivery_id` rows | Confirmed all were exact copies, backed up the table, deleted extras by keeping the lowest `row_id` | 10,465 to 10,356 rows |
| Duplicate `order_id` rows | Same approach as above | 9,813 to 9,758 rows |
| Need numeric flags for Excel | Added `damage_flag` and `claim_flag` (0/1) | Easy to count and filter in Excel |

## Analysis Queries

`sql/03_analysis.sql` answers the business questions with:

- On-time delivery rate by carrier (`AVG()` of a boolean comparison)
- Share of delays by reason (window function: `SUM(COUNT(*)) OVER ()`)
- Damage rate, claim count, and total claims by carrier
- Claim count, total, and average by damage type
- Minimum and maximum claim, plus the top 10 claims
- Overall damage rate

## Key Findings

<!-- Fill these in from your query results. Example format below. -->

- **On-time performance:** [Carrier X] has the best on-time rate at [__]%, while [Carrier Y] is lowest at [__]%.
- **Delay causes:** [Reason] is the leading cause of delays at [__]% of cases.
- **Damage:** Overall damage rate is [__]%; [Carrier] has the highest at [__]%.
- **Claims:** Total claims are PHP [__]; [damage type] is the costliest category.

## Repository Structure

```
island-go-delivery-analysis/
├── README.md
├── sql/
│   ├── 01_carriers_cleaning.sql
│   ├── 02_deliveries_cleaning.sql
│   └── 03_analysis.sql
├── data/
│   └── (raw Excel/CSV files)
└── images/
    └── (screenshots of query results and the dashboard)
```

## How to Run

1. Create a MySQL database and import the raw Excel sheets as tables (`regions`, `carriers`, `deliveries`, `orders`), with all columns as text.
2. Run the scripts in order: `01_carriers_cleaning.sql`, `02_deliveries_cleaning.sql`, then `03_analysis.sql`.
3. The cleaning scripts use `SET SQL_SAFE_UPDATES = 0`, so run them in a test database, not on production data.

Tested on MySQL 8.0 (uses `REGEXP_REPLACE()` and window functions).

## Assumptions

- The imported data is treated as complete.
- The 45 date conflicts and 49 negative costs are assumed to be data-entry typos, so they were flagged and corrected rather than dropped.
- 11 deliveries marked as damaged have no claim; these were left as is.
- "In Transit" deliveries were kept in the data but have no delivery date.

## Author

**Jyco B. Pantinople**
Business Analyst and Data Management freelancer
[LinkedIn](https://www.linkedin.com/in/your-profile) | [Portfolio](https://your-portfolio-link)
