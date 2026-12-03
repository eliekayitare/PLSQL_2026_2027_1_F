# AquaTrack Code & SQL Explanations

Plain-English walkthroughs for every SQL file and Python module (`CLAUDE.md` Part 15).

---

## Python Modules

### `python/loader/verify_dataset.py`
- **What it does:** Checks the SHA-256 checksum of `data/raw/wpdx_enhanced.csv` against `data/raw/CHECKSUMS.txt`, strips the HXL tag row (`#geo+lat...`) if present, counts the genuine Rwanda water-point records (`6,114`), and prints bounding-box, missingness, and status summaries.
- **Key decision:** Uses Python's `csv.reader` and detects the HXL `#` metadata row explicitly rather than counting raw newline characters (`len(lines) - 1`), so quoted multi-line cells or HXL headers never skew the official `DATA_SOURCE.verified_row_count`.
- **Main risk:** If a future WPdx file omits the HXL row or uses different column names (`lat_deg`, `status_clean`), `is_hxl_row` handles the absence safely, while missing expected headers would raise a `KeyError` immediately instead of silently miscounting.
- **Sample defense question:** *Why did your script report `6,114` data rows when the file has `6,116` lines?*  
  **Answer:** Line 1 is the 54-column CSV header and line 2 is an HXL metadata tag row (`#geo+lat`, `#geo+lon`, etc.); neither is a physical water point, so the true verified count of Rwanda water points is `6,114`.

### `tests/python/test_dataset.py`
- **What it does:** Runs automated `pytest` assertions on `verify_dataset()` to guarantee `wpdx_enhanced.csv` matches its SHA-256 checksum, has `6,114` water-point rows, and stays inside Rwanda's coordinate box.
- **Key decision:** Validates the raw CSV directly so dataset integrity can be checked before every Git push even when offline from Oracle.
- **Main risk:** Modifying or moving `wpdx_enhanced.csv` without updating `CHECKSUMS.txt` fails the suite immediately (by design).
- **Sample defense question:** *What stops someone from editing the CSV after download?*  
  **Answer:** `test_dataset.py` asserts the exact SHA-256 hash recorded in `data/raw/CHECKSUMS.txt`.
