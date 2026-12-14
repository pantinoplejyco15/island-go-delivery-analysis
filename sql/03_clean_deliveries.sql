/* =====================================================================
   Island Go Logistics | 03_clean_deliveries.sql
   Purpose : Build deliveries_clean from deliveries_raw.
   Design  : 1) copy raw -> 2) make text consistent -> 3) convert types
             -> 4) remove duplicates -> 5) fix / flag business-rule
             problems -> 6) add analysis helper columns -> 7) validate.
             Duplicates are removed BEFORE any rule that changes or
             counts records, so every count in the README describes
             unique deliveries.
   Each step: CHECK (before) -> FIX -> CHECK (after).
   ===================================================================== */
USE island_go;
SET SQL_SAFE_UPDATES = 0;   -- turns safe-update mode OFF so UPDATEs without a key in WHERE are allowed

/* ---------------------------------------------------------------------
   STEP 1. Start from a fresh copy of raw (raw is never edited)
   --------------------------------------------------------------------- */
DROP TABLE IF EXISTS deliveries_clean;
CREATE TABLE deliveries_clean AS SELECT * FROM deliveries_raw;
ALTER TABLE deliveries_clean ADD PRIMARY KEY (raw_row_id);

/* ---------------------------------------------------------------------
   STEP 2. Trim spaces, remove stray carriage returns (\r from Windows
   CSVs), and turn empty strings into real NULLs.
   Why: '' and NULL behave differently (COUNT, IS NULL, GROUP BY). One
   representation of "missing" avoids the separate blank-checks that
   the original script needed for delay_reason and damage_type.
   --------------------------------------------------------------------- */
UPDATE deliveries_clean
SET delivery_id       = NULLIF(TRIM(REPLACE(delivery_id,       '\r', '')), ''),
    order_id          = NULLIF(TRIM(REPLACE(order_id,          '\r', '')), ''),
    carrier_name      = NULLIF(TRIM(REPLACE(carrier_name,      '\r', '')), ''),
    ship_date         = NULLIF(TRIM(REPLACE(ship_date,         '\r', '')), ''),
    promised_date     = NULLIF(TRIM(REPLACE(promised_date,     '\r', '')), ''),
    delivered_date    = NULLIF(TRIM(REPLACE(delivered_date,    '\r', '')), ''),
    delivery_status   = NULLIF(TRIM(REPLACE(delivery_status,   '\r', '')), ''),
    delivery_attempts = NULLIF(TRIM(REPLACE(delivery_attempts, '\r', '')), ''),
    delivery_cost_php = NULLIF(TRIM(REPLACE(delivery_cost_php, '\r', '')), ''),
    delay_reason      = NULLIF(TRIM(REPLACE(delay_reason,      '\r', '')), ''),
    damage_reported   = NULLIF(TRIM(REPLACE(damage_reported,   '\r', '')), ''),
    damage_type       = NULLIF(TRIM(REPLACE(damage_type,       '\r', '')), ''),
    claim_amount_php  = NULLIF(TRIM(REPLACE(claim_amount_php,  '\r', '')), '');

/* ---------------------------------------------------------------------
   STEP 2b. Exclude deliveries with no delivery cost (project decision)
   deliveries.csv has 10,615 rows; 150 have a blank delivery_cost_php.
   The MySQL Workbench import wizard skips these rows, and this project
   keeps the 10,465 rows that import. Removing them here gives the same
   result whichever way the CSV was loaded (0 rows deleted if the wizard
   already skipped them). Listed as a limitation in the README.
   --------------------------------------------------------------------- */
SELECT COUNT(*) AS blank_cost_rows FROM deliveries_clean WHERE delivery_cost_php IS NULL;   -- 150 if loaded as text, 0 via the wizard

DELETE FROM deliveries_clean WHERE delivery_cost_php IS NULL;

SELECT COUNT(*) AS rows_kept FROM deliveries_clean;   -- expect 10,465

