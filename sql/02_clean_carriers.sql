/* =====================================================================
   Island Go Logistics | 02_clean_carriers.sql
   Purpose : Build carriers_clean from carriers_raw.
   ===================================================================== */
USE island_go;

DROP TABLE IF EXISTS carriers_clean;
CREATE TABLE carriers_clean (
    carrier_id     VARCHAR(10) PRIMARY KEY,
    carrier_name   VARCHAR(100) NOT NULL,
    service_level  VARCHAR(50),
    base_fee_php   DECIMAL(10,2)
);

/* Names are set from the carrier_id because the ID is the reliable key.
   ELSE keeps the trimmed original so an unexpected ID is never turned
   into NULL (the original script had no ELSE). */
INSERT INTO carriers_clean (carrier_id, carrier_name, service_level, base_fee_php)
SELECT TRIM(carrier_id),
       CASE TRIM(carrier_id)
           WHEN 'CR01' THEN 'Swift Route Express'
           WHEN 'CR02' THEN 'Island Link Couriers'
           WHEN 'CR03' THEN 'Quick Parcel PH'
           WHEN 'CR04' THEN 'Metro Dash'
           ELSE TRIM(carrier_name)
       END,
       NULLIF(TRIM(service_level), ''),
       -- CONVERT(... USING utf8mb4) stops MySQL 8.0 from dropping the decimals after REGEXP_REPLACE
       CAST(NULLIF(CONVERT(REGEXP_REPLACE(TRIM(base_fee_php), '[^0-9.]', '') USING utf8mb4), '') AS DECIMAL(10,2))
FROM carriers_raw;

-- Check: one row per carrier, no blank names, fee converted for every row.
SELECT COUNT(*)                       AS carriers,
       SUM(carrier_name IS NULL)      AS missing_names,
       SUM(base_fee_php IS NULL)      AS missing_fees
FROM carriers_clean;

SELECT * FROM carriers_clean ORDER BY carrier_id;
