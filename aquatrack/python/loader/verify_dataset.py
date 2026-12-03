"""Verify the raw WPdx Rwanda CSV checksum, exact row counts, and basic data bounds."""

from __future__ import annotations

import collections
import csv
import hashlib
from pathlib import Path


RAW_DIR = Path(__file__).resolve().parents[2] / "data" / "raw"
CSV_FILE = RAW_DIR / "wpdx_enhanced.csv"
CHECKSUM_FILE = RAW_DIR / "CHECKSUMS.txt"


def compute_sha256(path: Path) -> str:
    """Return the lowercase hex SHA-256 digest of a file."""
    digest = hashlib.sha256()
    with path.open("rb") as handle:
        for chunk in iter(lambda: handle.read(65536), b""):
            digest.update(chunk)
    return digest.hexdigest()


def read_expected_checksum(checksum_path: Path, filename: str) -> str:
    """Read the expected SHA-256 hex digest for filename from CHECKSUMS.txt."""
    for raw_line in checksum_path.read_text(encoding="utf-8").splitlines():
        line = raw_line.strip()
        if not line:
            continue
        parts = line.split()
        if len(parts) >= 2 and parts[-1].lstrip("*") == filename:
            return parts[0].lower()
    raise ValueError(f"Checksum entry for {filename} not found in {checksum_path}")


def is_hxl_row(row: list[str]) -> bool:
    """Return True when a CSV row contains Humanitarian Exchange Language (#) tags."""
    return bool(row) and any(cell.strip().startswith("#") for cell in row[:5])


def verify_dataset(csv_path: Path = CSV_FILE, checksum_path: Path = CHECKSUM_FILE) -> dict:
    """Verify checksum and count exact CSV header, HXL tag, and water-point data rows."""
    actual_sha = compute_sha256(csv_path)
    expected_sha = read_expected_checksum(checksum_path, csv_path.name)
    if actual_sha != expected_sha:
        raise AssertionError(
            f"SHA-256 mismatch for {csv_path.name}: expected {expected_sha}, got {actual_sha}"
        )

    with csv_path.open("r", encoding="utf-8", newline="") as handle:
        reader = csv.reader(handle)
        header = next(reader)
        first_row = next(reader, None)
        hxl_present = first_row is not None and is_hxl_row(first_row)

        dict_rows: list[dict[str, str]] = []
        if first_row is not None and not hxl_present:
            dict_rows.append(dict(zip(header, first_row)))
        for raw_row in reader:
            dict_rows.append(dict(zip(header, raw_row)))

    lats = [float(r["lat_deg"]) for r in dict_rows if r["lat_deg"].strip()]
    lons = [float(r["lon_deg"]) for r in dict_rows if r["lon_deg"].strip()]
    statuses = collections.Counter(r["status_clean"].strip() for r in dict_rows)
    provinces = collections.Counter(r["clean_adm1"].strip() for r in dict_rows)
    years_missing = sum(1 for r in dict_rows if not r["install_year"].strip())
    years_pre_1950 = sum(
        1
        for r in dict_rows
        if r["install_year"].strip() and int(float(r["install_year"])) < 1950
    )

    return {
        "file_name": csv_path.name,
        "byte_size": csv_path.stat().st_size,
        "sha256": actual_sha,
        "column_count": len(header),
        "hxl_tag_row_present": hxl_present,
        "raw_non_header_lines": len(dict_rows) + (1 if hxl_present else 0),
        "verified_water_point_rows": len(dict_rows),
        "lat_min": min(lats),
        "lat_max": max(lats),
        "lon_min": min(lons),
        "lon_max": max(lons),
        "missing_install_year": years_missing,
        "pre_1950_install_year": years_pre_1950,
        "status_clean_counts": dict(statuses),
        "province_counts": dict(provinces),
    }


def main() -> None:
    """Print dataset verification metrics to stdout."""
    summary = verify_dataset()
    for key, value in summary.items():
        print(f"{key}: {value}")


if __name__ == "__main__":
    main()
