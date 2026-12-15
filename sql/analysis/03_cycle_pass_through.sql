-- 3. Over each whole rate cycle, how much of the Bank of Canada's move reached borrowers and savers?
-- The cycle_pass_through view (sql/schema.sql) does the measuring, and this query lays it out one row per product
-- with a column per cycle (conditional aggregation, a pivot in plain SQL).
SELECT category,
       product,
       MAX(CASE WHEN cycle_id = 1 THEN pass_through_pct END) AS "2010 hikes",
       MAX(CASE WHEN cycle_id = 2 THEN pass_through_pct END) AS "2015 cuts",
       MAX(CASE WHEN cycle_id = 3 THEN pass_through_pct END) AS "2017-18 hikes",
       MAX(CASE WHEN cycle_id = 4 THEN pass_through_pct END) AS "2020 cuts",
       MAX(CASE WHEN cycle_id = 5 THEN pass_through_pct END) AS "2022-23 hikes",
       MAX(CASE WHEN cycle_id = 6 THEN pass_through_pct END) AS "2024-25 cuts"
FROM cycle_pass_through
GROUP BY category, product
ORDER BY category DESC, product;
