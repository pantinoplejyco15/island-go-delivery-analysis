/* =====================================================================
   Island Go Logistics | 01_profile_raw.sql
   Purpose : READ-ONLY data profiling of the raw tables. Nothing here
             changes data. Record each result in the README
             "Data preparation" table so the cleaning is traceable.
   ===================================================================== */
USE island_go;

-- P1. Size and duplicates ------------------------------------------------
SELECT COUNT(*)                                   AS total_rows,
       COUNT(DISTINCT TRIM(delivery_id))          AS unique_delivery_ids,
       COUNT(*) - COUNT(DISTINCT TRIM(delivery_id)) AS extra_duplicate_rows
FROM deliveries_raw;

-- P2. Missing / blank values per column ---------------------------------
SELECT
    SUM(NULLIF(TRIM(delivery_id),'')       IS NULL) AS blank_delivery_id,
    SUM(NULLIF(TRIM(order_id),'')          IS NULL) AS blank_order_id,
    SUM(NULLIF(TRIM(carrier_name),'')      IS NULL) AS blank_carrier,
    SUM(NULLIF(TRIM(ship_date),'')         IS NULL) AS blank_ship_date,
    SUM(NULLIF(TRIM(promised_date),'')     IS NULL) AS blank_promised_date,
    SUM(NULLIF(TRIM(delivered_date),'')    IS NULL) AS blank_delivered_date,
    SUM(NULLIF(TRIM(delivery_status),'')   IS NULL) AS blank_status,
    SUM(NULLIF(TRIM(delivery_attempts),'') IS NULL) AS blank_attempts,
    SUM(NULLIF(TRIM(delivery_cost_php),'') IS NULL) AS blank_cost,
    SUM(NULLIF(TRIM(delay_reason),'')      IS NULL) AS blank_delay_reason,
    SUM(NULLIF(TRIM(damage_reported),'')   IS NULL) AS blank_damage_reported,
    SUM(NULLIF(TRIM(damage_type),'')       IS NULL) AS blank_damage_type,
    SUM(NULLIF(TRIM(claim_amount_php),'')  IS NULL) AS blank_claim
FROM deliveries_raw;

-- P3. Spelling variants in category columns -----------------------------
-- COLLATE utf8mb4_bin makes the grouping case-sensitive. Without it MySQL's
-- default collation merges 'Delivered' and 'DELIVERED' into one row and
-- hides the variant you need to clean.
SELECT 'carrier_name' AS column_name, TRIM(carrier_name) COLLATE utf8mb4_bin AS raw_value, COUNT(*) AS n_rows
FROM deliveries_raw GROUP BY raw_value
UNION ALL
SELECT 'delivery_status', TRIM(delivery_status) COLLATE utf8mb4_bin AS raw_value, COUNT(*) FROM deliveries_raw GROUP BY raw_value
UNION ALL
SELECT 'damage_reported', TRIM(damage_reported) COLLATE utf8mb4_bin AS raw_value, COUNT(*) FROM deliveries_raw GROUP BY raw_value
UNION ALL
SELECT 'delay_reason',    TRIM(delay_reason) COLLATE utf8mb4_bin AS raw_value,    COUNT(*) FROM deliveries_raw GROUP BY raw_value
UNION ALL
SELECT 'damage_type',     TRIM(damage_type) COLLATE utf8mb4_bin AS raw_value,     COUNT(*) FROM deliveries_raw GROUP BY raw_value
ORDER BY column_name, n_rows DESC;

-- P4. Date formats present in each date column ---------------------------
-- Any row in the 'OTHER' bucket needs a new rule in 03 before cleaning.
WITH d AS (
    SELECT 'ship_date' AS column_name, TRIM(ship_date) AS v FROM deliveries_raw
    UNION ALL SELECT 'promised_date',  TRIM(promised_date)  FROM deliveries_raw
    UNION ALL SELECT 'delivered_date', TRIM(delivered_date) FROM deliveries_raw
)
SELECT column_name,
       CASE
           WHEN v IS NULL OR v = ''                                THEN 'BLANK'
           WHEN v REGEXP '^[0-9]{1,2}/[0-9]{1,2}/[0-9]{4}$'        THEN 'M/D/YYYY'
           WHEN v REGEXP '^[0-9]{1,2}-[A-Za-z]{3}-[0-9]{2}$'       THEN 'D-Mon-YY'
           WHEN v REGEXP '^[0-9]{4}-[0-9]{2}-[0-9]{2}$'            THEN 'YYYY-MM-DD'
           ELSE 'OTHER'
       END AS detected_format,
       COUNT(*) AS n_rows,
       MIN(v)   AS example_value
