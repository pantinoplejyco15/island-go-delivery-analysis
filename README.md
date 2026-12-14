# Island Go Logistics: Delivery Performance Analysis (MySQL)

## 1. Project title

Island Go Logistics: Late Deliveries, Damaged Packages and Carrier Performance Analysis

## 2. Business background

Island Go Logistics ships customer orders across Luzon, Visayas and Mindanao through four third-party carriers: Swift Route Express, Island Link Couriers, Quick Parcel PH and Metro Dash. Each carrier has its own service level and base fee. Operations management receives complaints about late and damaged deliveries but has no single, trusted view of which carriers and which causes are responsible.

**Data source:** the dataset is synthetic and was created for this portfolio project. Island Go Logistics is a fictional company, and no result describes a real business.

## 3. Problem statement

Late deliveries and damaged packages raise customer complaints and claim costs, but the delivery records are inconsistent (mixed date formats, 19 spellings of carrier names, duplicate records, negative costs, incomplete damage fields). Management cannot tell which carriers and which causes drive the problem.

## 4. Objectives

1. Clean and standardize the delivery records so every measure can be trusted and reproduced.
2. Measure on-time delivery rate, lateness severity, failed and returned deliveries, and damage rate by carrier.
3. Identify the main recorded causes of late deliveries, overall and per carrier.
4. Quantify damage claim costs by carrier and damage type.
5. Recommend actions that reduce late deliveries, damage and claim costs.

## 5. Tools and technologies

| Tool | Used for |
| --- | --- |
| MySQL 8.0 | Data storage, cleaning and analysis |
| MySQL Workbench | Running scripts, data import |
| SQL features | CTEs, window functions (`ROW_NUMBER`, `SUM() OVER`), `REGEXP`, `STR_TO_DATE`, `CASE` |

## 6. Dataset overview

| Table | Grain | Raw rows | Clean rows | Used in |
| --- | --- | --- | --- | --- |
| `deliveries` | one row per delivery | 10,615 in the CSV, 10,465 imported | 10,356 | All analysis |
| `carriers` | one row per carrier | 4 | 4 | Cost and service level (Q12) |
| `orders` | one row per order | 10,560 | 10,500 | Destination city (optional script 05) |
| `regions` | one row per city | 12 | 12 | Island group (optional script 05) |

Deliveries cover ship dates from 1 January 2024 to 2 January 2026. Currency: Philippine peso (PHP).

## 7. Data preparation

Raw tables are loaded as text and never changed. Cleaning builds `carriers_clean` and `deliveries_clean`, so the full project can be rebuilt by running the scripts in order.

**Rows in scope.** `deliveries.csv` has 10,615 rows. The MySQL Workbench import wizard skips the 150 rows with a blank `delivery_cost_php`, and this project keeps the 10,465 rows that import. `03_clean_deliveries.sql` (step 2b) removes the same 150 rows if the file is loaded another way, so every route gives the same result.

| # | Issue found | Rows affected (raw) | Action |
| --- | --- | --- | --- |
| 1 | Leading/trailing spaces, empty strings instead of NULL | all text columns | `TRIM`, empty string to `NULL` |
| 2 | Carrier name spelled 19 ways | 2,475 misspelled, 96 blank | Mapped to 4 names; blank labelled `Unknown` |
| 3 | Delivery status spelled 12 ways (e.g. "Failed Delivery", "DELIVERED") | 757 | Standardized to Delivered / Failed / Returned / In Transit |
| 4 | "Wrong address" and "Address issue" mean the same | 106 | Merged into "Address issue" |
| 5 | Damage flag stored 10 ways (Yes, no, N, FALSE, TRUE, ...) plus blanks | 452 blank | Standardized to Yes / No |
| 6 | Damage type in mixed case ("crushed box") | 7 | Sentence case |
| 7 | Dates stored as text in two formats (M/D/YYYY and D-Mon-YY) | 965 rows with D-Mon-YY | Converted to `DATE`; 0 values left unconverted |
| 8 | Claim amounts with "₱" and thousands commas | 35 | Converted to `DECIMAL(10,2)` |
| 9 | Duplicate delivery records (identical copies) | 109 IDs, 109 extra rows | First copy kept, before any other count. 10,356 rows remain |
| 10 | Delivered before shipped | 42 | Flagged, kept, excluded from on-time measures |
| 11 | Status Delivered but no delivery date | 52 | Flagged, excluded from on-time measures |
| 12 | Negative delivery costs | 48 | Sign corrected and flagged (`cost_sign_flag`) |
| 13 | Damage flag, damage type and claim disagree | 495 | Rules A to C below, every changed row flagged |

Rows 1 to 8 count the 10,465 imported rows; rows 9 to 13 count after duplicate removal.

![Final validation of deliveries_clean: 10,356 unique rows, 0 invalid statuses, 0 negative costs](images/01_data_quality_summary.png)

*Final validation query, `03_clean_deliveries.sql` step 14.*

**Damage rules:** A) a damage type or a claim exists, so damage = Yes (47 rows); B) damage = Yes with no type gets "Unspecified" (48 rows); C) no flag, no type and no claim means no damage (438 rows).

**Assumptions** (each one is flagged in the data so it can be tested):
- A negative cost is a sign-entry error: the absolute values sit inside each carrier's normal cost range.
- A delivery with a damage type or a claim was damaged, even if the flag says No or is blank.
- Removing the 495 imputed damage rows does not change the carrier ranking (Q13).

## 8. Analytical methodology

**Definitions**
- **Late:** delivered after the promised date.
- **On-time rate:** on-time deliveries ÷ deliveries that can be evaluated (status Delivered, both dates present, no date conflict). 9,828 of 10,356 deliveries can be evaluated.
- **Damage rate:** damaged deliveries ÷ all deliveries.
- **Cost per successful delivery:** total delivery cost ÷ deliveries with status Delivered.