/* ---------------------------------------------------------------------
   STEP 3. Standardize carrier names
   ELSE keeps the original value so an unexpected spelling is NOT hidden.
   The CHECK after the fix lists anything left unmapped; add a rule for
   it instead of letting it fall into a catch-all bucket.
   --------------------------------------------------------------------- */
UPDATE deliveries_clean
SET carrier_name = CASE
        WHEN LOWER(REPLACE(carrier_name, ' ', '')) LIKE 'swiftroute%'  THEN 'Swift Route Express'
        WHEN LOWER(REPLACE(carrier_name, ' ', '')) LIKE 'islandlink%'  THEN 'Island Link Couriers'
        WHEN LOWER(REPLACE(carrier_name, ' ', '')) LIKE 'quickparcel%' THEN 'Quick Parcel PH'
        WHEN LOWER(REPLACE(carrier_name, ' ', '')) LIKE 'metrodash%'   THEN 'Metro Dash'
        ELSE carrier_name
    END;

-- CHECK: values not in the carriers list (expect only NULL)
SELECT carrier_name, COUNT(*) AS n_rows
FROM deliveries_clean
WHERE carrier_name IS NULL
   OR carrier_name NOT IN ('Swift Route Express','Island Link Couriers','Quick Parcel PH','Metro Dash')
GROUP BY carrier_name;

-- FIX: missing carrier is labelled 'Unknown' (not 'Others'): the carrier
-- was not recorded; it is not a fifth carrier.
UPDATE deliveries_clean SET carrier_name = 'Unknown' WHERE carrier_name IS NULL;

/* ---------------------------------------------------------------------
   STEP 4. Standardize delivery_status
   --------------------------------------------------------------------- */
UPDATE deliveries_clean
SET delivery_status = CASE
        WHEN LOWER(REPLACE(delivery_status, ' ', '')) LIKE 'delivered%' THEN 'Delivered'
        WHEN LOWER(REPLACE(delivery_status, ' ', '')) LIKE 'failed%'    THEN 'Failed'
        WHEN LOWER(REPLACE(delivery_status, ' ', '')) LIKE 'returned%'  THEN 'Returned'
        WHEN LOWER(REPLACE(delivery_status, ' ', '')) LIKE 'intransit%' THEN 'In Transit'
        ELSE delivery_status
    END;

-- CHECK: expect only Delivered / Failed / Returned / In Transit
SELECT delivery_status, COUNT(*) AS n_rows FROM deliveries_clean GROUP BY delivery_status;

/* ---------------------------------------------------------------------
   STEP 5. Standardize delay_reason
   --------------------------------------------------------------------- */
UPDATE deliveries_clean SET delay_reason = 'Address issue' WHERE delay_reason = 'Wrong address';

-- damage_type: same words in different case ('crushed box' vs 'Crushed box') -> sentence case
UPDATE deliveries_clean
SET damage_type = CONCAT(UPPER(LEFT(damage_type, 1)), LOWER(SUBSTRING(damage_type, 2)))
WHERE damage_type IS NOT NULL;

SELECT delay_reason, COUNT(*) AS n_rows FROM deliveries_clean GROUP BY delay_reason ORDER BY n_rows DESC;

/* ---------------------------------------------------------------------
   STEP 6. Standardize damage_reported to Yes / No
   Exact value lists instead of LIKE 'n%': LIKE 'n%' would also turn
   'N/A' or 'Not checked' into 'No'. Anything not listed stays NULL and
   is handled by the business rules in STEP 11.
   --------------------------------------------------------------------- */
-- CHECK: what values exist?
SELECT damage_reported, COUNT(*) AS n_rows FROM deliveries_clean GROUP BY damage_reported;

UPDATE deliveries_clean
SET damage_reported = CASE
        WHEN LOWER(damage_reported) IN ('y','yes','true','1')  THEN 'Yes'
        WHEN LOWER(damage_reported) IN ('n','no','false','0')  THEN 'No'
        ELSE NULL
    END;

