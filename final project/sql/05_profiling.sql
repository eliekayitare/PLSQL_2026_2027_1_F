-- P1. Size and duplicate GBIF ids
SELECT COUNT(*) total_rows, COUNT(DISTINCT gbifid) distinct_ids FROM stg_gbif_raw;

-- P2. Missing values in the fields our rules use
SELECT SUM(CASE WHEN species        IS NULL THEN 1 ELSE 0 END) no_species,
       SUM(CASE WHEN scientificname IS NULL THEN 1 ELSE 0 END) no_sciname,
       SUM(CASE WHEN specieskey     IS NULL THEN 1 ELSE 0 END) no_specieskey,
       SUM(CASE WHEN decimallatitude  IS NULL THEN 1 ELSE 0 END) no_lat,
       SUM(CASE WHEN decimallongitude IS NULL THEN 1 ELSE 0 END) no_lon,
       SUM(CASE WHEN eventdate      IS NULL THEN 1 ELSE 0 END) no_eventdate,
       SUM(CASE WHEN recordedby     IS NULL THEN 1 ELSE 0 END) no_observer,
       SUM(CASE WHEN datasetkey     IS NULL THEN 1 ELSE 0 END) no_dataset
  FROM stg_gbif_raw;

-- P3. Taxon rank: how many rows are NOT identified to species level?
SELECT taxonrank, COUNT(*) n,
       SUM(CASE WHEN species IS NULL THEN 1 ELSE 0 END) n_without_species
  FROM stg_gbif_raw GROUP BY taxonrank ORDER BY n DESC;

-- P4. Date formats actually present
SELECT CASE WHEN eventdate IS NULL THEN 'MISSING'
            WHEN REGEXP_LIKE(eventdate,'^\d{4}-\d{2}-\d{2}$')  THEN 'YYYY-MM-DD'
            WHEN REGEXP_LIKE(eventdate,'^\d{4}-\d{2}-\d{2}T')  THEN 'DATE+TIME'
            WHEN INSTR(eventdate,'/') > 0                      THEN 'RANGE'
            WHEN REGEXP_LIKE(eventdate,'^\d{4}-\d{2}$')        THEN 'YYYY-MM only'
            WHEN REGEXP_LIKE(eventdate,'^\d{4}$')              THEN 'YYYY only'
            ELSE 'OTHER' END fmt, COUNT(*) n
  FROM stg_gbif_raw GROUP BY CASE WHEN eventdate IS NULL THEN 'MISSING'
            WHEN REGEXP_LIKE(eventdate,'^\d{4}-\d{2}-\d{2}$')  THEN 'YYYY-MM-DD'
            WHEN REGEXP_LIKE(eventdate,'^\d{4}-\d{2}-\d{2}T')  THEN 'DATE+TIME'
            WHEN INSTR(eventdate,'/') > 0                      THEN 'RANGE'
            WHEN REGEXP_LIKE(eventdate,'^\d{4}-\d{2}$')        THEN 'YYYY-MM only'
            WHEN REGEXP_LIKE(eventdate,'^\d{4}$')              THEN 'YYYY only'
            ELSE 'OTHER' END ORDER BY n DESC;

-- P5. Year range, future dates, very old dates
SELECT MIN(yr) min_year, MAX(yr) max_year,
       SUM(CASE WHEN d > SYSDATE THEN 1 ELSE 0 END) future_dates,
       SUM(CASE WHEN yr < 1900  THEN 1 ELSE 0 END) before_1900,
       SUM(CASE WHEN d IS NULL AND eventdate IS NOT NULL THEN 1 ELSE 0 END) date_not_parseable
  FROM (SELECT TO_NUMBER(year_txt DEFAULT NULL ON CONVERSION ERROR) yr,
               TO_DATE(SUBSTR(eventdate,1,10) DEFAULT NULL ON CONVERSION ERROR, 'YYYY-MM-DD') d,
               eventdate
          FROM stg_gbif_raw);

-- P6. Coordinates: non-numeric, zero, outside Rwanda box, swapped lat/lon
WITH c AS (
  SELECT gbifid,
         TO_NUMBER(decimallatitude  DEFAULT NULL ON CONVERSION ERROR) lat,
         TO_NUMBER(decimallongitude DEFAULT NULL ON CONVERSION ERROR) lon,
         decimallatitude lat_raw, decimallongitude lon_raw
    FROM stg_gbif_raw),
