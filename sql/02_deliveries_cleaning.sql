RENAME TABLE deliveries_1 to deliveries;

CREATE TABLE deliveries_1 AS SELECT * FROM deliveries_backup;

DESCRIBE deliveries;

SELECT * 
	FROM deliveries
    LIMIT 1000;
    
    
-- SELECT delivery_status FROM deliveries;

SET SQL_SAFE_UPDATES = 0;  -- turn on safe updates

UPDATE  deliveries
	SET delivery_id			= TRIM(delivery_id),
		order_id			= TRIM(order_id),
		carrier_name		= TRIM(carrier_name),
		ship_date			= TRIM(ship_date),
        promised_date 		= TRIM(promised_date),
		delivered_date 		= TRIM(delivered_date),
        delivery_status 	= TRIM(delivery_status),
        delivery_attempts 	= TRIM(delivery_attempts),
        delivery_cost_php 	= TRIM(delivery_cost_php),
        delay_reason		= TRIM(delay_reason),
        damage_reported 	= TRIM(damage_reported),
        damage_type 		= TRIM(damage_type),
        claim_amount_php 	= TRIM(claim_amount_php);
        
UPDATE deliveries -- standardizing the carrier names
	SET carrier_name = CASE
		WHEN LOWER(REPLACE(TRIM(carrier_name), ' ', '')) LIKE 'swiftroute%' THEN 'Swift Route Express'
		WHEN LOWER(REPLACE(TRIM(carrier_name), ' ', '')) LIKE 'islandlink%' THEN 'Island Link Couriers'
		WHEN LOWER(REPLACE(TRIM(carrier_name), ' ', '')) LIKE 'quickparcel%' THEN 'Quick Parcel PH'
		WHEN LOWER(REPLACE(TRIM(carrier_name), ' ', '')) LIKE 'metrodash%' THEN 'Metro Dash'
	END;

UPDATE deliveries -- converting blank/nulls to 'Others'
	SET carrier_name = 'Others'
	WHERE carrier_name IS NULL OR TRIM(carrier_name) = '';
        
SELECT count(*) - count(carrier_name) -- checking number of nulls
	FROM deliveries;

SELECT count(actualdelivery_date) -- verify counts
	FROM deliveries;
	

SELECT delivered_date, -- verifying date conversion from text
CASE
	WHEN delivered_date LIKE '%/%/%' THEN STR_TO_DATE(delivered_date, '%m/%d/%Y')
	WHEN delivered_date LIKE '%-%-%' THEN STR_TO_DATE(delivered_date, '%d-%b-%y')
END AS converted
	FROM deliveries
	LIMIT 500;

SELECT count(CASE
		WHEN delivered_date LIKE '%/%/%' THEN STR_TO_DATE(delivered_date, '%m/%d/%Y')
		WHEN delivered_date LIKE '%-%-%' THEN STR_TO_DATE(delivered_date, '%d-%b-%y')
	END) AS converted
FROM deliveries;

ALTER TABLE deliveries -- adding columns
	ADD column shipout_date date,
    ADD column estdelivery_date date,
    ADD column actualdelivery_date date;
    
UPDATE deliveries -- update columns converting into date
SET shipout_date =
	CASE
		WHEN ship_date LIKE '%/%/%' THEN STR_TO_DATE(ship_date, '%m/%d/%Y')
		WHEN ship_date LIKE '%-%-%' THEN STR_TO_DATE(ship_date, '%d-%b-%y')
	END;
    
UPDATE deliveries -- update columns converting into date
SET estdelivery_date =
	CASE
		WHEN promised_date LIKE '%/%/%' THEN STR_TO_DATE(promised_date, '%m/%d/%Y')
		WHEN promised_date LIKE '%-%-%' THEN STR_TO_DATE(promised_date, '%d-%b-%y')
	END;
    
UPDATE deliveries -- update columns converting into date
SET actualdelivery_date =
	CASE
		WHEN delivered_date LIKE '%/%/%' THEN STR_TO_DATE(delivered_date, '%m/%d/%Y')
		WHEN delivered_date LIKE '%-%-%' THEN STR_TO_DATE(delivered_date, '%d-%b-%y')
	END;

SELECT delivered_date, actualdelivery_date -- verify the old format and new format
	FROM deliveries
    LIMIT 500;
    
SELECT count(*) -- verify the count if the dates make sense 
	FROM deliveries
    WHERE actualdelivery_date < shipout_date;
    