SELECT damage_reported, COUNT(*) AS n_rows FROM deliveries_clean GROUP BY damage_reported;

/* ---------------------------------------------------------------------
   STEP 7. Convert text dates to real DATE columns
   Each format is matched with a strict pattern before STR_TO_DATE, so
   an unexpected format becomes NULL and is caught by the CHECK below
   (instead of an error or a silent wrong date).
   Formats come from 01_profile_raw.sql, query P4.
   --------------------------------------------------------------------- */
ALTER TABLE deliveries_clean
    ADD COLUMN shipout_date        DATE,
    ADD COLUMN estdelivery_date    DATE,
    ADD COLUMN actualdelivery_date DATE;

UPDATE deliveries_clean
SET shipout_date = CASE
        WHEN ship_date REGEXP '^[0-9]{1,2}/[0-9]{1,2}/[0-9]{4}$'  THEN STR_TO_DATE(ship_date, '%m/%d/%Y')
        WHEN ship_date REGEXP '^[0-9]{1,2}-[A-Za-z]{3}-[0-9]{2}$' THEN STR_TO_DATE(ship_date, '%d-%b-%y')
        WHEN ship_date REGEXP '^[0-9]{4}-[0-9]{2}-[0-9]{2}$'      THEN STR_TO_DATE(ship_date, '%Y-%m-%d')
    END,
    estdelivery_date = CASE
        WHEN promised_date REGEXP '^[0-9]{1,2}/[0-9]{1,2}/[0-9]{4}$'  THEN STR_TO_DATE(promised_date, '%m/%d/%Y')
        WHEN promised_date REGEXP '^[0-9]{1,2}-[A-Za-z]{3}-[0-9]{2}$' THEN STR_TO_DATE(promised_date, '%d-%b-%y')
        WHEN promised_date REGEXP '^[0-9]{4}-[0-9]{2}-[0-9]{2}$'      THEN STR_TO_DATE(promised_date, '%Y-%m-%d')
    END,
    actualdelivery_date = CASE
        WHEN delivered_date REGEXP '^[0-9]{1,2}/[0-9]{1,2}/[0-9]{4}$'  THEN STR_TO_DATE(delivered_date, '%m/%d/%Y')
        WHEN delivered_date REGEXP '^[0-9]{1,2}-[A-Za-z]{3}-[0-9]{2}$' THEN STR_TO_DATE(delivered_date, '%d-%b-%y')
        WHEN delivered_date REGEXP '^[0-9]{4}-[0-9]{2}-[0-9]{2}$'      THEN STR_TO_DATE(delivered_date, '%Y-%m-%d')
    END;

-- CHECK: text was present but no date came out (expect 0 in every column)
SELECT SUM(ship_date      IS NOT NULL AND shipout_date        IS NULL) AS ship_not_converted,
       SUM(promised_date  IS NOT NULL AND estdelivery_date    IS NULL) AS promised_not_converted,
       SUM(delivered_date IS NOT NULL AND actualdelivery_date IS NULL) AS delivered_not_converted,
       MIN(shipout_date) AS first_ship, MAX(shipout_date) AS last_ship
FROM deliveries_clean;

/* ---------------------------------------------------------------------
   STEP 8. Convert numeric text to real numbers
   claim: strip currency text and thousands separators ('PHP 1,250.00').
   --------------------------------------------------------------------- */
ALTER TABLE deliveries_clean
    ADD COLUMN attempts      INT,
    ADD COLUMN delivery_cost DECIMAL(10,2),
    ADD COLUMN claim_amount  DECIMAL(10,2);

