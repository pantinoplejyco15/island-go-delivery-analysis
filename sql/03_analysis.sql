(SELECT ship_date AS original_text, shipout_date AS converted_date
 FROM deliveries WHERE ship_date LIKE '%/%/%' LIMIT 3)
UNION ALL
(SELECT ship_date, shipout_date
 FROM deliveries WHERE ship_date LIKE '%-%-%' LIMIT 3);
 
 

 UPDATE deliveries
SET shipout_date =
CASE
  WHEN ship_date LIKE '%/%/%' THEN STR_TO_DATE(ship_date, '%m/%d/%Y')
  WHEN ship_date LIKE '%-%-%' THEN STR_TO_DATE(ship_date, '%d-%b-%y')
END;



SELECT claim_amount_php AS original_text, claim_amount AS converted_amount
FROM deliveries
WHERE claim_amount_php <> ''
  AND claim_amount_php NOT REGEXP '^[0-9]+(\\.[0-9]+)?$'
LIMIT 5;


UPDATE deliveries
SET claim_amount = 
	CAST(REGEXP_REPLACE(claim_amount_php, '[^0-9.]', '') AS DECIMAL(10,2))
WHERE claim_amount_php <> '';



SELECT carrier_name, 
       COUNT(*) AS delivered_orders,
       SUM(actualdelivery_date <= estdelivery_date) AS on_time,
       ROUND(100 * AVG(actualdelivery_date <= estdelivery_date), 1) AS on_time_pct
FROM deliveries
WHERE delivery_status = 'Delivered'
  AND actualdelivery_date IS NOT NULL
  AND date_conflict_flag = 0 
GROUP BY carrier_name
ORDER BY on_time_pct;

SELECT delay_reason, 
       COUNT(*) AS cases,
       ROUND(100 * COUNT(*) / SUM(COUNT(*)) OVER (), 1) AS pct_of_delays
FROM deliveries
WHERE delay_reason IS NOT NULL
GROUP BY delay_reason
ORDER BY cases DESC;

SELECT carrier_name, 
       COUNT(*) AS deliveries,
       ROUND(100 * AVG(damage_reported = 'Yes'), 1) AS damage_pct,
       COUNT(claim_amount) AS claims,
       ROUND(SUM(claim_amount), 2) AS total_claims_php
FROM deliveries
GROUP BY carrier_name
ORDER BY damage_pct DESC;

SELECT damage_type, 
       COUNT(claim_amount) AS claims,
       ROUND(SUM(claim_amount), 2) AS total_claims_php,
       ROUND(AVG(claim_amount), 2) AS avg_claim_php
FROM deliveries
WHERE damage_type IS NOT NULL
GROUP BY damage_type
ORDER BY total_claims_php DESC;


SELECT MIN(claim_amount) AS Min_amount,
	   MAX(claim_amount) AS Max_amount
	FROM deliveries
	WHERE claim_amount IS NOT NULL;
    
SELECT delivery_id, carrier_name, damage_type, claim_amount
FROM deliveries
WHERE claim_amount IS NOT NULL
ORDER BY claim_amount DESC
LIMIT 10;

SELECT COUNT(*) AS total_deliveries,
       SUM(damage_reported = 'Yes') AS damaged,
       ROUND(100 * AVG(damage_reported = 'Yes'), 1) AS damage_pct
FROM deliveries;