SELECT	delivery_id,  -- Know what are the rows that is inconsistent with dates
		order_id, 
        carrier_name, 
        ship_date,
        delivered_date,
        shipout_date,
        actualdelivery_date,
        date_conflict_flag
	FROM deliveries
    WHERE actualdelivery_date < shipout_date
    LIMIT 45;
	
ALTER TABLE deliveries
	ADD column date_conflict_flag TINYINT DEFAULT 0;
    
UPDATE deliveries
	SET date_conflict_flag = 1
    WHERE actualdelivery_date < shipout_date;
    
SELECT count(*)
	FROM deliveries
    WHERE date_conflict_flag = 1;
    
SELECT delivery_status, -- standardizing the Delivery Status
    CASE
		WHEN LOWER(REPLACE(TRIM(delivery_status), ' ', '')) LIKE 'delivered%' THEN 'Delivered'
		WHEN LOWER(REPLACE(TRIM(delivery_status), ' ', '')) LIKE 'failed%' THEN 'Failed'
        WHEN LOWER(REPLACE(TRIM(delivery_status), ' ', '')) LIKE 'returned%' THEN 'Returned'
	END AS deliverystatus_converted
FROM deliveries
LIMIT 500;

SELECT count( CASE   -- verify number of conversion
		WHEN LOWER(REPLACE(TRIM(delivery_status), ' ', '')) LIKE 'delivered%' THEN 'Delivered'
		WHEN LOWER(REPLACE(TRIM(delivery_status), ' ', '')) LIKE 'failed%' THEN 'Failed'
        WHEN LOWER(REPLACE(TRIM(delivery_status), ' ', '')) LIKE 'returned%' THEN 'Returned'
	END) AS deliverystatus_converted
FROM deliveries;

SELECT delivery_status, COUNT(*) -- verify the categories
	FROM deliveries
	GROUP BY delivery_status;


UPDATE deliveries		-- standardizing the Delivery Status
SET delivery_status = CASE
		WHEN LOWER(REPLACE(TRIM(delivery_status), ' ', '')) LIKE 'delivered%' THEN 'Delivered'
		WHEN LOWER(REPLACE(TRIM(delivery_status), ' ', '')) LIKE 'failed%' THEN 'Failed'
        WHEN LOWER(REPLACE(TRIM(delivery_status), ' ', '')) LIKE 'returned%' THEN 'Returned'
        ELSE delivery_status
	END;  
    
SELECT delay_reason, COUNT(*) -- verify the categories
	FROM deliveries
	GROUP BY delay_reason;
    
SELECT -- verify the blank spaces
    SUM(CASE WHEN delay_reason IS NULL THEN 1 ELSE 0 END) AS null_count,
    SUM(CASE WHEN delay_reason = '' THEN 1 ELSE 0 END) AS empty_string_count,
    SUM(CASE WHEN LENGTH(delay_reason) > 0 AND TRIM(delay_reason) = '' THEN 1 ELSE 0 END) AS spaces_only_count
FROM deliveries;

UPDATE deliveries -- Convert blank spaces to null
SET delay_reason = NULL
	WHERE delay_reason = '';
    
SELECT  -- verify if the data is consistent
    CASE WHEN delay_reason IS NULL OR TRIM(delay_reason) = ''
         THEN 'No reason' ELSE 'Has reason' END AS reason_status,
    CASE WHEN actualdelivery_date IS NULL THEN 'No delivery date'
         WHEN actualdelivery_date > estdelivery_date THEN 'Late'
         ELSE 'On time' END AS timing,
    COUNT(*) AS total
FROM deliveries
GROUP BY reason_status, timing;

SELECT delivery_status, count(*)
	FROM deliveries
    WHERE actualdelivery_date IS NULL
GROUP BY delivery_status;

UPDATE deliveries
	SET delay_reason = 'Address issue'
    WHERE delay_reason = 'Wrong address';
    

SELECT damage_reported, -- standardizing the damage_reported
    CASE
		WHEN LOWER(REPLACE(TRIM(damage_reported), ' ', '')) LIKE 'y%' THEN 'Yes'
		WHEN LOWER(REPLACE(TRIM(damage_reported), ' ', '')) LIKE 'n%' THEN 'No'
        WHEN LOWER(REPLACE(TRIM(damage_reported), ' ', '')) LIKE 'FALSE' THEN 'No'
        WHEN LOWER(REPLACE(TRIM(damage_reported), ' ', '')) LIKE 'TRUE' THEN 'Yes'
	END AS damagereported_converted