UPDATE deliveries_clean
SET attempts      = CASE WHEN delivery_attempts REGEXP '^[0-9]+$'             THEN CAST(delivery_attempts AS UNSIGNED) END,
    delivery_cost = CASE WHEN delivery_cost_php REGEXP '^-?[0-9]+(\\.[0-9]+)?$' THEN CAST(delivery_cost_php AS DECIMAL(10,2)) END,
    -- CONVERT(... USING utf8mb4) is required: on MySQL 8.0, CAST(REGEXP_REPLACE(...) AS DECIMAL)
    -- silently drops the decimals (tested on 8.0.46: 'PHP 1,234.75' -> 1234.00, and even '2500.50' -> 2500.00).
    claim_amount  = CAST(NULLIF(CONVERT(REGEXP_REPLACE(claim_amount_php, '[^0-9.]', '') USING utf8mb4), '') AS DECIMAL(10,2));

-- CHECK: text present but no number came out (expect 0), and a spot-check of the cleaned claims
SELECT SUM(delivery_attempts IS NOT NULL AND attempts      IS NULL) AS attempts_not_converted,
       SUM(delivery_cost_php IS NOT NULL AND delivery_cost IS NULL) AS cost_not_converted,
       SUM(claim_amount_php  IS NOT NULL AND claim_amount  IS NULL) AS claim_not_converted,
       SUM(claim_amount_php  LIKE '-%')                              AS negative_claim_text  -- the regex drops a minus sign, so look
FROM deliveries_clean;

SELECT claim_amount_php, claim_amount
FROM deliveries_clean
WHERE claim_amount_php NOT REGEXP '^[0-9]+(\\.[0-9]+)?$'
LIMIT 20;

-- CHECK: plain numeric claims must convert to exactly the same value (expect 0 mismatches)
SELECT COUNT(*) AS plain_claims,
       SUM(claim_amount <> CAST(claim_amount_php AS DECIMAL(10,2))) AS mismatches
FROM deliveries_clean
WHERE claim_amount_php REGEXP '^[0-9]+(\\.[0-9]+)?$';

/* ---------------------------------------------------------------------
   STEP 9. Remove duplicate deliveries
   Done after the text/type standardization (so "Delivered" and
   "delivered " compare as equal) but BEFORE any rule that counts or
   changes records.
   --------------------------------------------------------------------- */
-- CHECK 9a: how many duplicate IDs, and do the copies disagree?
SELECT COUNT(*)                         AS duplicated_ids,
       SUM(times - 1)                   AS extra_rows_to_remove,
       SUM(variants > 1)                AS conflicting_ids     -- must be 0 to delete safely
FROM (
    SELECT delivery_id,
           COUNT(*) AS times,
           COUNT(DISTINCT CONCAT_WS('|', order_id, carrier_name, shipout_date, estdelivery_date,
                 actualdelivery_date, delivery_status, attempts, delivery_cost, delay_reason,
                 damage_reported, damage_type, claim_amount)) AS variants
    FROM deliveries_clean
    GROUP BY delivery_id
    HAVING COUNT(*) > 1
) t;

-- FIX: keep the first imported copy of each delivery_id.
-- Only run this when conflicting_ids = 0. If not 0, inspect those IDs first.
DELETE d
FROM deliveries_clean d
JOIN (
    SELECT raw_row_id,
           ROW_NUMBER() OVER (PARTITION BY delivery_id ORDER BY raw_row_id) AS copy_no
    FROM deliveries_clean
) r ON r.raw_row_id = d.raw_row_id
WHERE r.copy_no > 1;

-- CHECK 9b: expect total_rows = unique_ids = raw unique IDs from 01 / P1
SELECT COUNT(*) AS total_rows, COUNT(DISTINCT delivery_id) AS unique_ids FROM deliveries_clean;

/* ---------------------------------------------------------------------
   STEP 10. Date logic problems: flag, do not delete
   - date_conflict_flag     : delivered before it was shipped
   - promise_conflict_flag  : promised before it was shipped
   - status_date_flag       : 'Delivered' without a delivery date, or
                              Failed/Returned/In Transit WITH a delivery date
   Flagged rows stay in the table and are excluded only from the
   measures they would distort (on-time rate, days late).
   --------------------------------------------------------------------- */
