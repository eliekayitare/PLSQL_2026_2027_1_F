-- 05_pkg_load.sql   RUN AS: lf_app
-- Moves data from the raw staging table into the clean tables.
-- Uses BULK COLLECT (read 1000 rows at a time) and FORALL (write 1000 rows at once).
--
-- CLEANING DECISIONS (explain these in your report and demo):
--  1. Text fields: remove extra spaces, Title Case for city and category.   -> "pune " and "PUNE" become "Pune"
--  2. Date text may come in several formats; we try 4 formats.               -> unreadable date = REJECT "Bad date"
--  3. Year before 2000 (e.g. a 2-digit year read wrongly) = outlier          -> REJECT "Bad date"
--  4. Date in the future                                                     -> REJECT "Date in the future"
--  5. Missing item code / city / category (cannot identify the item)         -> REJECT
--  6. Duplicate item code (same item twice)                                  -> keep the FIRST, REJECT the others
--  7. Terminal written many ways (DOM, Dom, domestic, INTL...)               -> mapped to Domestic / International, else NULL
--  8. Missing description                                                    -> filled with "No description" (item is still useful)
--  9. Too-long text                                                          -> cut to the column size
-- 10. Rows outside the chosen date range are NOT errors: they are "out of scope" (we load 15-20k of 82k rows)
-- Rejected rows are never lost: they go to REJECTED_ROWS with the reason.

CREATE OR REPLACE PACKAGE pkg_load AS
  FUNCTION clean_name(p_text VARCHAR2) RETURN VARCHAR2;
  PROCEDURE load_reference;                                   -- airports + categories
  PROCEDURE load_found_items(p_date_from DATE, p_date_to DATE);
  PROCEDURE load_report;
END pkg_load;
/

