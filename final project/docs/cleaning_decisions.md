# Cleaning decisions (from profiling `stg_gbif_raw`, 529,273 rows)

Every decision comes from a query in `sql/05_profiling.sql`.
Rejected rows are never deleted: they go to `rejection_log` with the rule code, the reason and a timestamp.

| Finding (query) | Count | Decision | Rejection code |
|---|---|---|---|
| No species name, only genus/family/order or higher (P2, P3) | 45,992 | Reject: cannot match the species table (rule 4) | UNKNOWN_SPECIES |
| No event date (P4) | 21,670 | Reject (rule 1) | DATE_MISSING |
| Year only (P4) | 7,842 | Reject: filling in a day would invent data | DATE_INCOMPLETE |
| Year and month only (P4) | 8,725 | Reject, same reason | DATE_INCOMPLETE |
| Date ranges (P4) | 8,578 | Reject: not a single day | DATE_INCOMPLETE |
| Dates before 1900, earliest 1627 (P5) | 43 | Reject, limit is MIN_EVENT_YEAR in rule_parameters | DATE_TOO_OLD |
| Future dates (P5) | 0 | Rule still enforced, nothing rejected from this file | DATE_FUTURE |
| No latitude or longitude (P2) | 67,334 | Reject (rule 2) | COORD_MISSING |
| Outside the Rwanda box (P6) | 1,672 | Reject (rule 2). The 221 zero coordinates are included here | COORD_OUTSIDE |
| Non-numeric coordinates, swapped lat/lon (P6) | 0 | Nothing to fix | none |
| No observer (P2, P8) | 48,965 | Keep, store as observer UNKNOWN OBSERVER | none |
| Individual count of 0 or less (P10) | 7 | Keep the sighting, store the count as NULL | none |
| Uncertainty over 10 km, max 7,185,604 m (P10) | 5,131 | Keep, store the value, state as a limitation in the report | none |
| Duplicate GBIF ids (P1) | 0 | Nothing to fix | none |
| Species names: 9,495 distinct, one key each, no case or space problems (P7) | 0 | Nothing to fix | none |
| Stray carriage returns (P11) | 0 | Nothing to fix | none |
| Field lengths versus my columns (P12) | 0 too long | Nothing to fix | none |

## Notes

- At most 529,273 - 45,992 = 483,281 rows can be loaded, because only those have a species name. The other rules lower that number further. The real loaded and rejected counts come from the loader report (Step 4B).
- The business-key duplicate estimate in P9 (79,455 extra rows) is an upper bound only. The text-level GROUP BY also groups rows that have NULL coordinates or dates, and those are rejected by other rules first. The true duplicate count comes from the loader.
- Staging fix: two rows were first rejected by the external table because mediatype was longer than 200 characters. The field was widened to 2000 and all 529,273 rows loaded.
- The Rwanda limits (latitude -2.84 to -1.05, longitude 28.86 to 30.90) are a rectangle that approximates the border. Verify them against a reliable source and cite it. A rectangle also includes small parts of neighbouring countries.

- specieskey in this file is an alphanumeric code (for example V9GX2), not a numeric GBIF key. It is stored as text. This was found when only 49 of 9,495 species loaded with a numeric column.