ALTER TABLE deliveries_clean
    ADD COLUMN date_conflict_flag    TINYINT NOT NULL DEFAULT 0,
    ADD COLUMN promise_conflict_flag TINYINT NOT NULL DEFAULT 0,
    ADD COLUMN status_date_flag      TINYINT NOT NULL DEFAULT 0;

UPDATE deliveries_clean SET date_conflict_flag    = 1 WHERE actualdelivery_date < shipout_date;
UPDATE deliveries_clean SET promise_conflict_flag = 1 WHERE estdelivery_date    < shipout_date;
UPDATE deliveries_clean SET status_date_flag      = 1
WHERE (delivery_status = 'Delivered' AND actualdelivery_date IS NULL)
   OR (delivery_status IN ('Failed','Returned','In Transit') AND actualdelivery_date IS NOT NULL);

SELECT SUM(date_conflict_flag) AS delivered_before_shipped,
       SUM(promise_conflict_flag) AS promised_before_shipped,
       SUM(status_date_flag) AS status_date_mismatch
FROM deliveries_clean;

/* ---------------------------------------------------------------------
   STEP 11. Negative delivery costs -> sign corrected and flagged
   Assumption (state it in the README): the amount is right and only the
   sign was mis-keyed, because the absolute values sit inside the normal
   cost range of the same carrier (checked below).
   --------------------------------------------------------------------- */
-- CHECK: do the negative amounts look like normal costs when made positive?
SELECT carrier_name,
       SUM(delivery_cost < 0)                                  AS negative_rows,
       ROUND(AVG(CASE WHEN delivery_cost < 0 THEN -delivery_cost END), 2) AS avg_abs_negative,
       ROUND(AVG(CASE WHEN delivery_cost > 0 THEN  delivery_cost END), 2) AS avg_positive
FROM deliveries_clean
GROUP BY carrier_name;

ALTER TABLE deliveries_clean ADD COLUMN cost_sign_flag TINYINT NOT NULL DEFAULT 0;   -- 1 = sign corrected
UPDATE deliveries_clean SET cost_sign_flag = 1 WHERE delivery_cost < 0;
UPDATE deliveries_clean SET delivery_cost = ABS(delivery_cost) WHERE cost_sign_flag = 1;

SELECT SUM(cost_sign_flag) AS sign_corrected, SUM(delivery_cost < 0) AS still_negative FROM deliveries_clean;

/* ---------------------------------------------------------------------
   STEP 12. Damage fields: make damage_reported, damage_type and
   claim_amount agree. Order matters; each rule has its own count.
   Every changed row is flagged (damage_imputed_flag = 1) so the
   assumption can be switched off in analysis if challenged.
   --------------------------------------------------------------------- */
-- CHECK: the full combination table before the rules
SELECT damage_reported,
       CASE WHEN damage_type  IS NULL THEN 'no type'  ELSE 'has type'  END AS type_status,
       CASE WHEN claim_amount IS NULL THEN 'no claim' ELSE 'has claim' END AS claim_status,
       COUNT(*) AS n_rows
FROM deliveries_clean
GROUP BY damage_reported, type_status, claim_status
ORDER BY damage_reported, type_status, claim_status;

ALTER TABLE deliveries_clean ADD COLUMN damage_imputed_flag TINYINT NOT NULL DEFAULT 0;

-- Rule A: a damage type or a claim exists -> damage happened.
--         Covers flag blank OR flag 'No' (the original script only fixed blank + type,
--         and 'No' + claim, and missed 'No' + type).
UPDATE deliveries_clean
SET damage_reported = 'Yes', damage_imputed_flag = 1
WHERE COALESCE(damage_reported, 'No') = 'No'
  AND (damage_type IS NOT NULL OR claim_amount IS NOT NULL);

