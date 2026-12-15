-- Schema for the Bank of Canada rate data (SQLite)
-- One row per data series, and one row per series per date.

DROP VIEW IF EXISTS rates;
DROP TABLE IF EXISTS observations;
DROP TABLE IF EXISTS series;

CREATE TABLE series (
    series_id   TEXT PRIMARY KEY,                 -- Bank of Canada Valet series code, e.g. V80691311
    product     TEXT NOT NULL,                    -- short name used in queries, e.g. 'prime', 'mortgage_5y'
    label       TEXT NOT NULL,                    -- Bank of Canada label
    category    TEXT NOT NULL CHECK (category IN ('policy', 'lending', 'deposit')),
    rate_type   TEXT NOT NULL CHECK (rate_type IN ('policy', 'posted', 'new_loans', 'outstanding')),
    insured     TEXT CHECK (insured IN ('insured', 'uninsured')),   -- mortgages only
    term_years  REAL,                             -- fixed term, NULL for variable or no term
    frequency   TEXT NOT NULL CHECK (frequency IN ('daily', 'weekly', 'monthly'))
);

CREATE TABLE observations (
    series_id TEXT NOT NULL REFERENCES series (series_id),
    obs_date  TEXT NOT NULL,                      -- ISO date, YYYY-MM-DD
    rate      REAL NOT NULL,                      -- percent
    PRIMARY KEY (series_id, obs_date)
);

CREATE INDEX idx_observations_date ON observations (obs_date);

-- Convenience view: every observation with its series description
CREATE VIEW rates AS
SELECT o.obs_date, s.product, s.category, s.rate_type, s.insured, s.term_years, s.frequency, o.rate, s.series_id
FROM observations AS o
JOIN series AS s ON s.series_id = o.series_id;

-- Every change in the policy rate, found by comparing each day with the day before (LAG)
DROP VIEW IF EXISTS policy_changes;
CREATE VIEW policy_changes AS
WITH daily AS (
    SELECT obs_date,
           rate,
           LAG(rate) OVER (ORDER BY obs_date) AS previous_rate
    FROM rates
    WHERE product = 'policy_rate'
)
SELECT obs_date                                   AS effective_date,
       previous_rate                              AS old_rate,
       rate                                       AS new_rate,
       ROUND((rate - previous_rate) * 100)        AS change_bps,
       CASE WHEN rate > previous_rate THEN 'Hike' ELSE 'Cut' END AS direction
FROM daily
WHERE previous_rate IS NOT NULL AND rate <> previous_rate;

-- Rate cycles: a run of moves in the same direction. A new cycle starts when the direction flips.
DROP VIEW IF EXISTS policy_cycles;
CREATE VIEW policy_cycles AS
WITH flagged AS (
    SELECT *,
           CASE WHEN direction = LAG(direction) OVER (ORDER BY effective_date) THEN 0 ELSE 1 END AS new_cycle
    FROM policy_changes
),
numbered AS (
    SELECT *, SUM(new_cycle) OVER (ORDER BY effective_date) AS cycle_id
    FROM flagged
)
SELECT cycle_id,
       direction,
       MIN(effective_date)  AS first_move,
       MAX(effective_date)  AS last_move,
       COUNT(*)             AS moves,
       SUM(change_bps)      AS total_change_bps
FROM numbered
GROUP BY cycle_id, direction;

-- Pass-through of each completed rate cycle to every posted product (used by analysis queries 3 and 4).
-- Pass-through = change in the product's rate / change in the policy rate, from the last snapshot before the
-- cycle's first move to the last snapshot 13 weeks after its final move (or before the next cycle, if sooner).
DROP VIEW IF EXISTS cycle_pass_through;
CREATE VIEW cycle_pass_through AS
WITH cycles AS (
    SELECT c.*,
           LEAD(first_move) OVER (ORDER BY cycle_id) AS next_cycle_start,
           date(last_move, '+91 days')               AS window_end_limit
    FROM policy_cycles AS c
),
windows AS (
    SELECT cycle_id, direction, first_move, last_move, total_change_bps,
           CASE WHEN next_cycle_start IS NOT NULL AND next_cycle_start < window_end_limit
                THEN date(next_cycle_start, '-1 day') ELSE window_end_limit END AS window_end
    FROM cycles
    WHERE last_move <= date('now', '-91 days')          -- leave out a cycle that is still under way
),
products AS (
    SELECT DISTINCT product, category FROM rates WHERE rate_type = 'posted'
),
measured AS (
    SELECT w.cycle_id, w.direction, w.first_move, w.window_end, w.total_change_bps, p.product, p.category,
           (SELECT rate FROM rates r WHERE r.product = p.product AND r.rate_type = 'posted'
              AND r.obs_date < w.first_move ORDER BY r.obs_date DESC LIMIT 1) AS rate_start,
           (SELECT rate FROM rates r WHERE r.product = p.product AND r.rate_type = 'posted'
              AND r.obs_date <= w.window_end ORDER BY r.obs_date DESC LIMIT 1) AS rate_end
    FROM windows AS w
    CROSS JOIN products AS p
)
SELECT cycle_id,
       direction,
       first_move,
       window_end,
       total_change_bps                                                    AS policy_change_bps,
       category,
       product,
       rate_start,
       rate_end,
       ROUND((rate_end - rate_start) * 100)                                AS product_change_bps,
       ROUND(100.0 * (rate_end - rate_start) * 100 / total_change_bps)     AS pass_through_pct
FROM measured
;
