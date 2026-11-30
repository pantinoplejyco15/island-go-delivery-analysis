CREATE TABLE carriers_backup AS SELECT * FROM carriers; --

DESCRIBE carriers;
SELECT * FROM carriers;

SET SQL_SAFE_UPDATES = 0;

UPDATE  carriers
	SET carrier_id		= TRIM(carrier_id),
		carrier_name		= TRIM(carrier_name),
		service_level	= TRIM(service_level),
		base_fee_php		= TRIM(base_fee_php);

UPDATE carriers -- This is where we change the content of the rows
SET carrier_name = CASE
    WHEN carrier_id = 'CR01' THEN 'Swift Route Express'
    WHEN carrier_id = 'CR02' THEN 'Island Link Couriers'
    WHEN carrier_id = 'CR03' THEN 'Quick Parcel PH'
    WHEN carrier_id = 'CR04' THEN 'Metro Dash'
END;

SELECT * FROM carriers
        

        