-- Rule B: damage = Yes but type unknown -> 'Unspecified'.
--         COALESCE-style rule: an existing damage_type is never overwritten
--         (the original claim rule overwrote it with 'Others').
UPDATE deliveries_clean
SET damage_type = 'Unspecified', damage_imputed_flag = 1
WHERE damage_reported = 'Yes' AND damage_type IS NULL;

-- Rule C: no flag, no type, no claim -> assumed no damage.
UPDATE deliveries_clean
SET damage_reported = 'No', damage_imputed_flag = 1
WHERE damage_reported IS NULL AND damage_type IS NULL AND claim_amount IS NULL;

-- CHECK: after the rules, 'No' rows must have no type and no claim; no NULL flags left
SELECT damage_reported,
       CASE WHEN damage_type  IS NULL THEN 'no type'  ELSE 'has type'  END AS type_status,
       CASE WHEN claim_amount IS NULL THEN 'no claim' ELSE 'has claim' END AS claim_status,
       COUNT(*) AS n_rows,
       SUM(damage_imputed_flag) AS imputed_rows
FROM deliveries_clean
GROUP BY damage_reported, type_status, claim_status
ORDER BY damage_reported, type_status, claim_status;

/* ---------------------------------------------------------------------
   STEP 13. Helper columns for analysis
   is_late / days_late are only filled when the delivery can be judged:
   Delivered, both dates present, no date conflicts. Otherwise NULL
   (unknown), never 0, so it cannot inflate the on-time rate.
   --------------------------------------------------------------------- */
ALTER TABLE deliveries_clean
    ADD COLUMN on_time_evaluable TINYINT NOT NULL DEFAULT 0,
    ADD COLUMN is_late           TINYINT,
    ADD COLUMN days_late         INT,
    ADD COLUMN damage_flag       TINYINT,
    ADD COLUMN claim_flag        TINYINT;

UPDATE deliveries_clean
SET on_time_evaluable = (delivery_status = 'Delivered'
                         AND actualdelivery_date IS NOT NULL
                         AND estdelivery_date    IS NOT NULL
                         AND date_conflict_flag = 0
                         AND promise_conflict_flag = 0);

UPDATE deliveries_clean
SET is_late     = CASE WHEN on_time_evaluable = 1 THEN actualdelivery_date > estdelivery_date END,
    days_late   = CASE WHEN on_time_evaluable = 1 THEN GREATEST(DATEDIFF(actualdelivery_date, estdelivery_date), 0) END,
    damage_flag = CASE damage_reported WHEN 'Yes' THEN 1 WHEN 'No' THEN 0 END,
    claim_flag  = CASE WHEN claim_amount > 0 THEN 1 ELSE 0 END;

/* ---------------------------------------------------------------------
   STEP 14. Final validation (copy these numbers into the README)
   --------------------------------------------------------------------- */
SELECT (SELECT COUNT(*) FROM deliveries_raw)              AS raw_rows,
       COUNT(*)                                           AS clean_rows,
       COUNT(DISTINCT delivery_id)                        AS unique_ids,
       SUM(delivery_status NOT IN ('Delivered','Failed','Returned','In Transit') OR delivery_status IS NULL) AS bad_status,
       SUM(damage_reported IS NULL)                       AS null_damage_flag,
       SUM(delivery_cost < 0)                             AS negative_costs,
       SUM(on_time_evaluable)                             AS on_time_evaluable_rows,
       SUM(date_conflict_flag)                            AS date_conflicts,
       SUM(promise_conflict_flag)                         AS promise_conflicts,
       SUM(status_date_flag)                              AS status_date_mismatches,
       SUM(cost_sign_flag)                                AS cost_sign_corrections,
       SUM(damage_imputed_flag)                           AS damage_imputations
FROM deliveries_clean;