**Analysis steps (04_analysis.sql)**
1. Headline KPIs (Q1).
2. On-time rate and lateness severity by carrier (Q2, Q3).
3. Causes of late deliveries, overall and by carrier (Q4, Q5).
4. Failed / returned deliveries and repeat attempts by carrier (Q7).
5. Damage rate, claims and claim cost by carrier and damage type (Q8 to Q10).
6. Monthly trend (Q11) and cost by carrier and service level (Q12).
7. Sensitivity check without the imputed damage rows (Q13).
8. Like-for-like carrier comparison by destination island group (`05_optional_region_check.sql`).

## 9. Key findings

| KPI | Value |
| --- | --- |
| Deliveries | 10,356 |
| On-time rate | 80.5% |
| Average delay when late | 2.4 days |
| Failed / returned | 2.6% / 1.5% |
| Damage rate | 4.4% (454 deliveries) |
| Total claims | PHP 530,770.28 |

1. **Quick Parcel PH is the weakest carrier on every measure that matters.** On-time 68.8% against 92.3% for Metro Dash and 86.3% for Swift Route Express (Q2). It also has the highest damage rate, 6.3%, and a third of all claim cost, PHP 177,403.23 (Q8). It stays last in every island group: 71.8% on time in Luzon, 68.9% in Visayas and 61.9% in Mindanao (script 05).

   ![On-time rate by carrier](images/02_on_time_by_carrier.png)

   ![Damage and claims by carrier](images/04_damage_claims_by_carrier.png)
2. **Peak season is the biggest single driver of lateness.** In November and December, on-time falls to 72.4% from 82.9% in January to October, while volume rises from about 390 to about 613 deliveries a month (Q11). The same dip appears in both 2024 and 2025.

   ![Monthly on-time, damage and failed/returned rates](images/03_monthly_trend.png)
3. **External causes lead, but a quarter of delays is operational.** Of 1,920 late deliveries, traffic congestion accounts for 20.4% and weather 19.1%. Hub congestion (14.1%) and carrier capacity (11.1%) together account for 25.2%, and those are causes the company can act on (Q4).
4. **One late delivery in six has no recorded reason.** 304 of 1,920 (15.8%) are "Not recorded", which limits root-cause analysis (Q4).
5. **Two damage types drive most claim cost.** Crushed box and broken item are 38.5% of damaged deliveries and PHP 211,490.22 in claims (Q9).
6. **The cheapest carrier is not the cheapest after claims.** Quick Parcel costs PHP 129.18 per successful delivery, against about PHP 183 for Swift Route and Island Link, but its claims equal 55.5% of its delivery cost, against 23.2% for Swift Route (Q8, Q12).

Metro Dash's lead is partly route mix: it only delivers in Luzon, where every carrier performs better. Within Luzon it still leads, at 92.3% against 88.9% for Swift Route Express (script 05).

## 10. Business recommendations

| Finding | Recommendation | Owner | KPI to track |
| --- | --- | --- | --- |
| 1, 6 | Put Quick Parcel PH on a performance plan with an on-time target and claim chargebacks. Move Visayas and Mindanao volume to Swift Route Express, which is 16 to 21 points more on time there, if Quick Parcel does not improve within a quarter. | Vendor management | On-time % and claims % of cost, by carrier |
| 2, 3 | Plan peak-season capacity by October: pre-book carrier capacity, add hub staff, and extend promised dates for November and December orders. | Operations | Nov–Dec on-time %, hub congestion delays |
| 5 | Set a packaging standard for fragile items (double boxing, corner protection) and test it with Quick Parcel first. | Warehouse | Crushed and broken claims (PHP) |
| 4 | Make delay reason a required field when a delivery is late, and record the carrier by ID, not by name. | Operations / IT | % of late deliveries with no reason |

## 11. Limitations

- The data is synthetic. Patterns in it show the analysis method, not real Philippine logistics performance.
- 150 of the 10,615 deliveries in the source file (1.4%) are not analysed: they have a blank delivery cost and are skipped at import. A check run with them included moved no headline figure by more than 0.5 percentage points.
- Delay reasons describe what was recorded, not confirmed root causes; 15.8% of late deliveries have none.
- 25 deliveries have an order ID that is not in the orders table, so they have no destination in script 05.
- Damage and cost fixes rely on the assumptions in section 7; Q13 shows the carrier ranking does not change without them.
- Carriers serve different areas, so overall carrier rates mix carrier performance with route difficulty. Script 05 compares carriers within each island group.

## 12. Project deliverables

```
island-go-logistics-sql/
├── README.md
├── data/
│   ├── carriers.csv
│   ├── deliveries.csv
│   ├── orders.csv
│   └── regions.csv
├── sql/
│   ├── 00_setup_raw_tables.sql        create raw tables, load CSVs
│   ├── 01_profile_raw.sql             read-only data quality profiling
│   ├── 02_clean_carriers.sql          build carriers_clean
│   ├── 03_clean_deliveries.sql        build deliveries_clean (check, fix, check)
│   ├── 04_analysis.sql                read-only business analysis
│   └── 05_optional_region_check.sql   carrier comparison by island group
└── images/
    ├── 01_data_quality_summary.png      final cleaning validation (03, step 14)
    ├── 02_on_time_by_carrier.png        Q2
    ├── 03_monthly_trend.png             Q11
    └── 04_damage_claims_by_carrier.png  Q8
```

**How to reproduce:** run the scripts in `sql/` in number order in MySQL 8.0. Script `00` explains the two ways to load the CSV files. Either way the analysis uses the same 10,465 imported rows (10,356 after duplicates).

---

*Author: Jyco Pantinople*
