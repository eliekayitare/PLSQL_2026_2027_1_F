# AquaTrack Data Dictionary

## 1. Verified Raw Dataset Record

| Field | Verified Value |
|---|---|
| Dataset | Water Point Data Exchange — Rwanda (`wpdx_rwa`) |
| Portal Page | `https://data.humdata.org/dataset/wpdx_rwa` |
| Direct Download URL | `https://data.humdata.org/dataset/be496f2a-db8e-44eb-bd96-851e69771c63/resource/d32e3e02-0997-4dae-804e-d8e4144d151c/download/wpdx_enhanced.csv` |
| File Saved As | `data/raw/wpdx_enhanced.csv` |
| Download Date | `2026-12-03` |
| Exact File Size | `2,577,432` bytes |
| SHA-256 Checksum | `c9539def678d8641dcc0cfac3bc6d3762f5a9e6584e953ac091cc389a3bcf959` |
| Total CSV Lines | `6,116` (1 header row + 1 HXL tag row + `6,114` water-point records) |
| Non-Header CSV Lines | `6,115` (`1` HXL metadata tag row starting with `#geo+lat` + `6,114` water-point records) |
| **Verified Water-Point Row Count** | **`6,114`** genuine Rwanda records |
| Lecturer Acceptance | Accepted dataset below 10,000 rows (`~8,000` target; genuine file count `6,114` reported honestly) |

### Counting and Verification Method

Verified by [`python/loader/verify_dataset.py`](../python/loader/verify_dataset.py):
1. Computes SHA-256 in 64 KiB chunks and verifies against `data/raw/CHECKSUMS.txt`.
2. Parses `data/raw/wpdx_enhanced.csv` with Python's `csv.reader` (preserving quoted fields properly).
3. Reads row 1 as the 54-column CSV header.
4. Detects row 2 as the Humanitarian Exchange Language (HXL) metadata tag row (`#geo+lat`, `#geo+lon`, etc.) and excludes it from the water-point count.
5. Counts the remaining `6,114` water-point data rows.

---

## 2. Source Selection Note

The primary WPdx portal (`https://data.waterpointdata.org/dataset/Water-Point-Data-Exchange-WPDx-Basic-/jfkt-jmqa/data` and its SODA API endpoints) returned `HTTP 403 Forbidden` on `2026-12-03`. Per the project data provenance policy, the official HDX `wpdx_rwa` extract (`wpdx_enhanced.csv`) is used instead (confirmed identical by SHA-256 to the locally obtained copy `wpdx_enhanced.csv`).

**Strict exclusion of WPdx analysis columns:** Because `wpdx_enhanced.csv` comes from HDX (`wpdx_rwa`), columns 35–54 contain WPdx's own spatial/demographic and predictive model outputs (`rehab_priority`, `would_gain_access`, `usage_cap`, `criticality`, `pressure`, `distance_to_*`, `is_urban`, `days_since_report`, `staleness`, `prediction_yes_0y`, `prediction_yes_2y`, `prediction_no_0y`, `prediction_no_2y`, `predicted_status_0y`, `predicted_status_2y`, `predicted_category`). Those columns are **never** used as ML features, triggers, or reported AquaTrack predictions.

---

## 3. Staging Schema (`STG_WPDX_RAW`) — All 54 Raw CSV Columns

Every CSV column is staged as `VARCHAR2` alongside `staging_row_no` and `load_run_id`.

