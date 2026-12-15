"""Load Bank of Canada rate data into a SQLite database (data/rates.db).

Usage:
    python load_data.py             # build the database from the JSON files in data/raw
    python load_data.py --download  # first download fresh data from the Bank of Canada Valet API

Python's standard library is enough for the load step; --download also needs `requests`.
"""
import json
import sqlite3
import sys
from pathlib import Path

ROOT = Path(__file__).parent
RAW = ROOT / "data" / "raw"
DB = ROOT / "data" / "rates.db"
VALET = "https://www.bankofcanada.ca/valet/observations"

SOURCES = {
    "policy_rate.json": f"{VALET}/V39079/json",
    "chartered_bank_interest.json": f"{VALET}/group/CHARTERED_BANK_INTEREST/json",
    "a4_rates_mortgages.json": f"{VALET}/group/A4_RATES_MORTGAGES/json",
}

# series_id: (product, category, rate_type, insured, term_years, frequency)
SERIES = {
    "V39079": ("policy_rate", "policy", "policy", None, None, "daily"),
    # Posted rates: the most typical rate posted by the six major chartered banks, every Wednesday
    "V80691311": ("prime", "lending", "posted", None, None, "weekly"),
    "V80691333": ("mortgage_1y", "lending", "posted", None, 1, "weekly"),
    "V80691334": ("mortgage_3y", "lending", "posted", None, 3, "weekly"),
    "V80691335": ("mortgage_5y", "lending", "posted", None, 5, "weekly"),
    "V80691339": ("gic_1y", "deposit", "posted", None, 1, "weekly"),
    "V80691340": ("gic_3y", "deposit", "posted", None, 3, "weekly"),
    "V80691341": ("gic_5y", "deposit", "posted", None, 5, "weekly"),
    "V80691336": ("personal_deposit_5y", "deposit", "posted", None, 5, "weekly"),
    "V80691337": ("savings_daily_100k", "deposit", "posted", None, None, "weekly"),
    "V80691338": ("savings_non_chequable", "deposit", "posted", None, None, "weekly"),
}

# Rates actually charged on mortgages (month-end), new loans ("funds advanced") and outstanding balances
MORTGAGE_TERMS = [("total", None), ("variable", None), ("fixed_under_1y", 0.5), ("fixed_1_to_3y", 1),
                  ("fixed_3_to_5y", 3), ("fixed_5y_plus", 5)]
first = 122667775
for rate_type in ["new_loans", "outstanding"]:
    for insured in ["insured", "uninsured"]:
        for name, term in MORTGAGE_TERMS:
            SERIES[f"V{first}"] = (f"mortgage_{name}", "lending", rate_type, insured, term, "monthly")
            first += 1


def download():
    import requests
    RAW.mkdir(parents=True, exist_ok=True)
    for filename, url in SOURCES.items():
        response = requests.get(url, timeout=60)
        response.raise_for_status()
        (RAW / filename).write_text(response.text, encoding="utf-8")
        print(f"Downloaded {filename}")


def read_observations():
    labels, rows = {}, []
    for filename in SOURCES:
        payload = json.loads((RAW / filename).read_text(encoding="utf-8"))
        labels.update({sid: detail["label"] for sid, detail in payload["seriesDetail"].items()})
        for obs in payload["observations"]:
            for sid, cell in obs.items():
                if sid in SERIES and isinstance(cell, dict) and cell.get("v") not in (None, ""):
                    rows.append((sid, obs["d"], float(cell["v"])))
    return labels, rows


def fix_policy_reversals(rows):
    # The Bank of Canada has never undone a rate move within a week. A change that reverses a move made in
    # the previous five business days is a provisional data error (seen in December 2026): keep the earlier value.
    policy = sorted((r for r in rows if r[0] == "V39079"), key=lambda r: r[1])
    others = [r for r in rows if r[0] != "V39079"]
    values = [r[2] for r in policy]
    last_change = None
    for k in range(1, len(values)):
        if values[k] != values[k - 1]:
            if last_change is not None and k - last_change <= 5 and values[k] == values[last_change - 1]:
                print(f"Corrected policy rate on {policy[k][1]}: {values[k]} looks like a data error, kept {values[k - 1]}")
                values[k] = values[k - 1]
            else:
                last_change = k
    return others + [(sid, d, v) for (sid, d, _), v in zip(policy, values)]


def build():
    labels, rows = read_observations()
    rows = fix_policy_reversals(rows)
    DB.parent.mkdir(parents=True, exist_ok=True)
    with sqlite3.connect(DB) as conn:
        conn.executescript((ROOT / "sql" / "schema.sql").read_text(encoding="utf-8"))
        conn.executemany("INSERT INTO series VALUES (?, ?, ?, ?, ?, ?, ?, ?)",
                         [(sid, p, labels.get(sid, p), c, t, i, y, f) for sid, (p, c, t, i, y, f) in SERIES.items()])
        conn.executemany("INSERT INTO observations VALUES (?, ?, ?)", rows)
        counts = conn.execute("SELECT frequency, COUNT(*) FROM rates GROUP BY frequency").fetchall()
    print(f"Built {DB.relative_to(ROOT)}: {len(SERIES)} series, {len(rows):,} observations {dict(counts)}")


if __name__ == "__main__":
    if "--download" in sys.argv:
        download()
    build()
