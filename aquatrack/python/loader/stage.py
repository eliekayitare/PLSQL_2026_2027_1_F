"""Stage raw WPdx Rwanda CSV rows into AQUATRACK.STG_WPDX_RAW in batches of 1,000."""

from __future__ import annotations

import argparse
import csv
from pathlib import Path
import sys

AQUATRACK_ROOT = Path(__file__).resolve().parents[2]
if str(AQUATRACK_ROOT) not in sys.path:
    sys.path.insert(0, str(AQUATRACK_ROOT))

from python.db import get_app_connection
from python.loader.verify_dataset import CHECKSUM_FILE, CSV_FILE, is_hxl_row, verify_dataset


BATCH_SIZE = 1000

CSV_COLUMNS = [
    "lat_deg",
    "lon_deg",
    "status_id",
    "report_date",
    "source",
    "water_source_clean",
    "water_tech_clean",
    "clean_country_id",
    "clean_country_name",
    "clean_adm1",
    "clean_adm2",
    "clean_adm3",
    "clean_adm4",
    "activity_id",
    "scheme_id",
    "wpdx_id",
    "install_year",
    "installer",
    "rehab_year",
    "rehabilitator",
    "management_clean",
    "pay_clean",
    "status_clean",
    "fecal_coliform_presence",
    "fecal_coliform_value",
    "subjective_quality",
    "notes",
    "local_population",
    "assigned_population",
    "facility_type",
    "water_source_category",
    "water_tech_category",
    "created_timestamp",
    "dataset_title",
    "rehab_priority",
    "would_gain_access",
    "usage_cap",
    "criticality",
    "pressure",
    "distance_to_primary",
    "distance_to_secondary",
    "distance_to_tertiary",
    "distance_to_city",
    "distance_to_town",
    "is_urban",
    "days_since_report",
    "staleness",
    "prediction_yes_0y",
    "prediction_yes_2y",
    "prediction_no_0y",
    "prediction_no_2y",
    "predicted_status_0y",
    "predicted_status_2y",
    "predicted_category",
]


def build_insert_sql() -> str:
    """Return parameterized INSERT statement for AQUATRACK.STG_WPDX_RAW."""
    all_cols = ["load_run_id", "staging_row_no", *CSV_COLUMNS]
    placeholders = ", ".join(f":{i + 1}" for i in range(len(all_cols)))
    col_list = ", ".join(all_cols)
    return f"INSERT INTO aquatrack.stg_wpdx_raw ({col_list}) VALUES ({placeholders})"


def stage_csv(csv_path: Path = CSV_FILE, run_load_after: bool = False) -> int:
    """Verify checksum, stage CSV rows into STG_WPDX_RAW, and return load_run_id."""
    summary = verify_dataset(csv_path=csv_path, checksum_path=CHECKSUM_FILE)
    sha256 = summary["sha256"]

    insert_sql = build_insert_sql()
    rows_staged = 0

    with get_app_connection() as conn:
        with conn.cursor() as cur:
            load_run_id = int(cur.callfunc("aquatrack.pkg_load.start_staging_run", int, [sha256]))

            with csv_path.open("r", encoding="utf-8", newline="") as handle:
                reader = csv.reader(handle)
                header = next(reader)
                if [h.strip() for h in header] != CSV_COLUMNS:
                    raise ValueError(
                        "CSV header columns do not match expected 54 WPdx columns in STG_WPDX_RAW"
                    )

                batch: list[tuple[object, ...]] = []
                row_no = 0
                for raw_row in reader:
                    if row_no == 0 and is_hxl_row(raw_row):
                        continue
                    row_no += 1
                    padded = (raw_row + [""] * len(CSV_COLUMNS))[: len(CSV_COLUMNS)]
                    cleaned = [val[:1000] if idx == 26 else val[:255] for idx, val in enumerate(padded)]
                    batch.append((load_run_id, row_no, *cleaned))

                    if len(batch) >= BATCH_SIZE:
                        cur.executemany(insert_sql, batch)
                        rows_staged += len(batch)
                        batch.clear()

                if batch:
                    cur.executemany(insert_sql, batch)
                    rows_staged += len(batch)
                    batch.clear()

            cur.callproc("aquatrack.pkg_load.finish_staging_run", [load_run_id, rows_staged])
            conn.commit()

            if run_load_after:
                cur.callproc("aquatrack.pkg_load.run_load", [load_run_id])

    print(
        f"Staged {rows_staged} genuine water-point rows into STG_WPDX_RAW "
        f"(load_run_id={load_run_id})."
    )
    if not run_load_after:
        print(f"Next in SQL Developer (as AQUATRACK): EXEC pkg_load.run_load({load_run_id});")
    return load_run_id


def main() -> None:
    """CLI entrypoint for staging WPdx CSV rows."""
    parser = argparse.ArgumentParser(description="Stage WPdx Rwanda CSV into STG_WPDX_RAW.")
    parser.add_argument(
        "--run-load",
        action="store_true",
        help="Also execute pkg_load.run_load(load_run_id) right after staging.",
    )
    args = parser.parse_args()
    stage_csv(run_load_after=args.run_load)


if __name__ == "__main__":
    main()
