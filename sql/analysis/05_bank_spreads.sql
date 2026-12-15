-- 5. How wide is the gap between what the big banks charge and what they pay? Yearly averages of weekly spreads.
-- Prime minus policy rate, and the posted 5-year mortgage minus the posted 5-year GIC (a rough margin on
-- 5-year money), with the change from the year before (LAG) and the widest years ranked (RANK).
WITH weekly AS (
    SELECT r.obs_date,
           MAX(CASE WHEN r.product = 'prime'       THEN r.rate END) AS prime,
           MAX(CASE WHEN r.product = 'mortgage_5y' THEN r.rate END) AS mortgage_5y,
           MAX(CASE WHEN r.product = 'gic_5y'      THEN r.rate END) AS gic_5y
    FROM rates AS r
    WHERE r.rate_type = 'posted' AND r.obs_date >= '2009-05-01'
    GROUP BY r.obs_date
),
with_policy AS (
    SELECT w.*,
           (SELECT p.rate FROM rates p WHERE p.product = 'policy_rate' AND p.obs_date <= w.obs_date
            ORDER BY p.obs_date DESC LIMIT 1) AS policy_rate
    FROM weekly AS w
),
yearly AS (
    SELECT CAST(strftime('%Y', obs_date) AS INTEGER) AS year,
           AVG(policy_rate)                           AS policy_rate,
           AVG(prime - policy_rate)                   AS prime_spread,
           AVG(mortgage_5y - gic_5y)                  AS mortgage_gic_spread
    FROM with_policy
    GROUP BY year
)
SELECT year,
       ROUND(policy_rate, 2)                                                   AS avg_policy_rate,
       ROUND(prime_spread, 2)                                                  AS prime_minus_policy,
       ROUND(mortgage_gic_spread, 2)                                           AS mortgage_5y_minus_gic_5y,
       ROUND(mortgage_gic_spread - LAG(mortgage_gic_spread) OVER (ORDER BY year), 2) AS change_from_last_year,
       RANK() OVER (ORDER BY mortgage_gic_spread DESC)                         AS widest_spread_rank
FROM yearly
ORDER BY year;