p AS (
  SELECT TO_NUMBER((SELECT param_value FROM rule_parameters WHERE param_name='LAT_MIN')) lat_min,
         TO_NUMBER((SELECT param_value FROM rule_parameters WHERE param_name='LAT_MAX')) lat_max,
         TO_NUMBER((SELECT param_value FROM rule_parameters WHERE param_name='LON_MIN')) lon_min,
         TO_NUMBER((SELECT param_value FROM rule_parameters WHERE param_name='LON_MAX')) lon_max
    FROM dual)
SELECT SUM(CASE WHEN lat_raw IS NOT NULL AND lat IS NULL THEN 1 ELSE 0 END) lat_not_numeric,
       SUM(CASE WHEN lon_raw IS NOT NULL AND lon IS NULL THEN 1 ELSE 0 END) lon_not_numeric,
       SUM(CASE WHEN lat = 0 OR lon = 0 THEN 1 ELSE 0 END) zero_coord,
       SUM(CASE WHEN lat IS NOT NULL AND lon IS NOT NULL AND
                 (lat NOT BETWEEN p.lat_min AND p.lat_max OR lon NOT BETWEEN p.lon_min AND p.lon_max)
                THEN 1 ELSE 0 END) outside_box,
       SUM(CASE WHEN lat BETWEEN p.lon_min AND p.lon_max
                 AND lon BETWEEN p.lat_min AND p.lat_max THEN 1 ELSE 0 END) swapped_latlon
  FROM c CROSS JOIN p;

-- P7. Species names: case/space problems, and names vs GBIF keys
SELECT COUNT(DISTINCT species)                 distinct_names,
       COUNT(DISTINCT UPPER(TRIM(species)))    distinct_names_normalized,
       COUNT(DISTINCT specieskey)              distinct_keys,
       SUM(CASE WHEN species <> TRIM(species) THEN 1 ELSE 0 END) names_with_extra_spaces
  FROM stg_gbif_raw WHERE species IS NOT NULL;

SELECT UPPER(TRIM(species)) name, COUNT(DISTINCT specieskey) keys
  FROM stg_gbif_raw WHERE species IS NOT NULL
 GROUP BY UPPER(TRIM(species)) HAVING COUNT(DISTINCT specieskey) > 1;   -- synonyms/conflicts

-- P8. Observers
SELECT COUNT(DISTINCT recordedby) distinct_observers,
       MAX(LENGTH(recordedby)) longest_name,
       SUM(CASE WHEN recordedby IS NULL THEN 1 ELSE 0 END) missing FROM stg_gbif_raw;

-- P9. Duplicates on the business key (text-level estimate)
SELECT COUNT(*) dup_groups, SUM(n) rows_in_groups, SUM(n-1) extra_rows
  FROM (SELECT COUNT(*) n FROM stg_gbif_raw
         GROUP BY specieskey, decimallatitude, decimallongitude, eventdate, recordedby
        HAVING COUNT(*) > 1);

-- P10. Outliers
SELECT MAX(TO_NUMBER(individualcount DEFAULT NULL ON CONVERSION ERROR)) max_count,
       SUM(CASE WHEN TO_NUMBER(individualcount DEFAULT NULL ON CONVERSION ERROR) <= 0 THEN 1 ELSE 0 END) zero_or_negative_count,
       MAX(TO_NUMBER(coorduncertainty DEFAULT NULL ON CONVERSION ERROR)) max_uncertainty_m,
       SUM(CASE WHEN TO_NUMBER(coorduncertainty DEFAULT NULL ON CONVERSION ERROR) > 10000 THEN 1 ELSE 0 END) uncertainty_over_10km
  FROM stg_gbif_raw;

-- P11. Stray carriage returns, basis of record, datasets
SELECT COUNT(*) rows_with_cr FROM stg_gbif_raw WHERE INSTR(issue, CHR(13)) > 0;
SELECT basisofrecord, COUNT(*) n FROM stg_gbif_raw GROUP BY basisofrecord ORDER BY n DESC;
SELECT COUNT(DISTINCT datasetkey) datasets FROM stg_gbif_raw;

-- P12. Longest values vs my target column sizes (species.scientific_name 400, observers 500)
SELECT MAX(LENGTH(species)) max_species, MAX(LENGTH(scientificname)) max_sciname,
       MAX(LENGTH(recordedby)) max_observer FROM stg_gbif_raw;