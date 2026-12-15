"""Run every query in sql/analysis against data/rates.db, print the results and save them to results/*.csv.

Usage:  python run_analysis.py      (run python load_data.py first)
Needs pandas; the chart also needs matplotlib.
"""
import re
import sqlite3
from pathlib import Path

import pandas as pd

ROOT = Path(__file__).parent
DB = ROOT / "data" / "rates.db"
OUT = ROOT / "results"


def statements(sql_text):
    # Drop comments, then split on semicolons; the last statement is the SELECT whose result we keep
    return [s.strip() for s in re.sub(r"--[^\n]*", "", sql_text).split(";") if s.strip()]


def run_all():
    OUT.mkdir(exist_ok=True)
    pd.set_option("display.width", 200)
    with sqlite3.connect(DB) as conn:
        for path in sorted((ROOT / "sql" / "analysis").glob("*.sql")):
            *setup, query = statements(path.read_text(encoding="utf-8"))
            for statement in setup:
                conn.execute(statement)
            result = pd.read_sql(query, conn)
            result.to_csv(OUT / f"{path.stem}.csv", index=False)
            print(f"\n=== {path.name} ({len(result)} rows) ===")
            print(result.to_string(index=False))
        make_chart(conn)


def make_chart(conn):
    try:
        import matplotlib
        matplotlib.use("Agg")
        import matplotlib.pyplot as plt
    except ImportError:
        print("matplotlib not installed: skipped the chart")
        return
    query = """
        SELECT obs_date, product, rate FROM rates
        WHERE obs_date >= '2009-05-01'
          AND (product IN ('policy_rate') OR (rate_type = 'posted' AND product IN ('prime', 'gic_1y', 'savings_daily_100k')))
    """
    data = pd.read_sql(query, conn, parse_dates=["obs_date"]).pivot_table(index="obs_date", columns="product", values="rate")
    data = data.resample("W-WED").last().ffill()
    labels = {"prime": "Prime rate (posted)", "policy_rate": "Bank of Canada policy rate",
              "gic_1y": "1-year GIC (posted)", "savings_daily_100k": "Savings account, $100k+ (posted)"}
    colors = {"prime": "#c0392b", "policy_rate": "#222222", "gic_1y": "#2471a3", "savings_daily_100k": "#7f8c8d"}
    fig, ax = plt.subplots(figsize=(11, 5))
    for product in ["prime", "policy_rate", "gic_1y", "savings_daily_100k"]:
        ax.step(data.index, data[product], where="post", label=labels[product], color=colors[product],
                linewidth=2.2 if product == "policy_rate" else 1.6)
    ax.set_title("Borrowers vs savers: what the big banks post when the Bank of Canada moves", loc="left")
    ax.set_ylabel("Rate (%)")
    ax.grid(axis="y", alpha=0.3)
    ax.spines[["top", "right"]].set_visible(False)
    ax.legend(frameon=False, loc="upper left")
    fig.tight_layout()
    fig.savefig(OUT / "borrowers_vs_savers.png", dpi=150)
    print(f"\nSaved {OUT.name}/borrowers_vs_savers.png")


if __name__ == "__main__":
    run_all()
