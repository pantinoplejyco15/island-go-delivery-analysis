/* =====================================================================
   Island Go Logistics | 00_setup_raw_tables.sql
   Purpose : Create the RAW landing tables and load the CSV files.
   Rule    : Raw tables are never modified. Every cleaning step reads
             from a raw table and writes to a *_clean table, so the
             whole project can be rebuilt by re-running scripts 00-04.
   Engine  : MySQL 8.0+
   Run order: 00 -> 01 -> 02 -> 03 -> 04
   ===================================================================== */

CREATE DATABASE IF NOT EXISTS island_go;
USE island_go;

/* Every column is loaded as text (VARCHAR) on purpose.
   If MySQL typed the columns during import, bad values such as
   "PHP 1,200" or "05-Mar-24" would be silently turned into 0 or NULL
   before we could see them. Loading as text keeps the evidence. */

DROP TABLE IF EXISTS carriers_raw;
CREATE TABLE carriers_raw (
    carrier_id     VARCHAR(20),
    carrier_name   VARCHAR(100),
    service_level  VARCHAR(50),
    base_fee_php   VARCHAR(30)
);

DROP TABLE IF EXISTS deliveries_raw;
CREATE TABLE deliveries_raw (
    raw_row_id         INT AUTO_INCREMENT PRIMARY KEY,  -- import order; used to keep the first copy of a duplicate
    delivery_id        VARCHAR(30),
    order_id           VARCHAR(30),
    carrier_name       VARCHAR(100),
    ship_date          VARCHAR(30),
    promised_date      VARCHAR(30),
    delivered_date     VARCHAR(30),
    delivery_status    VARCHAR(30),
    delivery_attempts  VARCHAR(10),
    delivery_cost_php  VARCHAR(30),
    delay_reason       VARCHAR(100),
    damage_reported    VARCHAR(20),
    damage_type        VARCHAR(50),
    claim_amount_php   VARCHAR(30)
);

/* ---- Load the CSVs ---------------------------------------------------
   Option A (MySQL Workbench): Table Data Import Wizard -> "Use existing
   table" -> carriers_raw / deliveries_raw. Leave raw_row_id unmapped.

   Option B (SQL): needs local_infile enabled on server and client.
   Change the file paths to your own. If the CSV was saved on Windows,
   use LINES TERMINATED BY '\r\n'.                                       */

-- LOAD DATA LOCAL INFILE 'C:/island_go/data/carriers.csv'
-- INTO TABLE carriers_raw
-- FIELDS TERMINATED BY ',' OPTIONALLY ENCLOSED BY '"'
-- LINES TERMINATED BY '\n'
-- IGNORE 1 LINES
-- (carrier_id, carrier_name, service_level, base_fee_php);

-- LOAD DATA LOCAL INFILE 'C:/island_go/data/deliveries.csv'
-- INTO TABLE deliveries_raw
-- FIELDS TERMINATED BY ',' OPTIONALLY ENCLOSED BY '"'
-- LINES TERMINATED BY '\n'
-- IGNORE 1 LINES
-- (delivery_id, order_id, carrier_name, ship_date, promised_date,
--  delivered_date, delivery_status, delivery_attempts, delivery_cost_php,
--  delay_reason, damage_reported, damage_type, claim_amount_php);

-- Check the load: compare with the row count of the CSV (minus header).
SELECT 'carriers_raw'   AS table_name, COUNT(*) AS row_count FROM carriers_raw
UNION ALL
SELECT 'deliveries_raw', COUNT(*) FROM deliveries_raw;
