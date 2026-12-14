/* =====================================================================
   Island Go Logistics | 04_analysis.sql
   Purpose : READ-ONLY business analysis on deliveries_clean.
             No UPDATE / ALTER here: cleaning lives in 02 and 03.
   Definitions (use the same wording in the README):
     - Late          : actualdelivery_date > estdelivery_date
     - On-time rate  : on-time / on-time-evaluable deliveries, where
                       evaluable = Delivered, both dates present, no date
                       conflict (see 03, STEP 13)
     - Damage rate   : damaged deliveries / all deliveries
     - Claim cost    : SUM(claim_amount) in PHP
   ===================================================================== */
USE island_go;

/* Q0. Scope of the data ------------------------------------------------- */
SELECT COUNT(*)            AS deliveries,
       MIN(shipout_date)   AS first_ship_date,
       MAX(shipout_date)   AS last_ship_date,
       COUNT(DISTINCT carrier_name) AS carriers
FROM deliveries_clean;

/* Q1. Headline KPIs ------------------------------------------------------ */
SELECT COUNT(*)                                                    AS total_deliveries,
       ROUND(100 * AVG(delivery_status = 'Delivered'), 1)          AS delivered_pct,
       ROUND(100 * AVG(delivery_status = 'Failed'), 1)             AS failed_pct,
       ROUND(100 * AVG(delivery_status = 'Returned'), 1)           AS returned_pct,
       ROUND(100 * AVG(delivery_status = 'In Transit'), 1)         AS in_transit_pct,
       SUM(on_time_evaluable)                                      AS on_time_evaluable,
       ROUND(100 * (1 - AVG(is_late)), 1)                          AS on_time_pct,      -- AVG ignores NULL = not evaluable
       ROUND(AVG(CASE WHEN is_late = 1 THEN days_late END), 1)     AS avg_days_late_when_late,
       ROUND(100 * AVG(damage_flag), 1)                            AS damage_pct,
       ROUND(SUM(claim_amount), 2)                                 AS total_claims_php,
       ROUND(AVG(delivery_cost), 2)                                AS avg_delivery_cost_php
FROM deliveries_clean;

/* Q2. On-time performance by carrier --------------------------------------
   Fix vs. original: the original divided by ALL delivered rows in one
   column and by non-NULL comparisons in another, so on_time / orders did
   not equal on_time_pct whenever a promised date was missing.
   Here every column uses the same denominator (evaluable rows).        */
SELECT carrier_name,
       SUM(on_time_evaluable)                                       AS evaluable_deliveries,
       SUM(is_late = 0)                                             AS on_time,
       SUM(is_late = 1)                                             AS late,
       ROUND(100 * SUM(is_late = 0) / NULLIF(SUM(on_time_evaluable), 0), 1) AS on_time_pct,
       ROUND(AVG(CASE WHEN is_late = 1 THEN days_late END), 1)      AS avg_days_late_when_late
FROM deliveries_clean
GROUP BY carrier_name
ORDER BY on_time_pct;

/* Q3. How late? Severity buckets by carrier -------------------------------- */
SELECT carrier_name,
       SUM(days_late = 1)               AS late_1_day,
       SUM(days_late BETWEEN 2 AND 3)   AS late_2_3_days,
       SUM(days_late >= 4)              AS late_4plus_days,
       SUM(is_late = 1)                 AS late_total
FROM deliveries_clean
GROUP BY carrier_name
ORDER BY late_total DESC;

/* Q4. Why are deliveries late? (late deliveries ONLY) -----------------------
   Fix vs. original: the original counted delay_reason on every row that
   had one, including on-time, failed and returned deliveries, and called
   it "% of delays". Here the base is late deliveries, and late rows with
   no reason are shown as 'Not recorded' (itself a process finding).     */
SELECT COALESCE(delay_reason, 'Not recorded')                           AS delay_reason,
       COUNT(*)                                                         AS late_deliveries,
       ROUND(100 * COUNT(*) / SUM(COUNT(*)) OVER (), 1)                 AS pct_of_late,
       ROUND(AVG(days_late), 1)                                         AS avg_days_late
FROM deliveries_clean
WHERE is_late = 1
GROUP BY COALESCE(delay_reason, 'Not recorded')
ORDER BY late_deliveries DESC;

/* Q5. Root cause: delay reason by carrier ------------------------------------
   Shows whether a carrier's lateness comes from something it controls
   (e.g. capacity, sorting) or from external causes (e.g. weather).
   pct_of_carrier_late = share of THAT carrier's late deliveries.       */
SELECT carrier_name,
       COALESCE(delay_reason, 'Not recorded')                           AS delay_reason,
       COUNT(*)                                                         AS late_deliveries,
       ROUND(100 * COUNT(*) / SUM(COUNT(*)) OVER (PARTITION BY carrier_name), 1) AS pct_of_carrier_late
FROM deliveries_clean
WHERE is_late = 1
GROUP BY carrier_name, COALESCE(delay_reason, 'Not recorded')
ORDER BY carrier_name, late_deliveries DESC;