CREATE OR REPLACE PACKAGE BODY pkg_load AS
  c_batch CONSTANT PLS_INTEGER := 1000;

  TYPE t_stg_tab  IS TABLE OF stg_found_items%ROWTYPE;
  TYPE t_item_tab IS TABLE OF found_items%ROWTYPE   INDEX BY PLS_INTEGER;
  TYPE t_rej_tab  IS TABLE OF rejected_rows%ROWTYPE INDEX BY PLS_INTEGER;
  TYPE t_id_map   IS TABLE OF NUMBER      INDEX BY VARCHAR2(100);
  TYPE t_seen_map IS TABLE OF PLS_INTEGER INDEX BY VARCHAR2(50);

  e_bulk_errors EXCEPTION;
  PRAGMA EXCEPTION_INIT(e_bulk_errors, -24381);

  g_rej   t_rej_tab;
  g_n_rej PLS_INTEGER := 0;

  FUNCTION clean_name(p_text VARCHAR2) RETURN VARCHAR2 IS
  BEGIN
    RETURN INITCAP(REGEXP_REPLACE(TRIM(p_text), '[[:space:]]+', ' '));
  END clean_name;

  FUNCTION parse_date(p_txt VARCHAR2) RETURN DATE IS
    TYPE t_fmt IS VARRAY(4) OF VARCHAR2(12);
    l_fmts t_fmt := t_fmt('DD-MM-YYYY', 'YYYY-MM-DD', 'DD/MM/YYYY', 'DD-MON-YYYY');
  BEGIN
    IF TRIM(p_txt) IS NULL THEN RETURN NULL; END IF;
    FOR i IN 1 .. l_fmts.COUNT LOOP
      BEGIN
        RETURN TO_DATE(TRIM(p_txt), l_fmts(i));
      EXCEPTION WHEN OTHERS THEN NULL;   -- this format did not fit, try the next one
      END;
    END LOOP;
    RETURN NULL;
  END parse_date;

  FUNCTION map_terminal(p_txt VARCHAR2) RETURN VARCHAR2 IS
    l_t VARCHAR2(50) := UPPER(TRIM(p_txt));
  BEGIN
    IF l_t IS NULL THEN RETURN NULL;
    ELSIF l_t LIKE 'DOM%' OR l_t = 'D' THEN RETURN 'Domestic';
    ELSIF l_t LIKE 'INT%' OR l_t = 'I' THEN RETURN 'International';
    ELSE RETURN NULL;
    END IF;
  END map_terminal;

  PROCEDURE add_reject_text(p_raw VARCHAR2, p_reason VARCHAR2) IS
  BEGIN
    g_n_rej := g_n_rej + 1;
    g_rej(g_n_rej).raw_line    := SUBSTR(p_raw, 1, 1000);
    g_rej(g_n_rej).reason      := SUBSTR(p_reason, 1, 200);
    g_rej(g_n_rej).rejected_at := SYSDATE;
  END add_reject_text;

  PROCEDURE add_reject(p_row stg_found_items%ROWTYPE, p_reason VARCHAR2) IS
  BEGIN
    add_reject_text(p_row.date_of_item_found || '|' || p_row.item_code || '|' || p_row.airport_city || '|' ||
                    p_row.terminal || '|' || p_row.item_category || '|' || p_row.item_description || '|' || p_row.note,
                    p_reason);
  END add_reject;

  PROCEDURE flush_rejects IS
  BEGIN
    IF g_n_rej > 0 THEN
      FORALL i IN 1 .. g_n_rej INSERT INTO rejected_rows VALUES g_rej(i);
      g_rej.DELETE; g_n_rej := 0;
    END IF;
  END flush_rejects;

  ----------------------------------------------------------------------------
  PROCEDURE load_reference IS
  BEGIN
    pkg_security.require_role('ADMIN');
    INSERT INTO airports (city_name)
      SELECT DISTINCT clean_name(s.airport_city) FROM stg_found_items s
       WHERE clean_name(s.airport_city) IS NOT NULL
         AND NOT EXISTS (SELECT 1 FROM airports a WHERE a.city_name = clean_name(s.airport_city));
    INSERT INTO item_categories (category_name)
      SELECT DISTINCT clean_name(s.item_category) FROM stg_found_items s
       WHERE clean_name(s.item_category) IS NOT NULL
         AND NOT EXISTS (SELECT 1 FROM item_categories c WHERE c.category_name = clean_name(s.item_category));
    -- Rule 5 at category level. Phones/cash inside other categories are caught by pkg_items.is_costly.
    UPDATE item_categories SET is_costly = 'Y'
     WHERE REGEXP_LIKE(category_name, 'costly|gold|white metal|cash|phone', 'i');
    COMMIT;
  END load_reference;

  ----------------------------------------------------------------------------
  PROCEDURE load_found_items(p_date_from DATE, p_date_to DATE) IS
    CURSOR c_stg IS SELECT * FROM stg_found_items;
    l_rows     t_stg_tab;
    l_items    t_item_tab;
    l_n_items  PLS_INTEGER;
    l_airports t_id_map;
    l_cats     t_id_map;
    l_seen     t_seen_map;
    l_total    PLS_INTEGER := 0;
    l_skipped  PLS_INTEGER := 0;
    l_loaded   PLS_INTEGER := 0;
    l_failed   PLS_INTEGER;
    l_code     VARCHAR2(50);
    l_city     VARCHAR2(100);
    l_cat      VARCHAR2(100);
    l_date     DATE;
  BEGIN
    pkg_security.require_role('ADMIN');
    IF p_date_from IS NULL OR p_date_to IS NULL OR p_date_from > p_date_to THEN
      RAISE_APPLICATION_ERROR(-20017, 'Give a valid date range, e.g. EXEC pkg_load.load_found_items(DATE ''2026-01-01'', DATE ''2026-05-31'');');
    END IF;
    pkg_security.g_loading := TRUE;           -- tell triggers not to run for the bulk load
    load_reference;
    DELETE FROM rejected_rows;                -- the report always describes the latest load

    FOR r IN (SELECT airport_id, city_name FROM airports)         LOOP l_airports(r.city_name)     := r.airport_id;  END LOOP;
    FOR r IN (SELECT category_id, category_name FROM item_categories) LOOP l_cats(r.category_name) := r.category_id; END LOOP;
    FOR r IN (SELECT item_code FROM found_items)                  LOOP l_seen(r.item_code)         := 1;             END LOOP;

    OPEN c_stg;
    LOOP
      FETCH c_stg BULK COLLECT INTO l_rows LIMIT c_batch;      -- BULK COLLECT: 1000 rows per trip
      EXIT WHEN l_rows.COUNT = 0;
      l_items.DELETE; l_n_items := 0;

      FOR i IN 1 .. l_rows.COUNT LOOP
        l_total := l_total + 1;
        l_code  := UPPER(TRIM(l_rows(i).item_code));
        l_city  := clean_name(l_rows(i).airport_city);
        l_cat   := clean_name(l_rows(i).item_category);
        l_date  := parse_date(l_rows(i).date_of_item_found);

        IF l_date IS NULL OR l_date < DATE '2000-01-01' THEN
          add_reject(l_rows(i), 'Bad date (missing, unreadable or before year 2000)');
        ELSIF l_date > TRUNC(SYSDATE) THEN
          add_reject(l_rows(i), 'Date in the future');
        ELSIF l_date < p_date_from OR l_date > p_date_to THEN
          l_skipped := l_skipped + 1;                           -- out of scope, not an error
        ELSIF l_code IS NULL OR LENGTH(l_code) > 20 THEN
          add_reject(l_rows(i), 'Missing or too long item code');
        ELSIF l_city IS NULL OR l_cat IS NULL THEN
          add_reject(l_rows(i), 'Missing airport city or item category');
        ELSIF NOT l_airports.EXISTS(l_city) OR NOT l_cats.EXISTS(l_cat) THEN
          add_reject(l_rows(i), 'Airport or category not found in reference tables');
        ELSIF l_seen.EXISTS(l_code) THEN
          add_reject(l_rows(i), 'Duplicate item code (first one kept)');
        ELSE
          l_seen(l_code) := 1;
          l_n_items := l_n_items + 1;
          l_items(l_n_items).item_code   := l_code;
          l_items(l_n_items).date_found  := l_date;
          l_items(l_n_items).airport_id  := l_airports(l_city);
          l_items(l_n_items).terminal    := map_terminal(l_rows(i).terminal);
          l_items(l_n_items).category_id := l_cats(l_cat);
          l_items(l_n_items).description := SUBSTR(NVL(TRIM(l_rows(i).item_description), 'No description'), 1, 400);
          l_items(l_n_items).note        := SUBSTR(TRIM(l_rows(i).note), 1, 400);
          l_items(l_n_items).photo_file  := l_code || '.jpg';
          l_items(l_n_items).status      := 'IN_STORAGE';
        END IF;
      END LOOP;

      IF l_n_items > 0 THEN
        l_failed := 0;
        BEGIN
          FORALL i IN 1 .. l_n_items SAVE EXCEPTIONS                -- FORALL: 1000 inserts in one call
            INSERT INTO found_items VALUES l_items(i);
        EXCEPTION
          WHEN e_bulk_errors THEN                                   -- some rows failed: keep them as rejects
            l_failed := SQL%BULK_EXCEPTIONS.COUNT;
            FOR j IN 1 .. l_failed LOOP
              add_reject_text(l_items(SQL%BULK_EXCEPTIONS(j).ERROR_INDEX).item_code,
                              'Insert failed: ' || SQLERRM(-SQL%BULK_EXCEPTIONS(j).ERROR_CODE));
            END LOOP;
        END;
        l_loaded := l_loaded + l_n_items - l_failed;
      END IF;
      flush_rejects;
      COMMIT;
    END LOOP;
    CLOSE c_stg;

    INSERT INTO audit_log (user_id, table_name, action, record_id, new_value)
    VALUES (pkg_security.current_user_id, 'FOUND_ITEMS', 'INSERT', 'BULK',
            'Bulk load ' || TO_CHAR(p_date_from, 'DD-MM-YYYY') || ' to ' || TO_CHAR(p_date_to, 'DD-MM-YYYY') ||
            ': ' || l_loaded || ' loaded, ' || l_skipped || ' out of scope');
    COMMIT;
    pkg_security.g_loading := FALSE;
    load_report;
  EXCEPTION
    WHEN OTHERS THEN
      pkg_security.g_loading := FALSE;
      IF c_stg%ISOPEN THEN CLOSE c_stg; END IF;
      ROLLBACK;
      RAISE;
  END load_found_items;

  ----------------------------------------------------------------------------
  PROCEDURE load_report IS
    l_stg NUMBER; l_loaded NUMBER; l_rej NUMBER; l_nodesc NUMBER; l_noterm NUMBER;
  BEGIN
    pkg_security.require_role('ADMIN');
    SELECT COUNT(*) INTO l_stg    FROM stg_found_items;
    SELECT COUNT(*) INTO l_loaded FROM found_items WHERE recorded_by IS NULL;
    SELECT COUNT(*) INTO l_rej    FROM rejected_rows;
    SELECT COUNT(*) INTO l_nodesc FROM found_items WHERE recorded_by IS NULL AND description = 'No description';
    SELECT COUNT(*) INTO l_noterm FROM found_items WHERE recorded_by IS NULL AND terminal IS NULL;
    DBMS_OUTPUT.PUT_LINE('================ LOAD REPORT ================');
    DBMS_OUTPUT.PUT_LINE('Rows in the raw file (staging)  : ' || l_stg);
    DBMS_OUTPUT.PUT_LINE('Loaded into FOUND_ITEMS         : ' || l_loaded);
    DBMS_OUTPUT.PUT_LINE('Rejected (kept in REJECTED_ROWS): ' || l_rej);
    DBMS_OUTPUT.PUT_LINE('Out of date range (not loaded)  : ' || (l_stg - l_loaded - l_rej));
    DBMS_OUTPUT.PUT_LINE('--- Rejected rows by reason ---');
    FOR r IN (SELECT reason, COUNT(*) n FROM rejected_rows GROUP BY reason ORDER BY n DESC) LOOP
      DBMS_OUTPUT.PUT_LINE(RPAD(r.reason, 60) || r.n);
    END LOOP;
    DBMS_OUTPUT.PUT_LINE('--- Repairs made on loaded rows ---');
    DBMS_OUTPUT.PUT_LINE('Missing description -> "No description": ' || l_nodesc);
    DBMS_OUTPUT.PUT_LINE('Terminal missing/unknown -> NULL       : ' || l_noterm);
    IF l_loaded < 10000 THEN
      DBMS_OUTPUT.PUT_LINE('WARNING: fewer than 10,000 rows loaded. The project needs at least 10,000. Widen the date range.');
    END IF;
    DBMS_OUTPUT.PUT_LINE('=============================================');
  END load_report;
END pkg_load;
/
SHOW ERRORS
