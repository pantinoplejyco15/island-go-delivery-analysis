/* =====================================================================
   Island Go Logistics | 05_optional_region_check.sql   (OPTIONAL)
   Purpose : Fair carrier comparison. Carriers do not serve the same
             areas (Metro Dash only delivers in Luzon), so an overall
             on-time rate partly reflects WHERE a carrier delivers.
             This script links each delivery to its destination island
             group (orders -> regions) and compares carriers like for like.
   Needs   : orders.csv and regions.csv, loaded below. Run after 03.
   ===================================================================== */
USE island_go;
SET SQL_SAFE_UPDATES = 0;

DROP TABLE IF EXISTS orders_raw;
CREATE TABLE orders_raw (
    order_id VARCHAR(30), order_date VARCHAR(30), customer_id VARCHAR(30),
    destination_city VARCHAR(100), product_category VARCHAR(100),
    payment_method VARCHAR(50), order_value_php VARCHAR(30)
) CHARACTER SET utf8mb4;

DROP TABLE IF EXISTS regions_raw;
CREATE TABLE regions_raw (
    region_id VARCHAR(10), city VARCHAR(100), province_region VARCHAR(100),
    island_group VARCHAR(50), standard_delivery_days VARCHAR(10)
);

-- Load with the Workbench wizard into these tables, or (change the paths):
-- LOAD DATA LOCAL INFILE 'C:/island_go/data/orders.csv' INTO TABLE orders_raw CHARACTER SET utf8mb4
-- FIELDS TERMINATED BY ',' OPTIONALLY ENCLOSED BY '"' LINES TERMINATED BY '\r\n' IGNORE 1 LINES;
-- LOAD DATA LOCAL INFILE 'C:/island_go/data/regions.csv' INTO TABLE regions_raw
-- FIELDS TERMINATED BY ',' OPTIONALLY ENCLOSED BY '"' LINES TERMINATED BY '\r\n' IGNORE 1 LINES;

/* Step 1. One clean row per order, with the city spelled as in regions.
   Spellings found: 'QC', 'Quezon  City', 'MAKATI', 'Makati City', 'CDO',
   'City of Manila', 'Cebu', 'Davao', ... Matching ignores case and spaces.
   orders.csv has exact duplicate rows too (10,560 rows, 10,500 orders).   */
DROP TABLE IF EXISTS orders_clean;
CREATE TABLE orders_clean AS
SELECT DISTINCT
       TRIM(order_id) AS order_id,
       CASE LOWER(REPLACE(TRIM(destination_city), ' ', ''))
           WHEN 'qc'            THEN 'Quezon City'
           WHEN 'quezoncity'    THEN 'Quezon City'
           WHEN 'manila'        THEN 'Manila'
           WHEN 'cityofmanila'  THEN 'Manila'
           WHEN 'makati'        THEN 'Makati'
           WHEN 'makaticity'    THEN 'Makati'
           WHEN 'cebu'          THEN 'Cebu City'
           WHEN 'cebucity'      THEN 'Cebu City'
           WHEN 'davao'         THEN 'Davao City'
           WHEN 'davaocity'     THEN 'Davao City'
           WHEN 'iloilo'        THEN 'Iloilo City'
           WHEN 'iloilocity'    THEN 'Iloilo City'
           WHEN 'baguio'        THEN 'Baguio'
           WHEN 'baguiocity'    THEN 'Baguio'
           WHEN 'angeles'       THEN 'Angeles'
           WHEN 'angelescity'   THEN 'Angeles'
           WHEN 'bacolod'       THEN 'Bacolod'
           WHEN 'bacolodcity'   THEN 'Bacolod'
           WHEN 'zamboanga'     THEN 'Zamboanga City'
           WHEN 'zamboangacity' THEN 'Zamboanga City'
           WHEN 'tacloban'      THEN 'Tacloban'
           WHEN 'taclobancity'  THEN 'Tacloban'
           WHEN 'cagayandeoro'  THEN 'Cagayan de Oro'
           WHEN 'cdo'           THEN 'Cagayan de Oro'
           ELSE TRIM(destination_city)
       END AS city
FROM orders_raw;

-- CHECK: one row per order (expect orders = unique_orders), and every city found in regions
SELECT COUNT(*) AS orders, COUNT(DISTINCT order_id) AS unique_orders,
       SUM(city NOT IN (SELECT TRIM(city) FROM regions_raw)) AS city_not_in_regions
FROM orders_clean;

/* Step 2. On-time and damage by island group and carrier ----------------- */
SELECT r.island_group,
       d.carrier_name,
       SUM(d.on_time_evaluable)                 AS evaluable_deliveries,
       ROUND(100 * (1 - AVG(d.is_late)), 1)     AS on_time_pct,
       ROUND(100 * AVG(d.damage_flag), 1)       AS damage_pct
FROM deliveries_clean d
LEFT JOIN orders_clean o  ON o.order_id = d.order_id
LEFT JOIN regions_raw  r  ON TRIM(r.city) = o.city
GROUP BY r.island_group, d.carrier_name
ORDER BY r.island_group, on_time_pct;
