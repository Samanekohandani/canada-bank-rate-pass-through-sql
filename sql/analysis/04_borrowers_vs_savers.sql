-- 4. "Rockets and feathers": do banks pass on hikes to borrowers faster than to savers, and cuts the other way?
-- Average cycle pass-through by product for hikes and for cuts (2017 onward, the three most recent full pairs
-- of cycles), and a rank of how well each product tracked the policy rate (window function over the result).
WITH recent AS (
    SELECT * FROM cycle_pass_through WHERE first_move >= '2017-01-01'
),
by_product AS (
    SELECT category,
           product,
           AVG(CASE WHEN direction = 'Hike' THEN pass_through_pct END) AS avg_after_hikes_pct,
           AVG(CASE WHEN direction = 'Cut'  THEN pass_through_pct END) AS avg_after_cuts_pct
    FROM recent
    GROUP BY category, product
)
SELECT category,
       product,
       ROUND(avg_after_hikes_pct)                          AS avg_after_hikes_pct,
       ROUND(avg_after_cuts_pct)                           AS avg_after_cuts_pct,
       ROUND(avg_after_hikes_pct - avg_after_cuts_pct)     AS hikes_minus_cuts_pp,
       RANK() OVER (PARTITION BY category
                    ORDER BY (avg_after_hikes_pct + avg_after_cuts_pct) DESC) AS tracking_rank_in_category
FROM by_product
ORDER BY category DESC, tracking_rank_in_category;