FROM deliveries
LIMIT 500;

SELECT count( CASE  -- verify number of converted cells)
		WHEN LOWER(REPLACE(TRIM(damage_reported), ' ', '')) LIKE 'y%' THEN 'Yes'
		WHEN LOWER(REPLACE(TRIM(damage_reported), ' ', '')) LIKE 'n%' THEN 'No'
        WHEN LOWER(REPLACE(TRIM(damage_reported), ' ', '')) LIKE 'f%' THEN 'No'
        WHEN LOWER(REPLACE(TRIM(damage_reported), ' ', '')) LIKE 't%' THEN 'Yes'
	END) AS damagereported_converted
FROM deliveries;

UPDATE deliveries -- changing the values
    SET damage_reported =
		CASE
		WHEN LOWER(REPLACE(TRIM(damage_reported), ' ', '')) LIKE 'y%' THEN 'Yes'
		WHEN LOWER(REPLACE(TRIM(damage_reported), ' ', '')) LIKE 'n%' THEN 'No'
        WHEN LOWER(REPLACE(TRIM(damage_reported), ' ', '')) LIKE 'FALSE' THEN 'No'
        WHEN LOWER(REPLACE(TRIM(damage_reported), ' ', '')) LIKE 'TRUE' THEN 'Yes'
	END;
    

SELECT damage_reported, COUNT(*) -- verify the categories
	FROM deliveries
	GROUP BY damage_reported;
    

SELECT damage_type, COUNT(*) -- verify the categories
	FROM deliveries
	GROUP BY damage_type;

SELECT -- verify the blank spaces
    SUM(CASE WHEN damage_type IS NULL THEN 1 ELSE 0 END) AS null_count,
    SUM(CASE WHEN damage_type = '' THEN 1 ELSE 0 END) AS empty_string_count,
    SUM(CASE WHEN LENGTH(damage_type) > 0 AND TRIM(damage_type) = '' THEN 1 ELSE 0 END) AS spaces_only_count
FROM deliveries;

UPDATE deliveries -- Convert blank spaces to null
SET damage_type = NULL
	WHERE damage_type = '';
    

SELECT -- verify damage_type vs damage_reported consistency
    damage_reported,
    CASE WHEN damage_type IS NULL THEN 'No reason' ELSE 'Has reason' END AS reason_status,
    COUNT(*) AS total
FROM deliveries
GROUP BY damage_reported, reason_status;


SELECT COUNT(*) AS rows_9    -- type present, flag blank
	FROM deliveries
	WHERE damage_reported IS NULL AND damage_type IS NOT NULL;

SELECT COUNT(*) AS rows_10   -- flagged Yes, no type
	FROM deliveries
	WHERE damage_reported = 'Yes' AND damage_type IS NULL;

SELECT COUNT(*) AS rows_443  -- both blank
	FROM deliveries
	WHERE damage_reported IS NULL AND damage_type IS NULL;
    

UPDATE deliveries -- 9 rows: damage type exists, so damage was reported
	SET damage_reported = 'Yes'
	WHERE damage_reported IS NULL AND damage_type IS NOT NULL;

UPDATE deliveries -- 10 rows: damage reported but type unknown
	SET damage_type = 'Others'
	WHERE damage_reported = 'Yes' AND damage_type IS NULL;

UPDATE deliveries -- 443 rows: no flag and no type, assumed no damage
	SET damage_reported = 'No'
	WHERE damage_reported IS NULL AND damage_type IS NULL;
    
SELECT  -- verify the update 
    damage_reported,
    CASE WHEN damage_type IS NULL THEN 'No reason' ELSE 'Has reason' END AS reason_status,
    COUNT(*) AS total
FROM deliveries
	GROUP BY damage_reported, reason_status;
    


SELECT -- sanity check for the numeric columns
    MIN(delivery_cost_php) AS min_cost, MAX(delivery_cost_php) AS max_cost,
    SUM(delivery_cost_php IS NULL) AS null_costs,
    MIN(delivery_attempts) AS min_attempts, MAX(delivery_attempts) AS max_attempts,
    SUM(delivery_attempts IS NULL) AS null_attempts
FROM deliveries;

