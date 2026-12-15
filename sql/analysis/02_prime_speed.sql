-- 2. How fast and how fully do the big banks move their prime rate after each Bank of Canada decision?
-- Posted rates are Wednesday snapshots, so "days" are measured to the first weekly snapshot that shows the move.
WITH prime AS (
    SELECT obs_date, rate FROM rates WHERE product = 'prime'
),
decisions AS (
    SELECT p.*,
           LEAD(effective_date) OVER (ORDER BY effective_date) AS next_decision
    FROM policy_changes AS p
),
before_after AS (
    SELECT d.effective_date,
           d.direction,
           d.change_bps,
           (SELECT rate FROM prime WHERE obs_date < d.effective_date ORDER BY obs_date DESC LIMIT 1)   AS prime_before,
           (SELECT rate FROM prime
            WHERE obs_date >= d.effective_date
              AND (d.next_decision IS NULL OR obs_date < d.next_decision)
            ORDER BY obs_date DESC LIMIT 1)                                                         AS prime_before_next_decision,
           (SELECT MIN(obs_date) FROM prime
            WHERE obs_date >= d.effective_date
              AND (d.next_decision IS NULL OR obs_date < d.next_decision)
              AND rate <> (SELECT rate FROM prime WHERE obs_date < d.effective_date ORDER BY obs_date DESC LIMIT 1)
           )                                                                                         AS first_snapshot_with_move
    FROM decisions AS d
)
SELECT effective_date,
       direction,
       change_bps,
       prime_before,
       prime_before_next_decision                                                   AS prime_after,
       ROUND((prime_before_next_decision - prime_before) * 100)                     AS prime_change_bps,
       ROUND(100.0 * (prime_before_next_decision - prime_before) * 100 / change_bps) AS pass_through_pct,
       CAST(julianday(first_snapshot_with_move) - julianday(effective_date) AS INTEGER) AS days_to_first_snapshot
FROM before_after
ORDER BY effective_date;