FROM d
GROUP BY column_name, detected_format
ORDER BY column_name, n_rows DESC;

-- P5. Is any slash date day-first (e.g. 25/03/2024)? ----------------------
-- If this returns rows, '%m/%d/%Y' is wrong for at least part of the data.
SELECT 'ship_date' AS column_name, COUNT(*) AS first_part_over_12
FROM deliveries_raw
WHERE TRIM(ship_date) REGEXP '^[0-9]{1,2}/' AND CAST(SUBSTRING_INDEX(TRIM(ship_date), '/', 1) AS UNSIGNED) > 12
UNION ALL
SELECT 'promised_date', COUNT(*) FROM deliveries_raw
WHERE TRIM(promised_date) REGEXP '^[0-9]{1,2}/' AND CAST(SUBSTRING_INDEX(TRIM(promised_date), '/', 1) AS UNSIGNED) > 12
UNION ALL
SELECT 'delivered_date', COUNT(*) FROM deliveries_raw
WHERE TRIM(delivered_date) REGEXP '^[0-9]{1,2}/' AND CAST(SUBSTRING_INDEX(TRIM(delivered_date), '/', 1) AS UNSIGNED) > 12;

-- P6. Numeric columns stored as text: values that are not plain numbers ----
SELECT 'delivery_cost_php' AS column_name, TRIM(delivery_cost_php) AS raw_value, COUNT(*) AS n_rows
FROM deliveries_raw
WHERE NULLIF(TRIM(delivery_cost_php),'') IS NOT NULL
  AND TRIM(delivery_cost_php) NOT REGEXP '^-?[0-9]+(\\.[0-9]+)?$'
GROUP BY TRIM(delivery_cost_php)
UNION ALL
SELECT 'delivery_attempts', TRIM(delivery_attempts), COUNT(*)
FROM deliveries_raw
WHERE NULLIF(TRIM(delivery_attempts),'') IS NOT NULL
  AND TRIM(delivery_attempts) NOT REGEXP '^[0-9]+$'
GROUP BY TRIM(delivery_attempts)
UNION ALL
SELECT 'claim_amount_php', TRIM(claim_amount_php), COUNT(*)
FROM deliveries_raw
WHERE NULLIF(TRIM(claim_amount_php),'') IS NOT NULL
  AND TRIM(claim_amount_php) NOT REGEXP '^[0-9]+(\\.[0-9]+)?$'
GROUP BY TRIM(claim_amount_php)
ORDER BY column_name, n_rows DESC;

-- P7. Numeric ranges (cast first, so MIN/MAX compare numbers, not text) ---
SELECT MIN(CAST(NULLIF(TRIM(delivery_cost_php),'') AS DECIMAL(10,2))) AS min_cost,
       MAX(CAST(NULLIF(TRIM(delivery_cost_php),'') AS DECIMAL(10,2))) AS max_cost,
       SUM(CAST(NULLIF(TRIM(delivery_cost_php),'') AS DECIMAL(10,2)) < 0)  AS negative_cost_rows,
       SUM(CAST(NULLIF(TRIM(delivery_cost_php),'') AS DECIMAL(10,2)) = 0)  AS zero_cost_rows,
       MIN(CAST(NULLIF(TRIM(delivery_attempts),'') AS UNSIGNED))        AS min_attempts,
       MAX(CAST(NULLIF(TRIM(delivery_attempts),'') AS UNSIGNED))        AS max_attempts
FROM deliveries_raw
WHERE TRIM(delivery_cost_php) REGEXP '^-?[0-9]+(\\.[0-9]+)?$' OR NULLIF(TRIM(delivery_cost_php),'') IS NULL;

-- P8. Carriers reference table ---------------------------------------------
SELECT * FROM carriers_raw;
