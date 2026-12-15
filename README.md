# Do Canada's Big Banks Pass Rate Changes On to Borrowers and Savers? (SQL)

A SQL project on official Bank of Canada data: when the Bank of Canada raises or cuts its policy rate, how quickly and how fully do Canada's six largest banks change the rates they charge borrowers and pay savers?

![Borrowers vs savers](results/borrowers_vs_savers.png)

**Interactive Tableau dashboard:** [Canada Bank Rate Pass-Through on Tableau Public](https://public.tableau.com/app/profile/samaneh.kohandani/viz/CanadaBankRatePass-Through/DoCanadasbigbankspassBankofCanadaratechangesontoborrowersandsavers)

## Key findings
Data from April 2009 to December 2026 (34 policy rate changes in 7 cycles; the 2026 hiking cycle is still under way and left out of the cycle comparisons).

1. **Prime follows the Bank of Canada almost one for one, with one lasting exception.** In every cycle the banks moved prime by 100% of the policy change, except during the 2015 cuts, when they passed on only 60% (15 of each 25 basis points). That gap never closed: prime sat **2.00** points above the policy rate from 2009 to 2014 and has sat **2.20** points above it ever since.
2. **Posted savings rates did not move at all.** Through the 2022–23 hikes the policy rate rose 4.75 points, but the typical posted rate on a savings account (balances over $100,000) stayed at **0.01%**, where it has been since May 2020. Savers had to lock money in a GIC to benefit: the posted 1-year GIC captured **91%** of those hikes.
3. **Borrowing rates rose faster than they fell ("rockets and feathers").** Across the three most recent pairs of cycles, the posted 3-year mortgage moved by **75%** of the policy change in hiking cycles but only **19%** in cutting cycles, and the 5-year by **52%** versus **22%**.
4. **Almost nobody pays the posted mortgage rate.** New 5-year fixed uninsured borrowers paid **1.3 to 2.6 points** less than the posted rate. The discount was smallest in 2023 (**1.28**), when rates were rising fastest, and largest in 2021 (**2.61**).
5. **The banks' margin on 5-year money is widest when rates are lowest.** The posted 5-year mortgage minus the posted 5-year GIC peaked at **3.81** points in 2021 and was narrowest in 2022 (**2.86**), as GIC rates caught up first.

## Data
All data comes from the [Bank of Canada Valet API](https://www.bankofcanada.ca/valet/docs) (free, no key):

| Valet source | What it holds | Frequency |
|---|---|---|
| `V39079` | Target for the overnight rate (policy rate) | Business daily, from 2009 |
| Group `CHARTERED_BANK_INTEREST` | Most typical rates **posted** by the six major chartered banks: prime, 1/3/5-year mortgages, 1/3/5-year GICs, savings | Weekly (Wednesday) |
| Group `A4_RATES_MORTGAGES` | Rates **actually charged** on mortgages, new loans and outstanding balances, insured and uninsured, by term | Monthly, from 2013 |

The raw JSON is saved in `data/raw/` so the project runs offline; `python load_data.py --download` refreshes it.

**Data check.** The newest Valet observation of the policy rate can be provisional. On 14 December 2026 it showed a cut back to 2.50%, five days after a hike to 2.75% that the Bank of Canada confirmed. The loader treats any move that is reversed within five business days as a data error and keeps the earlier value.

## Database design
```mermaid
erDiagram
    series ||--o{ observations : "has"
    series {
        TEXT series_id PK
        TEXT product
        TEXT label
        TEXT category "policy, lending, deposit"
        TEXT rate_type "policy, posted, new_loans, outstanding"
        TEXT insured
        REAL term_years
        TEXT frequency
    }
    observations {
        TEXT series_id FK
        TEXT obs_date
        REAL rate
    }
```

Views built on top of the tables ([`sql/schema.sql`](sql/schema.sql)):
- `rates`: every observation joined to its series description
- `policy_changes`: every policy rate change, found with `LAG`
- `policy_cycles`: runs of moves in the same direction, numbered with a running `SUM` over a change flag
- `cycle_pass_through`: how much of each completed cycle reached each posted product

## Analysis queries
| File | Question | SQL techniques |
|---|---|---|
| [`01_data_overview.sql`](sql/analysis/01_data_overview.sql) | What does each series cover? | `GROUP BY`, view over a `JOIN` |
| [`02_prime_speed.sql`](sql/analysis/02_prime_speed.sql) | How fast and how fully does prime follow each decision? | CTEs, `LEAD`, correlated subqueries, date arithmetic |
| [`03_cycle_pass_through.sql`](sql/analysis/03_cycle_pass_through.sql) | How much of each cycle reached each product? | Pivot with conditional aggregation |
| [`04_borrowers_vs_savers.sql`](sql/analysis/04_borrowers_vs_savers.sql) | Do hikes pass through more than cuts? | CTEs, `RANK() OVER (PARTITION BY ...)` |
| [`05_bank_spreads.sql`](sql/analysis/05_bank_spreads.sql) | How wide are the banks' spreads each year? | Weekly pivot, `LAG`, `RANK` |
| [`06_posted_vs_actual.sql`](sql/analysis/06_posted_vs_actual.sql) | How far below the posted rate do borrowers pay? | Temporary table, `JOIN` on month |

Results of every query are saved as CSV files in [`results/`](results/). The two files behind the Tableau dashboard (weekly rates since 2009, and pass-through by cycle) are in [`tableau/`](tableau/).

## How to run
```bash
python load_data.py      # builds data/rates.db from data/raw (standard library only)
python run_analysis.py   # runs every query, saves results/*.csv and the chart (needs pandas, matplotlib)
```
You can also open `data/rates.db` in any SQLite tool, such as DB Browser for SQLite, and run the files in `sql/analysis/` directly.

## Limitations
- **Posted rates are list prices.** They are the most typical rate posted by the six big banks. Many customers get discounts (query 6 measures this for mortgages) or promotional savings rates that this data does not cover.
- **Fixed mortgage rates follow bond yields**, which move ahead of the Bank of Canada. That is why the 2010 hikes show negative pass-through to fixed mortgages: bond yields fell while the policy rate rose.
- **Weekly snapshots.** Posted rates are Wednesday snapshots, so query 2 measures speed to the first snapshot that shows a change, not to the exact day.
- **Few cycles.** Six completed cycles is a small sample, so the averages describe this period rather than a fixed rule.

## Related project
[How do Canada's Big Six banks react to Bank of Canada rate decisions?](https://github.com/Samanekohandani/canadian-banks-interest-rates): the same rate decisions, seen through the banks' share prices (Python event study).

## Author
Samaneh Kohandani · [GitHub](https://github.com/Samanekohandani) · [LinkedIn](https://www.linkedin.com/in/samanehkohandani)
