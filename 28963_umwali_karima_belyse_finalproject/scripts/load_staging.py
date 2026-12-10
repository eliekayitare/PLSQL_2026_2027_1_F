#!/usr/bin/env python
"""
WaterLossGuard - raw data loader (CSV -> Oracle staging table)

The AguaH CSV is a WIDE file: 1 row = 1 water meter, 84 monthly readings.
This script unpivots it into STG_AGUAH_RAW (1 row = 1 meter-month) exactly as
the raw values appear.  It performs NO cleaning: every validation and every
business decision is done later by the PL/SQL package WLG_ETL_PKG.

Usage (from the project root, in VS Code terminal):
    python scripts/load_staging.py --meters 3000 --batch BATCH_AGUAH_3000 --replace

Configuration (environment variables, with local defaults):
    WLG_DB_USER  (default WATERLOSS_GUARD)
    WLG_DB_PASS  (default WaterGuard#2026)
    WLG_DB_DSN   (default localhost:1521/XEPDB1)
"""

import argparse
import csv
import hashlib
import os
import random
import sys
from pathlib import Path

from db import oracledb

DB_USER = os.getenv("WLG_DB_USER", "WATERLOSS_GUARD")
DB_PASS = os.getenv("WLG_DB_PASS", "WaterGuard#2026")
DB_DSN = os.getenv("WLG_DB_DSN", "localhost:1521/XEPDB1")

MONTHS = {
    "ENE": 1, "FEB": 2, "MAR": 3, "ABR": 4, "MAY": 5, "JUN": 6,
    "JUL": 7, "AGO": 8, "SEP": 9, "OCT": 10, "NOV": 11, "DIC": 12,
}

INSERT_SQL = """
INSERT INTO stg_aguah_raw
       (batch_id, row_hash, use_code_raw, tariff_raw, meter_model_raw,
        reading_unit_raw, period_code_raw, reading_raw)
VALUES (:1, :2, :3, :4, :5, :6, :7, :8)
"""


def month_headers(header):
    """Return [(column_index, period_code), ...] for the 84 monthly columns."""
    cols = []
    for idx, name in enumerate(header[5:], start=5):
        parts = name.split("_")
        if len(parts) != 3 or parts[1] not in MONTHS:
            raise ValueError(f"Unexpected month column: {name}")
        year = 2000 + int(parts[2])
        cols.append((idx, f"{year:04d}-{MONTHS[parts[1]]:02d}"))
    if len(cols) != 84:
        raise ValueError(f"Expected 84 monthly columns, found {len(cols)}")
    return cols


def count_data_rows(path):
    with open(path, "r", encoding="utf-8", errors="replace", newline="") as f:
        return max(0, sum(1 for _ in f) - 1)