| # | Column Name | HXL Tag | Max Observed Length | Used in Clean Load / Model | Notes |
|---|---|---|---|---|---|
| 1 | `lat_deg` | `#geo+lat` | 19 | Yes (`WATER_POINT.latitude`) | Observed min `-2.694817`, max `-1.217342` (0 missing) |
| 2 | `lon_deg` | `#geo+lon` | 18 | Yes (`WATER_POINT.longitude`) | Observed min `29.277841`, max `30.8271667` (0 missing) |
| 3 | `status_id` | `#indicator+water_avail+bool` | 27 | Reference only | Coarse boolean (`Yes`, `No`, `Unknown`); `status_clean` is more accurate |
| 4 | `report_date` | `#date+reported` | 14 | Reference / provenance | Date string from original report |
| 5 | `source` | `#meta+source` | 26 | Reference only | Reporting organization |
| 6 | `water_source_clean` | `#indicator+water_source` | 23 | Yes (`WATER_SOURCE_TYPE`) | 2,376 rows empty (all have `water_tech_clean = 'Public Tapstand'`) -> mapped to `UNKNOWN` |
| 7 | `water_tech_clean` | `#indicator+water_tech` | 22 | Reference only | 2,656 rows empty |
| 8 | `clean_country_id` | `#country+code` | 20 | Validation (`RWA`) | Country ISO code |
| 9 | `clean_country_name` | `#country+name` | 13 | Validation (`Rwanda`) | All 6,114 data rows are `Rwanda` |
| 10 | `clean_adm1` | `#adm1+name` | 16 | Yes (`PROVINCE`) | Kinyarwanda names (`Amajyaruguru`, `Amajyepfo`, `Iburasirazuba`, `Iburengerazuba`, `Umujyi wa Kigali`) normalized to standard names |
| 11 | `clean_adm2` | `#adm2+name` | 10 | Yes (`DISTRICT`) | 23 distinct districts observed (0 missing) |
| 12 | `clean_adm3` | `#adm3+name` | 10 | Reference only | Sector (`adm3`) |
| 13 | `clean_adm4` | `#adm4+name` | 14 | Reference only | Cell (`adm4`) |
| 14 | `activity_id` | `#activity+id` | 38 | Reference only | Activity identifier |
| 15 | `scheme_id` | `#scheme+id` | 23 | Reference only | Water scheme identifier |
| 16 | `wpdx_id` | `#meta+id` | 12 | Yes (`WATER_POINT.source_code`) | 6,114 unique non-empty WPdx IDs (0 duplicates in this extract) |
| 17 | `install_year` | `#date+year+install` | 18 | Yes (`WATER_POINT.install_year`, ML feature) | 3,522 non-empty, 2,592 empty (`42.4%`); 6 rows `< 1950` (`1924`–`1948` in Rulindo) |
| 18 | `installer` | `#org+installer` | 14 | Reference only | Installer name |
| 19 | `rehab_year` | `#date+year+rehab` | 16 | Reference only | Rehabilitation year |
| 20 | `rehabilitator` | `#org+rehabilitator` | 18 | Reference only | Rehabilitator |
| 21 | `management_clean` | `#org+management` | 37 | Excluded (96.4% empty) | 5,895 empty rows |
| 22 | `pay_clean` | `#indicator+payment` | 24 | Excluded (98.7% empty) | 6,035 empty rows |
| 23 | `status_clean` | `#indicator+water_avail_detail` | 29 | Yes (`imported_status_id`, ML target) | `Functional` (3,737), `Non-Functional` (2,136), `Functional, needs repair` (241) |
| 24 | `fecal_coliform_presence` | — | 39 | Reference only | Water quality flag |
| 25 | `fecal_coliform_value` | — | 35 | Reference only | Coliform value |
| 26 | `subjective_quality` | — | 47 | Reference only | Subjective water quality |
| 27 | `notes` | — | 168 | Reference only | Free-text field notes |
| 28 | `local_population` | — | 29 | Reference only | Population estimate |
| 29 | `assigned_population` | — | 21 | Reference only | Assigned population |
| 30 | `facility_type` | — | 24 | Reference only | Facility classification |
| 31 | `water_source_category` | — | 32 | Reference only | Source category |
| 32 | `water_tech_category` | — | 30 | Reference only | Tech category |
| 33 | `created_timestamp` | — | 22 | Reference only | WPdx record timestamp |
| 34 | `dataset_title` | — | 63 | Reference only | Contributing dataset title |
| 35–54 | `rehab_priority`, `would_gain_access`, `usage_cap`, `criticality`, `pressure`, `distance_to_*`, `is_urban`, `days_since_report`, `staleness`, `prediction_*`, `predicted_*` | — | 19–32 | **Strictly excluded** | WPdx analytical/predicted outputs; never used as features or results |

---

## 4. Cleaning and Mapping Rules (for `pkg_load`)

1. **HXL Metadata Row**: The CSV contains an HXL tag row (`#geo+lat`, ...) on line 2. The Python loader skips HXL tag rows (`is_hxl_row`) before staging, so `STG_WPDX_RAW` contains exactly the `6,114` water-point records.
2. **Coordinate Bounding Box**: Verified against actual data bounds (`lat_deg` `-2.694817` to `-1.217342`, `lon_deg` `29.277841` to `30.8271667`). The Rwanda bounding box `latitude BETWEEN -2.9 AND -1.0` and `longitude BETWEEN 28.8 AND 30.9` holds for all 6,114 records. Any staged row with missing, non-numeric, or out-of-box coordinates is rejected with `INVALID_COORDINATES`.
3. **Install Year**:
   - Missing (`NULL`/blank) `install_year` (`2,592` rows, `42.4%`) is preserved as `NULL` in `WATER_POINT` (supporting Q3 "among points with a valid install year" without discarding valid water points such as 62.6% of Gicumbi).
   - Non-numeric `install_year`, `install_year < 1950` (`6` genuine rows in Rulindo: `1924`, `1940`×4, `1948`), or `install_year > current year` is **rejected** into `REJECTED_ROWS` with `INVALID_INSTALL_YEAR`.
   - New points created via `pkg_points.register_point` in the app require a non-null `install_year` in `[1950, current year]` (BR2).
4. **Functionality Status Mapping (`status_clean` -> `FUNCTIONALITY_STATUS`)**:
   - `'Functional'` -> `FUNCTIONAL` (`is_working = 'Y'`)
   - `'Functional, needs repair'` -> `PARTIAL` (`is_working = 'Y'`)
   - `'Non-Functional'` -> `NON_FUNCTIONAL` (`is_working = 'N'`)
   - Blank or unmapped labels -> `UNKNOWN` (`is_working = 'U'`), excluded from supervised ML training.
5. **Duplicate Source Codes**: Keep first occurrence of `wpdx_id`; reject subsequent duplicates with `DUPLICATE_SOURCE_CODE`.
6. **Province & District Normalization**: Map Kinyarwanda `clean_adm1` names (`Amajyaruguru` -> `Northern`, `Amajyepfo` -> `Southern`, `Iburasirazuba` -> `Eastern`, `Iburengerazuba` -> `Western`, `Umujyi wa Kigali` -> `Kigali City`) and normalize district spelling variants via an explicit mapping lookup in `pkg_load`.
7. **Water Source Type Mapping**: Map non-empty `water_source_clean` labels to canonical `WATER_SOURCE_TYPE` codes; map blank `water_source_clean` (`2,376` rows) to `UNKNOWN` (`Unknown / Unspecified`).
8. **Excluded Sparse Fields**: `management_clean` (`96.4%` empty) and `pay_clean` (`98.7%` empty) are not loaded or used as features.
9. **Immutability of Rejected Rows**: No rejected row is ever deleted; all rejects remain in `REJECTED_ROWS` with `load_run_id`, `staging_row_no`, `reason_code`, `reason_text`, and `raw_payload`.
