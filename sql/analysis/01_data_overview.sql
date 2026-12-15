-- 1. What is in the database? Coverage of each series (GROUP BY + JOIN through the rates view)
SELECT category,
       rate_type,
       product,
       COALESCE(insured, '')         AS insured,
       frequency,
       MIN(obs_date)                 AS first_date,
       MAX(obs_date)                 AS last_date,
       COUNT(*)                      AS observations,
       ROUND(MIN(rate), 2)           AS min_rate,
       ROUND(MAX(rate), 2)           AS max_rate
FROM rates
GROUP BY category, rate_type, product, insured, frequency
ORDER BY category DESC, rate_type, product, insured;
