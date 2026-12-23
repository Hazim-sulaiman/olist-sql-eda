"""Build the Olist DuckDB database and run every SQL EDA file.

Usage (from the repository root):
    python scripts/build_database.py

Steps:
1. Download the 8 source CSVs into data/raw/ if they are not present
   (HuggingFace mirror of the Kaggle Olist dataset, CC BY-NC-SA 4.0).
2. Create olist.duckdb from sql/00_schema.sql and load the CSVs.
3. Run sql/01..06 in order. Each query is preceded by a `-- @result: name`
   marker; its output is exported to results/<name>.csv.
4. Print the headline numbers used in README.md / reports/findings.md.
"""
from __future__ import annotations

import re
import sys
import urllib.request
from pathlib import Path

import duckdb

ROOT = Path(__file__).resolve().parent.parent
RAW = ROOT / "data" / "raw"
RESULTS = ROOT / "results"
SQL_DIR = ROOT / "sql"
DB_PATH = ROOT / "olist.duckdb"

MIRROR = "https://huggingface.co/datasets/aviahYadler/Olist_Ecommerce_Dataset/resolve/main/"
# Load order respects foreign keys: dimensions before facts.
FILES = {
    "customers": "olist_customers_dataset.csv",
    "products": "olist_products_dataset.csv",
    "sellers": "olist_sellers_dataset.csv",
    "category_translation": "product_category_name_translation.csv",
    "orders": "olist_orders_dataset.csv",
    "order_items": "olist_order_items_dataset.csv",
    "order_payments": "olist_order_payments_dataset.csv",
    "order_reviews": "olist_order_reviews_dataset.csv",
}
EXPECTED_ROWS = {
    "customers": 99_441, "orders": 99_441, "order_items": 112_650,
    "order_payments": 103_886, "order_reviews": 99_224,
    "products": 32_951, "sellers": 3_095, "category_translation": 71,
}


def download_missing() -> None:
    RAW.mkdir(parents=True, exist_ok=True)
    for filename in FILES.values():
        dest = RAW / filename
        if dest.exists() and dest.stat().st_size > 0:
            continue
        print(f"Downloading {filename} ...")
        urllib.request.urlretrieve(MIRROR + filename, dest)


def split_queries(sql_text: str) -> list[tuple[str, str]]:
    """Split a .sql file into (result_name, query) pairs via @result markers."""
    parts = re.split(r"--\s*@result:\s*(\w+)", sql_text)
    # parts = [preamble, name1, body1, name2, body2, ...]
    queries = []
    for name, body in zip(parts[1::2], parts[2::2]):
        # Strip comment lines, keep the single SELECT statement.
        lines = [ln for ln in body.splitlines() if not ln.strip().startswith("--")]
        statement = "\n".join(lines).strip().rstrip(";")
        if statement:
            queries.append((name, statement))
    return queries


def main() -> int:
    download_missing()
    RESULTS.mkdir(exist_ok=True)
    if DB_PATH.exists():
        DB_PATH.unlink()
    con = duckdb.connect(str(DB_PATH))

    con.execute((SQL_DIR / "00_schema.sql").read_text())
    for table, filename in FILES.items():
        path = (RAW / filename).as_posix()
        con.execute(f"COPY {table} FROM '{path}' (HEADER, DELIMITER ',')")
        rows = con.execute(f"SELECT COUNT(*) FROM {table}").fetchone()[0]
        expected = EXPECTED_ROWS[table]
        status = "OK" if rows == expected else f"MISMATCH (expected {expected:,})"
        print(f"Loaded {table:<22} {rows:>8,} rows  {status}")
        if rows != expected:
            return 1

    for sql_file in sorted(SQL_DIR.glob("0[1-6]_*.sql")):
        for name, query in split_queries(sql_file.read_text()):
            df = con.execute(query).fetchdf()
            df.to_csv(RESULTS / f"{name}.csv", index=False)
            print(f"{sql_file.name} :: {name:<32} {len(df):>4} rows -> results/{name}.csv")

    print("\n=== Headline numbers ===")
    headline = con.execute("""
        SELECT COUNT(DISTINCT o.order_id),
               ROUND(SUM(i.price), 2),
               ROUND(SUM(i.price) / COUNT(DISTINCT o.order_id), 2)
        FROM orders o JOIN order_items i USING (order_id)
        WHERE o.order_status NOT IN ('canceled', 'unavailable')
    """).fetchone()
    print(f"Orders with items: {headline[0]:,} | Revenue: R$ {headline[1]:,.2f} "
          f"| AOV: R$ {headline[2]:,.2f}")
    con.close()
    return 0


if __name__ == "__main__":
    sys.exit(main())
