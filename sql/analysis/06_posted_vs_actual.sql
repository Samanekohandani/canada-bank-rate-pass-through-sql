-- 6. Posted rates versus what borrowers actually pay on new 5-year fixed mortgages.
-- A temporary table holds the monthly average of the weekly posted rate, which is then joined to the month-end
-- rates charged on new uninsured and insured 5-year-plus fixed mortgages (data from 2013).
DROP TABLE IF EXISTS temp.posted_monthly;
CREATE TEMP TABLE posted_monthly AS
SELECT strftime('%Y-%m', obs_date) AS month,
       AVG(rate)                    AS posted_mortgage_5y
FROM rates
WHERE product = 'mortgage_5y' AND rate_type = 'posted'
GROUP BY month;
WITH actual AS (
    SELECT strftime('%Y-%m', obs_date) AS month,
           MAX(CASE WHEN insured = 'uninsured' THEN rate END) AS actual_uninsured,
           MAX(CASE WHEN insured = 'insured'   THEN rate END) AS actual_insured
    FROM rates
    WHERE product = 'mortgage_fixed_5y_plus' AND rate_type = 'new_loans'
    GROUP BY month
)
SELECT SUBSTR(a.month, 1, 4)                                       AS year,
       ROUND(AVG(p.posted_mortgage_5y), 2)                         AS posted_5y,
       ROUND(AVG(a.actual_uninsured), 2)                           AS actual_new_uninsured,
       ROUND(AVG(a.actual_insured), 2)                             AS actual_new_insured,
       ROUND(AVG(p.posted_mortgage_5y - a.actual_uninsured), 2)    AS discount_uninsured,
       ROUND(AVG(p.posted_mortgage_5y - a.actual_insured), 2)      AS discount_insured,
       COUNT(*)                                                    AS months
FROM actual AS a
JOIN posted_monthly AS p ON p.month = a.month
GROUP BY year
ORDER BY year;
