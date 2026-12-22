#!/usr/bin/env python3
"""Automated repository integrity checks for CI (GitHub Actions)."""
from __future__ import annotations

import csv
import json
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
DATA_DIR = ROOT / "data"

EXPECTED_CSVS = {
    "dim_customer.csv": ("customer_id", 60),
    "dim_product.csv": ("product_id", 24),
    "dim_sales_rep.csv": ("sales_rep_id", 16),
    "dim_security_access.csv": ("user_email", 7),
    "fact_orders.csv": ("order_id", 1200),
    "fact_invoices.csv": ("invoice_id", 1000),
    "fact_payments.csv": ("payment_id", 700),
    "fact_sla_events.csv": ("sla_event_id", 1200),
}


def fail(msg: str) -> None:
    print(f"ERROR: {msg}", file=sys.stderr)
    sys.exit(1)


def read_csv(name: str) -> list[dict[str, str]]:
    path = DATA_DIR / name
    if not path.is_file():
        fail(f"Missing CSV: {path}")
    with path.open(encoding="utf-8", newline="") as f:
        rows = list(csv.DictReader(f))
    if not rows:
        fail(f"Empty CSV: {name}")
    return rows


def main() -> None:
    # 1. Validate JSON files
    for json_path in [
        ROOT / "powerbi" / "theme" / "corporate_executive_theme.json",
        DATA_DIR / "dataset_summary.json",
    ]:
        if not json_path.is_file():
            fail(f"Missing JSON: {json_path}")
        with json_path.open(encoding="utf-8") as f:
            json.load(f)
        print(f"OK JSON: {json_path.relative_to(ROOT)}")

    # 2. Validate CSV presence & minimum row counts
    tables: dict[str, list[dict[str, str]]] = {}
    for fname, (pk, min_rows) in EXPECTED_CSVS.items():
        rows = read_csv(fname)
        if pk not in rows[0]:
            fail(f"{fname} missing primary key column '{pk}'")
        if len(rows) < min_rows:
            fail(f"{fname} has {len(rows)} rows, expected >= {min_rows}")
        tables[fname] = rows
        print(f"OK CSV: {fname} ({len(rows)} rows)")

    # 3. Referential & financial integrity checks
    order_ids = {r["order_id"] for r in tables["fact_orders.csv"]}
    cust_ids = {r["customer_id"] for r in tables["dim_customer.csv"]}
    prod_ids = {r["product_id"] for r in tables["dim_product.csv"]}
    rep_ids = {r["sales_rep_id"] for r in tables["dim_sales_rep.csv"]}
    inv_ids = {r["invoice_id"] for r in tables["fact_invoices.csv"]}

    for o in tables["fact_orders.csv"]:
        if o["customer_id"] not in cust_ids or o["product_id"] not in prod_ids or o["sales_rep_id"] not in rep_ids:
            fail(f"Broken dimension FK on order {o['order_id']}")
        if float(o["net_order_amount_usd"]) <= 0:
            fail(f"Non-positive net amount on order {o['order_id']}")

    for inv in tables["fact_invoices.csv"]:
        if inv["order_id"] not in order_ids:
            fail(f"Orphaned invoice {inv['invoice_id']} -> {inv['order_id']}")
        if inv["is_duplicate_flag"] == "0":
            expected_out = round(max(0.0, float(inv["invoice_amount_usd"]) - float(inv["paid_amount_usd"])), 2)
            actual_out = round(float(inv["outstanding_usd"]), 2)
            if abs(expected_out - actual_out) > 0.02:
                fail(f"AR balance mismatch on {inv['invoice_id']}: {actual_out} != {expected_out}")

    for pay in tables["fact_payments.csv"]:
        if pay["invoice_id"] not in inv_ids:
            fail(f"Orphaned payment {pay['payment_id']} -> {pay['invoice_id']}")

    # 4. Ensure SQL scripts & docs exist and are non-empty
    sql_files = sorted((ROOT / "sql").glob("*.sql"))
    if len(sql_files) < 7:
        fail(f"Expected >= 7 SQL scripts, found {len(sql_files)}")
    for sf in sql_files:
        if sf.stat().st_size < 500:
            fail(f"SQL script suspiciously small: {sf.name}")
    print(f"OK SQL: {len(sql_files)} scripts validated")

    # 5. Validate SVGs are well-formed XML
    import xml.etree.ElementTree as ET
    for svg in sorted((ROOT / "docs" / "images").glob("*.svg")):
        ET.parse(svg)
        print(f"OK SVG: {svg.relative_to(ROOT)}")

    print("All repository integrity checks PASSED.")


if __name__ == "__main__":
    main()