def main():
    here = Path(__file__).resolve().parent
    candidates = [
        here.parent / "sql" / "data" / "AguaH.csv",              # inside this folder
        here.parent.parent / "sql" / "data" / "AguaH.csv",       # beside this folder
        here.parent.parent.parent / "sql" / "data" / "AguaH.csv",  # original parent
        Path(r"C:\INSY8311\waterlossguard\data\AguaH.csv"),
    ]
    default_csv = next((p for p in candidates if p.exists()), candidates[0])

    ap = argparse.ArgumentParser(description="Load AguaH CSV into WLG staging.")
    ap.add_argument("--csv", default=str(default_csv), help="Path to AguaH.csv")
    ap.add_argument("--batch", default="BATCH_AGUAH_3000", help="Batch id")
    ap.add_argument("--meters", type=int, default=3000,
                    help="Number of meter rows to sample (each has 84 months)")
    ap.add_argument("--replace", action="store_true",
                    help="Delete this batch from staging/rejections and reload")
    ap.add_argument("--seed", type=int, default=42)
    args = ap.parse_args()

    csv_path = Path(args.csv)
    if not csv_path.exists():
        sys.exit(f"CSV not found: {csv_path}")

    total_rows = count_data_rows(csv_path)
    if total_rows == 0:
        sys.exit("CSV is empty")

    n_selected = min(args.meters, total_rows)
    # Keep the real duplicate rate of the full file (about 8.6% extra rows).
    n_dupes = max(1, int(round(n_selected * 0.086))) if n_selected > 20 else 0
    n_unique = n_selected - n_dupes
    step = max(1, total_rows // n_unique)

    rng = random.Random(args.seed)
    duplicate_positions = set(rng.sample(range(n_unique), n_dupes)) if n_dupes else set()

    print(f"CSV              : {csv_path}")
    print(f"Data meter rows  : {total_rows:,}")
    print(f"Sampling step    : every {step} rows")
    print(f"Unique meters    : {n_unique:,}")
    print(f"Duplicate copies : {n_dupes:,} (reproduces the real 8.6% duplicate rate)")
    print(f"Batch id         : {args.batch}")

    conn = oracledb.connect(user=DB_USER, password=DB_PASS, dsn=DB_DSN)
    cur = conn.cursor()

    # Find the admin user for the ETL batch audit row
    cur.execute("SELECT user_id FROM sys_users WHERE username = 'belyse.admin'")
    row = cur.fetchone()
    if not row:
        sys.exit("Seed user belyse.admin is missing. Run sql/02_seed.sql first.")
    admin_id = row[0]

    if args.replace:
        cur.execute("DELETE FROM stg_aguah_raw WHERE batch_id = :1", [args.batch])
        cur.execute("DELETE FROM etl_rejected_rows WHERE batch_id = :1", [args.batch])
        print(f"Deleted previous staging rows for {args.batch}: {cur.rowcount}")

    cur.execute(
        """
        MERGE INTO etl_batches b
        USING (SELECT :batch_id AS batch_id FROM dual) s
        ON (b.batch_id = s.batch_id)
        WHEN MATCHED THEN UPDATE SET b.status = 'RUNNING', b.run_by = :run_by,
                                     b.started_at = SYSTIMESTAMP, b.finished_at = NULL,
                                     b.rows_read = 0, b.rows_loaded = 0, b.rows_rejected = 0
        WHEN NOT MATCHED THEN INSERT (batch_id, source_name, run_by, status)
             VALUES (:batch_id, 'AguaH.csv (Kaggle public water-meter dataset)', :run_by, 'RUNNING')
        """,
        {"batch_id": args.batch, "run_by": admin_id},
    )
    conn.commit()

    inserted = 0
    selected = 0
    buffer = []
    chunk_size = 20000

    with open(csv_path, "r", encoding="utf-8", errors="replace", newline="") as f:
        reader = csv.reader(f)
        header = next(reader)
        month_cols = month_headers(header)

        for row_no, row in enumerate(reader):
            if selected >= n_unique:
                break
            if row_no % step != 0:
                continue

            row_hash = hashlib.md5(
                "\x1f".join(row).encode("utf-8", "replace")
            ).hexdigest()

            meter_rows = [
                (
                    args.batch,
                    row_hash,
                    row[0] or None,   # USO2013
                    row[1] or None,   # TU
                    row[3] or None,   # M (meter model)
                    row[4] or None,   # UL (reading unit)
                    period,
                    (row[col].strip() or None),
                )
                for col, period in month_cols
            ]

            buffer.extend(meter_rows)
            inserted += len(meter_rows)

            if selected in duplicate_positions:
                buffer.extend(meter_rows)
                inserted += len(meter_rows)

            selected += 1
            if len(buffer) >= chunk_size:
                cur.executemany(INSERT_SQL, buffer)
                conn.commit()
                buffer.clear()

        if buffer:
            cur.executemany(INSERT_SQL, buffer)
            conn.commit()

    print(f"Meters selected  : {selected:,}")
    print(f"Staging rows     : {inserted:,}")
    print("Staging load complete. Now run: sql/09_run_etl.sql (or WLG_APP_PKG.run_etl).")
    cur.close()
    conn.close()


if __name__ == "__main__":
    main()