SELECT  -- sanity check of claim_amount_php
    COUNT(*) AS total,
    SUM(claim_amount_php IS NULL) AS null_count,
    SUM(claim_amount_php = '') AS empty_count,
    SUM(claim_amount_php IS NOT NULL AND claim_amount_php <> '' 
        AND claim_amount_php NOT REGEXP '^[0-9]+(\\.[0-9]+)?$') AS non_numeric
FROM deliveries;

SELECT COUNT(*) AS negative_rows, -- know how many rows has negative values
       MIN(delivery_cost_php) AS min_cost,
       MAX(delivery_cost_php) AS max_neg_cost
FROM deliveries
WHERE delivery_cost_php < 0;

SELECT delivery_id, carrier_name, delivery_status, delivery_cost_php -- know the rows that has negative values
	FROM deliveries
	WHERE delivery_cost_php < 0
	ORDER BY delivery_cost_php
	LIMIT 20;

SELECT carrier_name,   -- verify if the delivery cost is the same range as the negative values we got
		COUNT(*) AS rows_positive,
		MIN(delivery_cost_php) AS min_cost,
		ROUND(AVG(delivery_cost_php), 2) AS avg_cost,
		MAX(delivery_cost_php) AS max_cost
	FROM deliveries
	WHERE delivery_cost_php > 0
	GROUP BY carrier_name;

SELECT delivery_status, COUNT(*) AS negative_rows   -- verify if the negative values are has 'Delivered' Status
	FROM deliveries
	WHERE delivery_cost_php < 0
	GROUP BY delivery_status;

SELECT COUNT(*) AS zero_rows FROM deliveries WHERE delivery_cost_php = 0;

ALTER TABLE deliveries
	ADD COLUMN cost_sign_flag TINYINT DEFAULT 0;   -- 1 = sign corrected

UPDATE deliveries
	SET cost_sign_flag = 1
	WHERE delivery_cost_php < 0;

UPDATE deliveries
	SET delivery_cost_php = ABS(delivery_cost_php)
	WHERE cost_sign_flag = 1;
    
SELECT SUM(cost_sign_flag) AS flagged_rows,        -- expect 49
       MIN(delivery_cost_php) AS min_cost,         -- expect positive, about 58.42
       SUM(delivery_cost_php < 0) AS still_negative -- expect 0
FROM deliveries;

SELECT 
    COUNT(*) AS total,
    SUM(claim_amount_php IS NULL) AS null_count,
    SUM(claim_amount_php = '') AS empty_count,
    SUM(claim_amount_php IS NOT NULL AND claim_amount_php <> '' 
        AND claim_amount_php NOT REGEXP '^[0-9]+(\\.[0-9]+)?$') AS non_numeric
FROM deliveries;

SELECT claim_amount_php, COUNT(*) AS times  -- verify the amounts
	FROM deliveries
	WHERE claim_amount_php IS NOT NULL AND claim_amount_php <> ''
		AND claim_amount_php NOT REGEXP '^[0-9]+(\\.[0-9]+)?$'
	GROUP BY claim_amount_php
	ORDER BY times DESC
		LIMIT 20;
        
SELECT damage_reported,
       CASE WHEN claim_amount_php IS NULL OR claim_amount_php = '' THEN 'No claim' ELSE 'Has claim' END AS claim_status,
       COUNT(*) AS total
FROM deliveries
GROUP BY damage_reported, claim_status;

ALTER TABLE deliveries -- add table to put the numeric data
	ADD COLUMN claim_amount DECIMAL(10,2);

UPDATE deliveries -- convert numeric
	SET claim_amount = CAST(REGEXP_REPLACE(claim_amount_php, '[^0-9.]', '') AS DECIMAL(10,2))
	WHERE claim_amount_php <> '';

SELECT COUNT(claim_amount) AS with_claim,            -- expect 449
       SUM(claim_amount IS NULL) AS no_claim,        -- expect 10016
       MIN(claim_amount) AS min_claim,
       MAX(claim_amount) AS max_claim
FROM deliveries;

SELECT claim_amount_php, claim_amount                -- spot-check the 35 fixed rows
	FROM deliveries
	WHERE claim_amount_php <> '' AND claim_amount_php NOT REGEXP '^[0-9]+(\\.[0-9]+)?$'
	LIMIT 10;
    
UPDATE deliveries
	SET 	damage_reported = 'Yes',
			damage_type = 'Others'
		WHERE damage_reported = 'No' AND claim_amount IS NOT NULL;

