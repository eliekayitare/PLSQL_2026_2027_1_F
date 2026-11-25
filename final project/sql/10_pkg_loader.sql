-- 10_pkg_loader.sql | Run as WILDLIFE | Needs 06, 07, 08 already compiled
-- pkg_loader: loads reference data, loads sightings in bulk, reports loaded vs rejected.
-- Note: specieskey in this GBIF file is an alphanumeric code (e.g. V9GX2), so it is kept as text.

CREATE OR REPLACE PACKAGE pkg_loader AS
  PROCEDURE load_reference(p_username IN VARCHAR2);
  PROCEDURE run_load(p_username IN VARCHAR2,
                     p_limit    IN PLS_INTEGER DEFAULT 5000,
                     p_max_rows IN NUMBER      DEFAULT NULL);
  PROCEDURE load_report(p_username IN VARCHAR2, p_batch_id IN NUMBER DEFAULT NULL);
  PROCEDURE reset_data(p_username IN VARCHAR2);
END pkg_loader;
/

CREATE OR REPLACE PACKAGE BODY pkg_loader AS

  e_bulk EXCEPTION;                       -- ORA-24381: FORALL SAVE EXCEPTIONS had errors
  PRAGMA EXCEPTION_INIT(e_bulk, -24381);

  ---------------------------------------------------------------------------
  -- load_reference: fills species, observers, datasets and areas from staging.
  -- Data Admin only. Safe to run twice: rows that already exist are skipped.
  ---------------------------------------------------------------------------
  PROCEDURE load_reference(p_username IN VARCHAR2) IS
    l_n NUMBER;
  BEGIN
    pkg_security.require_role(p_username, pkg_security.c_admin);
    EXECUTE IMMEDIATE q'[ALTER SESSION SET NLS_NUMERIC_CHARACTERS='.,']';

    -- species: key kept as TEXT (the file's specieskey is alphanumeric)
    INSERT INTO species (gbif_species_key, scientific_name, name_normalized,
                         kingdom, phylum, class_name, order_name, family, genus, taxon_rank)
    SELECT g.k, g.nm, UPPER(g.nm), g.kingdom, g.phylum, g.cls, g.ord, g.fam, g.genus, 'SPECIES'
      FROM (SELECT TRIM(specieskey) k,
                   MIN(TRIM(species)) nm,
                   MIN(kingdom) kingdom, MIN(phylum) phylum, MIN(class_name) cls,
                   MIN(order_name) ord, MIN(family) fam, MIN(genus) genus
              FROM stg_gbif_raw
             WHERE TRIM(species) IS NOT NULL AND TRIM(specieskey) IS NOT NULL
             GROUP BY TRIM(specieskey)) g
     WHERE NOT EXISTS (SELECT 1 FROM species s WHERE s.gbif_species_key = g.k);
    l_n := SQL%ROWCOUNT;
    DBMS_OUTPUT.PUT_LINE('species   added: ' || l_n);

    INSERT INTO observers (observer_name)
    SELECT n.nm
      FROM (SELECT DISTINCT TRIM(recordedby) nm FROM stg_gbif_raw
             WHERE TRIM(recordedby) IS NOT NULL
            UNION
            SELECT 'UNKNOWN OBSERVER' FROM dual) n
     WHERE NOT EXISTS (SELECT 1 FROM observers o WHERE o.observer_name = n.nm);
    l_n := SQL%ROWCOUNT;
    DBMS_OUTPUT.PUT_LINE('observers added: ' || l_n);

    INSERT INTO datasets (dataset_key)
    SELECT d.k
      FROM (SELECT DISTINCT TRIM(datasetkey) k FROM stg_gbif_raw
             WHERE TRIM(datasetkey) IS NOT NULL AND LENGTH(TRIM(datasetkey)) <= 36) d
     WHERE NOT EXISTS (SELECT 1 FROM datasets x WHERE x.dataset_key = d.k);
    l_n := SQL%ROWCOUNT;
    DBMS_OUTPUT.PUT_LINE('datasets  added: ' || l_n);

    INSERT INTO areas (area_name)
    SELECT a.nm
      FROM (SELECT MIN(NVL(TRIM(SUBSTR(stateprovince,1,200)), 'UNKNOWN AREA')) nm
              FROM stg_gbif_raw
             GROUP BY UPPER(NVL(TRIM(SUBSTR(stateprovince,1,200)), 'UNKNOWN AREA'))) a
     WHERE NOT EXISTS (SELECT 1 FROM areas x WHERE UPPER(x.area_name) = UPPER(a.nm));
    l_n := SQL%ROWCOUNT;
    DBMS_OUTPUT.PUT_LINE('areas     added: ' || l_n);

    COMMIT;
  EXCEPTION
    WHEN OTHERS THEN ROLLBACK; RAISE;
  END load_reference;

  ---------------------------------------------------------------------------
  -- reset_data: empties sightings, rejection_log, load_batches and the tables
  -- that depend on sightings, so the load can be run again. Data Admin only.
  -- Reference tables (species, observers, datasets, areas) are kept.
  ---------------------------------------------------------------------------
  PROCEDURE reset_data(p_username IN VARCHAR2) IS
  BEGIN
    pkg_security.require_role(p_username, pkg_security.c_admin);
    DELETE FROM notifications;
    DELETE FROM alert_actions;
    DELETE FROM alerts;
    DELETE FROM sightings;
    DELETE FROM rejection_log;
    DELETE FROM load_batches;
    COMMIT;
    DBMS_OUTPUT.PUT_LINE('Sightings, rejection log and load batches emptied.');
  EXCEPTION
    WHEN OTHERS THEN ROLLBACK; RAISE;
  END reset_data;

  ---------------------------------------------------------------------------
  -- run_load: validates every staging row (rules 1, 2, 4), inserts valid rows
  -- with BULK COLLECT + FORALL SAVE EXCEPTIONS (rule 3 = unique constraint),
  -- and writes every rejected row to rejection_log with reason and timestamp.
  -- p_limit    = rows per chunk. p_max_rows = optional cap for a trial run.
  -- Data Admin only.
  ---------------------------------------------------------------------------
  PROCEDURE run_load(p_username IN VARCHAR2,
                     p_limit    IN PLS_INTEGER DEFAULT 5000,
                     p_max_rows IN NUMBER      DEFAULT NULL) IS

    CURSOR c_stg IS
      SELECT s.gbifid, s.species, s.eventdate,
             s.decimallatitude  AS lat_raw,
             s.decimallongitude AS lon_raw,
             sp.species_id, ob.observer_id, ds.dataset_id, ar.area_id,
             TO_NUMBER(s.individualcount  DEFAULT NULL ON CONVERSION ERROR) AS ind_count,
             TO_NUMBER(s.coorduncertainty DEFAULT NULL ON CONVERSION ERROR) AS uncertainty,
             s.basisofrecord
        FROM stg_gbif_raw s
        LEFT JOIN species   sp ON sp.name_normalized = UPPER(TRIM(s.species))
        LEFT JOIN observers ob ON ob.observer_name   = NVL(TRIM(s.recordedby), 'UNKNOWN OBSERVER')
        LEFT JOIN datasets  ds ON ds.dataset_key     = TRIM(s.datasetkey)
        LEFT JOIN areas     ar ON UPPER(ar.area_name) =
                                  UPPER(NVL(TRIM(SUBSTR(s.stateprovince,1,200)), 'UNKNOWN AREA'));

    TYPE t_rows IS TABLE OF c_stg%ROWTYPE;
    l_rows t_rows;

    TYPE t_ins IS RECORD (
      gbif_id NUMBER, species_id NUMBER, observer_id NUMBER, dataset_id NUMBER,
      area_id NUMBER, event_date DATE, lat NUMBER, lon NUMBER,
      uncertainty NUMBER, ind_count NUMBER, basis VARCHAR2(50),
      gbif_txt VARCHAR2(30), species_txt VARCHAR2(400), date_txt VARCHAR2(50),
      lat_txt VARCHAR2(50), lon_txt VARCHAR2(50));
    TYPE t_ins_tab IS TABLE OF t_ins INDEX BY PLS_INTEGER;
    l_ins t_ins_tab;
    l_one t_ins;

    TYPE t_rej IS RECORD (
      rule_code VARCHAR2(30), gbif_txt VARCHAR2(30), species_txt VARCHAR2(400),
      date_txt VARCHAR2(50), lat_txt VARCHAR2(50), lon_txt VARCHAR2(50),
      reason VARCHAR2(500));
    TYPE t_rej_tab IS TABLE OF t_rej INDEX BY PLS_INTEGER;
    l_rej t_rej_tab;

    l_lim       pkg_validation.t_limits;
    l_batch     NUMBER;
    l_existing  NUMBER;
    l_read      NUMBER := 0;
    l_loaded    NUMBER := 0;
    l_rejected  NUMBER := 0;
    l_date      DATE;
    l_lat       NUMBER;
    l_lon       NUMBER;
    l_gbif      NUMBER;
    l_n_ins     PLS_INTEGER;
    l_n_rej     PLS_INTEGER;
    l_exc_count PLS_INTEGER;
    l_idx       PLS_INTEGER;
    l_code      NUMBER;
    l_msg       VARCHAR2(4000);
  BEGIN
    pkg_security.require_role(p_username, pkg_security.c_admin);

    IF p_limit IS NULL OR p_limit < 1 THEN
      RAISE_APPLICATION_ERROR(-20140, 'p_limit must be at least 1');
    END IF;
    SELECT COUNT(*) INTO l_existing FROM sightings;
    IF l_existing > 0 THEN
      RAISE_APPLICATION_ERROR(-20141, 'sightings already holds ' || l_existing
        || ' rows. Run pkg_loader.reset_data first.');
    END IF;
    SELECT COUNT(*) INTO l_existing FROM species;
    IF l_existing = 0 THEN
      RAISE_APPLICATION_ERROR(-20143, 'species table is empty. Run pkg_loader.load_reference first.');
    END IF;

    EXECUTE IMMEDIATE q'[ALTER SESSION SET NLS_NUMERIC_CHARACTERS='.,']';
    l_lim := pkg_validation.get_limits;     -- read the limits ONCE, not once per row

    INSERT INTO load_batches (run_by) VALUES (UPPER(TRIM(p_username)))
      RETURNING batch_id INTO l_batch;

    OPEN c_stg;
    LOOP
      FETCH c_stg BULK COLLECT INTO l_rows LIMIT p_limit;
      EXIT WHEN l_rows.COUNT = 0;

      l_ins.DELETE;  l_rej.DELETE;
      l_n_ins := 0;  l_n_rej := 0;

      FOR i IN 1 .. l_rows.COUNT LOOP
        EXIT WHEN p_max_rows IS NOT NULL AND l_read >= p_max_rows;
        l_read := l_read + 1;
        BEGIN
          -- rule 1, rule 2, rule 4: each raises its own custom exception
          l_date := pkg_validation.parse_event_date(l_rows(i).eventdate, l_lim);
          pkg_validation.check_coordinates(l_rows(i).lat_raw, l_rows(i).lon_raw,
                                           l_lim, l_lat, l_lon);
          pkg_validation.check_species(l_rows(i).species_id, l_rows(i).species);
          l_gbif := TO_NUMBER(l_rows(i).gbifid);

          l_one.gbif_id     := l_gbif;
          l_one.species_id  := l_rows(i).species_id;
          l_one.observer_id := l_rows(i).observer_id;
          l_one.dataset_id  := l_rows(i).dataset_id;
          l_one.area_id     := l_rows(i).area_id;
          l_one.event_date  := l_date;
          l_one.lat         := l_lat;
          l_one.lon         := l_lon;
          l_one.uncertainty := l_rows(i).uncertainty;
          l_one.ind_count   := CASE WHEN l_rows(i).ind_count > 0 THEN l_rows(i).ind_count END;
          l_one.basis       := SUBSTR(l_rows(i).basisofrecord, 1, 50);
          l_one.gbif_txt    := SUBSTR(l_rows(i).gbifid, 1, 30);
          l_one.species_txt := SUBSTR(l_rows(i).species, 1, 400);
          l_one.date_txt    := SUBSTR(l_rows(i).eventdate, 1, 50);
          l_one.lat_txt     := SUBSTR(l_rows(i).lat_raw, 1, 50);
          l_one.lon_txt     := SUBSTR(l_rows(i).lon_raw, 1, 50);

          l_n_ins := l_n_ins + 1;
          l_ins(l_n_ins) := l_one;
        EXCEPTION
          WHEN OTHERS THEN
            l_code := SQLCODE;
            l_msg  := SQLERRM;
            l_n_rej := l_n_rej + 1;
            l_rej(l_n_rej).rule_code   := pkg_validation.rule_code_of(l_code);
            l_rej(l_n_rej).gbif_txt    := SUBSTR(l_rows(i).gbifid, 1, 30);
            l_rej(l_n_rej).species_txt := SUBSTR(l_rows(i).species, 1, 400);
            l_rej(l_n_rej).date_txt    := SUBSTR(l_rows(i).eventdate, 1, 50);
            l_rej(l_n_rej).lat_txt     := SUBSTR(l_rows(i).lat_raw, 1, 50);
            l_rej(l_n_rej).lon_txt     := SUBSTR(l_rows(i).lon_raw, 1, 50);
            l_rej(l_n_rej).reason      := pkg_validation.clean_message(l_msg);
        END;
      END LOOP;

      -- Insert the valid rows of this chunk in one round trip.
      IF l_n_ins > 0 THEN
        l_exc_count := 0;
        BEGIN
          FORALL k IN 1 .. l_n_ins SAVE EXCEPTIONS
            INSERT INTO sightings (gbif_id, species_id, observer_id, dataset_id, area_id,
                                   batch_id, event_date, latitude, longitude,
                                   coord_uncertainty_m, individual_count, basis_of_record)
            VALUES (l_ins(k).gbif_id, l_ins(k).species_id, l_ins(k).observer_id,
                    l_ins(k).dataset_id, l_ins(k).area_id, l_batch, l_ins(k).event_date,
                    l_ins(k).lat, l_ins(k).lon, l_ins(k).uncertainty,
                    l_ins(k).ind_count, l_ins(k).basis);
        EXCEPTION
          WHEN e_bulk THEN
            -- Some rows failed (usually ORA-00001 = rule 3). The others were inserted.
            l_exc_count := SQL%BULK_EXCEPTIONS.COUNT;
            FOR j IN 1 .. l_exc_count LOOP
              l_idx  := SQL%BULK_EXCEPTIONS(j).ERROR_INDEX;
              l_code := SQL%BULK_EXCEPTIONS(j).ERROR_CODE;
              l_n_rej := l_n_rej + 1;
              l_rej(l_n_rej).rule_code   := CASE WHEN l_code = 1 THEN 'DUPLICATE' ELSE 'LOAD_ERROR' END;
              l_rej(l_n_rej).gbif_txt    := l_ins(l_idx).gbif_txt;
              l_rej(l_n_rej).species_txt := l_ins(l_idx).species_txt;
              l_rej(l_n_rej).date_txt    := l_ins(l_idx).date_txt;
              l_rej(l_n_rej).lat_txt     := l_ins(l_idx).lat_txt;
              l_rej(l_n_rej).lon_txt     := l_ins(l_idx).lon_txt;
              l_rej(l_n_rej).reason      := CASE WHEN l_code = 1
                THEN 'Duplicate: same species, location, date and observer already loaded (GBIF id '
                     || l_ins(l_idx).gbif_txt || ')'
                ELSE SUBSTR(SQLERRM(-l_code), 1, 500) END;
            END LOOP;
        END;
        l_loaded := l_loaded + l_n_ins - l_exc_count;
      END IF;

      -- Keep every rejected row, with the reason. One round trip per chunk.
      IF l_n_rej > 0 THEN
        FORALL k IN 1 .. l_n_rej
          INSERT INTO rejection_log (batch_id, rule_code, gbif_id, raw_species,
                                     raw_event_date, raw_latitude, raw_longitude, reject_reason)
          VALUES (l_batch, l_rej(k).rule_code, l_rej(k).gbif_txt, l_rej(k).species_txt,
                  l_rej(k).date_txt, l_rej(k).lat_txt, l_rej(k).lon_txt, l_rej(k).reason);
        l_rejected := l_rejected + l_n_rej;
      END IF;

      EXIT WHEN p_max_rows IS NOT NULL AND l_read >= p_max_rows;
    END LOOP;
    CLOSE c_stg;

    UPDATE load_batches
       SET rows_read = l_read, rows_loaded = l_loaded, rows_rejected = l_rejected,
           finished_at = SYSTIMESTAMP
     WHERE batch_id = l_batch;
    COMMIT;

    DBMS_OUTPUT.PUT_LINE('Batch ' || l_batch || ': read ' || l_read
      || ', loaded ' || l_loaded || ', rejected ' || l_rejected);
  EXCEPTION
    WHEN OTHERS THEN
      IF c_stg%ISOPEN THEN CLOSE c_stg; END IF;
      ROLLBACK;
      RAISE;
  END run_load;

  ---------------------------------------------------------------------------
  -- load_report: prints rows read / loaded / rejected and the rejections by rule.
  -- Any ACTIVE user may run it (read only). Default = the latest batch.
  ---------------------------------------------------------------------------
  PROCEDURE load_report(p_username IN VARCHAR2, p_batch_id IN NUMBER DEFAULT NULL) IS
    l_role  roles.role_name%TYPE;
    l_batch NUMBER := p_batch_id;
    l_b     load_batches%ROWTYPE;
    l_stg   NUMBER;
    l_sight NUMBER;
  BEGIN
    l_role := pkg_security.get_role(p_username);     -- blocks unknown and inactive users
    IF l_batch IS NULL THEN SELECT MAX(batch_id) INTO l_batch FROM load_batches; END IF;
    IF l_batch IS NULL THEN
      RAISE_APPLICATION_ERROR(-20142, 'No load has been run yet');
    END IF;
    BEGIN
      SELECT * INTO l_b FROM load_batches WHERE batch_id = l_batch;
    EXCEPTION WHEN NO_DATA_FOUND THEN
      RAISE_APPLICATION_ERROR(-20142, 'Load batch ' || l_batch || ' does not exist');
    END;
    SELECT COUNT(*) INTO l_stg   FROM stg_gbif_raw;
    SELECT COUNT(*) INTO l_sight FROM sightings WHERE batch_id = l_batch;

    DBMS_OUTPUT.PUT_LINE('=== LOAD REPORT, batch ' || l_batch || ' (run by ' || l_b.run_by || ') ===');
    DBMS_OUTPUT.PUT_LINE('Started : ' || TO_CHAR(l_b.started_at,  'YYYY-MM-DD HH24:MI:SS'));
    DBMS_OUTPUT.PUT_LINE('Finished: ' || TO_CHAR(l_b.finished_at, 'YYYY-MM-DD HH24:MI:SS'));
    DBMS_OUTPUT.PUT_LINE(RPAD('Rows in staging table', 28) || LPAD(TO_CHAR(l_stg,           '999,999,990'), 14));
    DBMS_OUTPUT.PUT_LINE(RPAD('Rows read by this batch', 28) || LPAD(TO_CHAR(l_b.rows_read,    '999,999,990'), 14));
    DBMS_OUTPUT.PUT_LINE(RPAD('Rows loaded', 28)           || LPAD(TO_CHAR(l_b.rows_loaded,   '999,999,990'), 14));
    DBMS_OUTPUT.PUT_LINE(RPAD('Rows rejected', 28)         || LPAD(TO_CHAR(l_b.rows_rejected, '999,999,990'), 14));
    DBMS_OUTPUT.PUT_LINE(RPAD('Check: loaded + rejected = read', 36)
      || CASE WHEN l_b.rows_loaded + l_b.rows_rejected = l_b.rows_read THEN 'OK' ELSE 'MISMATCH' END);
    DBMS_OUTPUT.PUT_LINE(RPAD('Check: sightings rows = loaded', 36)
      || CASE WHEN l_sight = l_b.rows_loaded THEN 'OK' ELSE 'MISMATCH' END);
    DBMS_OUTPUT.PUT_LINE(RPAD('Check: read = staging rows', 36)
      || CASE WHEN l_b.rows_read = l_stg THEN 'OK' ELSE 'NO (trial run or file changed)' END);
    DBMS_OUTPUT.PUT_LINE('--- Rejected rows by rule ---');
    FOR r IN (SELECT rr.rule_code, rr.rule_description, COUNT(*) n
                FROM rejection_log rl
                JOIN rejection_rules rr ON rr.rule_code = rl.rule_code
               WHERE rl.batch_id = l_batch
               GROUP BY rr.rule_code, rr.rule_description
               ORDER BY n DESC) LOOP
      DBMS_OUTPUT.PUT_LINE(RPAD(r.rule_code, 18) || LPAD(TO_CHAR(r.n, '999,999,990'), 12)
        || LPAD(TO_CHAR(ROUND(100 * r.n / NULLIF(l_b.rows_read, 0), 2), '990.00'), 9) || ' %  '
        || r.rule_description);
    END LOOP;
  END load_report;

END pkg_loader;
/

-- View used by the report and later by Question 3 (how many rejected, and why)
CREATE OR REPLACE VIEW v_rejections_by_rule AS
SELECT rr.rule_code,
       rr.rule_description,
       COUNT(rl.reject_id)  AS rejected_rows,
       MIN(rl.rejected_at)  AS first_rejected_at,
       MAX(rl.rejected_at)  AS last_rejected_at
  FROM rejection_rules rr
  LEFT JOIN rejection_log rl ON rl.rule_code = rr.rule_code
 GROUP BY rr.rule_code, rr.rule_description;