/* Q6. Data-capture check: delay reasons on deliveries that were NOT late ---
   A reason on an on-time delivery means the field is used inconsistently.
   Report this as a limitation / process recommendation.                */
SELECT CASE WHEN is_late = 1 THEN 'Late'
            WHEN is_late = 0 THEN 'On time'
            ELSE 'Not evaluable' END                AS timing,
       SUM(delay_reason IS NOT NULL)               AS with_reason,
       SUM(delay_reason IS NULL)                   AS without_reason
FROM deliveries_clean
GROUP BY timing;

/* Q7. Failed and returned deliveries, and re-delivery attempts by carrier -- */
SELECT carrier_name,
       COUNT(*)                                                AS deliveries,
       ROUND(100 * AVG(delivery_status = 'Failed'), 1)         AS failed_pct,
       ROUND(100 * AVG(delivery_status = 'Returned'), 1)       AS returned_pct,
       ROUND(AVG(attempts), 2)                                 AS avg_attempts,
       ROUND(100 * AVG(attempts > 1), 1)                       AS multi_attempt_pct
FROM deliveries_clean
GROUP BY carrier_name
ORDER BY failed_pct + returned_pct DESC;

/* Q8. Damage and claims by carrier ------------------------------------------ */
SELECT carrier_name,
       COUNT(*)                                                AS deliveries,
       SUM(damage_flag)                                        AS damaged,
       ROUND(100 * AVG(damage_flag), 1)                        AS damage_pct,
       SUM(claim_flag)                                         AS claims,
       ROUND(SUM(claim_amount), 2)                             AS total_claims_php,
       ROUND(AVG(claim_amount), 2)                             AS avg_claim_php,
       ROUND(100 * SUM(claim_amount) / NULLIF(SUM(delivery_cost), 0), 1) AS claims_pct_of_delivery_cost
FROM deliveries_clean
GROUP BY carrier_name
ORDER BY damage_pct DESC;

/* Q9. Damage type: frequency and cost ----------------------------------------- */
SELECT damage_type,
       COUNT(*)                                                AS damaged_deliveries,
       ROUND(100 * COUNT(*) / SUM(COUNT(*)) OVER (), 1)        AS pct_of_damage,
       SUM(claim_flag)                                         AS claims,
       ROUND(SUM(claim_amount), 2)                             AS total_claims_php,
       ROUND(AVG(claim_amount), 2)                             AS avg_claim_php
FROM deliveries_clean
WHERE damage_flag = 1
GROUP BY damage_type
ORDER BY total_claims_php DESC;

/* Q10. Largest claims (outlier check before quoting averages) ----------------- */
SELECT delivery_id, carrier_name, damage_type, claim_amount
FROM deliveries_clean
WHERE claim_amount IS NOT NULL
ORDER BY claim_amount DESC
LIMIT 10;

/* Q11. Monthly trend: is performance getting better or worse? ----------------- */
SELECT DATE_FORMAT(shipout_date, '%Y-%m')                     AS ship_month,
       COUNT(*)                                               AS deliveries,
       ROUND(100 * (1 - AVG(is_late)), 1)                     AS on_time_pct,
       ROUND(100 * AVG(damage_flag), 1)                       AS damage_pct,
       ROUND(100 * AVG(delivery_status IN ('Failed','Returned')), 1) AS failed_or_returned_pct
FROM deliveries_clean
WHERE shipout_date IS NOT NULL
GROUP BY ship_month
ORDER BY ship_month;

/* Q12. Cost efficiency by carrier and service level ---------------------------
   Uses the carriers table (joined on the standardized name, because
   deliveries has no carrier_id). Cost per successful delivery spreads
   the cost of failed/returned trips over the deliveries that worked.   */
SELECT d.carrier_name,
       c.service_level,
       c.base_fee_php,
       ROUND(AVG(d.delivery_cost), 2)                                           AS avg_cost_php,
       ROUND(SUM(d.delivery_cost) / NULLIF(SUM(d.delivery_status = 'Delivered'), 0), 2) AS cost_per_successful_delivery_php,
       ROUND(100 * (1 - AVG(d.is_late)), 1)                                     AS on_time_pct,
       ROUND(100 * AVG(d.damage_flag), 1)                                       AS damage_pct
FROM deliveries_clean d
LEFT JOIN carriers_clean c ON c.carrier_name = d.carrier_name
GROUP BY d.carrier_name, c.service_level, c.base_fee_php
ORDER BY cost_per_successful_delivery_php DESC;

/* Q13. Sensitivity check: do the cleaning assumptions change the story? -------
   Re-computes damage % without the imputed rows (03, STEP 12).
   If the ranking of carriers is the same, say so in the README.       */
SELECT carrier_name,
       ROUND(100 * AVG(damage_flag), 1)                                   AS damage_pct_all_rows,
       ROUND(100 * AVG(CASE WHEN damage_imputed_flag = 0 THEN damage_flag END), 1) AS damage_pct_original_rows_only
FROM deliveries_clean
GROUP BY carrier_name
ORDER BY damage_pct_all_rows DESC;