SELECT damage_reported,
       CASE WHEN claim_amount IS NULL THEN 'No claim' ELSE 'Has claim' END AS claim_status,
       COUNT(*) AS total
FROM deliveries
GROUP BY damage_reported, claim_status;

SELECT delivery_id, COUNT(*) AS times -- check for duplicates
	FROM deliveries
	GROUP BY delivery_id
	HAVING COUNT(*) > 1;
    
SELECT COUNT(*) AS duplicated_ids,  -- check how big is the duplicate deliveries
       SUM(times) AS rows_involved,
       SUM(times - 1) AS extra_rows_to_remove,
       MAX(times) AS max_copies
FROM (
    SELECT delivery_id, COUNT(*) AS times
    FROM deliveries
    GROUP BY delivery_id
    HAVING COUNT(*) > 1
) t;

SELECT SUM(variants = 1) AS exact_duplicate_ids, -- this is to check if the duplicates is conflicting to each other
       SUM(variants > 1) AS conflicting_ids
FROM (
    SELECT delivery_id,
           COUNT(DISTINCT CONCAT_WS('|', order_id, carrier_name, shipout_date,
                  estdelivery_date, actualdelivery_date, delivery_status,
                  delivery_attempts, delivery_cost_php, delay_reason,
                  damage_reported, damage_type, claim_amount)) AS variants
    FROM deliveries
    GROUP BY delivery_id
    HAVING COUNT(*) > 1
) t;

CREATE TABLE deliveries_backup2 AS SELECT * FROM deliveries;

ALTER TABLE deliveries ADD COLUMN row_id INT AUTO_INCREMENT PRIMARY KEY;

DELETE d1
FROM deliveries d1
JOIN deliveries d2
  ON d1.delivery_id = d2.delivery_id
 AND d1.row_id > d2.row_id;

SELECT COUNT(*) AS total_rows FROM deliveries;   -- should still be 10,465
SHOW TABLES LIKE 'deliveries_backup';            -- should list the backup


SELECT COUNT(*) AS backup_rows FROM deliveries_backup;   -- expect 10,465

SELECT SUM(variants = 1) AS exact_duplicate_ids,         -- expect 109
       SUM(variants > 1) AS conflicting_ids              -- expect 0
FROM (
    SELECT delivery_id,
           COUNT(DISTINCT CONCAT_WS('|', order_id, carrier_name, shipout_date,
                  estdelivery_date, actualdelivery_date, delivery_status,
                  delivery_attempts, delivery_cost_php, delay_reason,
                  damage_reported, damage_type, claim_amount)) AS variants
    FROM deliveries
    GROUP BY delivery_id
    HAVING COUNT(*) > 1
) t;
	
SELECT COUNT(*) AS total_rows, -- verify that no duplicates
       COUNT(DISTINCT delivery_id) AS unique_ids
FROM deliveries;

SELECT
	delivery_id,
    carrier_name,
    shipout_date,
    estdelivery_date,
    actualdelivery_date,
    delivery_status,
    delivery_attempts,
    delivery_cost_php,
    delay_reason,
    damage_reported,
    damage_flag,
    damage_type,
    claim_amount,
    claim_flag
FROM deliveries;

SELECT damage_reported, COUNT(*) AS total
	FROM deliveries
GROUP BY damage_reported;

ALTER TABLE deliveries -- adding a column as number
	ADD COLUMN damage_flag TINYINT;

UPDATE deliveries -- if I want to convert a text to number
SET damage_flag = CASE
    WHEN damage_reported = 'Yes' THEN 1
    WHEN damage_reported = 'No'  THEN 0
    ELSE NULL
END;

SELECT damage_reported, damage_flag, COUNT(*) AS total
	FROM deliveries
GROUP BY damage_reported, damage_flag;

SELECT claim_amount, COUNT(*) AS total
	FROM deliveries
GROUP BY claim_amount;

ALTER TABLE deliveries -- adding a column as number
	ADD COLUMN claim_flag TINYINT;
    
UPDATE deliveries 
SET claim_flag = CASE
    WHEN claim_amount > 0 THEN 1
    ELSE 0
END;

SELECT claim_flag, COUNT(*) AS total
	FROM deliveries
GROUP BY claim_flag;

SELECT damage_reported, claim_flag, COUNT(*) AS total
	FROM deliveries
GROUP BY damage_reported, claim_flag;





