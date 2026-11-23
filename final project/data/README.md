# Data source

- **Source:** GBIF (Global Biodiversity Information Facility) occurrence records
- **Link:** https://www.gbif.org/occurrence/search?occurrenceStatus=DETECTED&country=RW
- **Filters:** Country = Rwanda; Occurrence status = Detected
- **Format:** Simple CSV, tab-delimited, 50 columns
- **Downloaded:** 23 November 2026
- **Rows on the GBIF page (16 Nov 2026):** 529,273
- **Rows loaded into the staging table `stg_gbif_raw`:** 529,273

The CSV is not stored in this repository because of its size.
To rebuild: download it from the link above, put it in the folder that the
Oracle DIRECTORY `GBIF_DIR` points to, and set the file name in
`sql/04_staging_external.sql` (`LOCATION (...)`).
