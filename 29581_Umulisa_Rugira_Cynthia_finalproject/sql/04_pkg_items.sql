-- 04_pkg_items.sql   RUN AS: lf_app
-- Found items: record, search, costly test, 90-day disposal rule.

CREATE OR REPLACE PACKAGE pkg_items AS
  c_unclaimed_days         CONSTANT PLS_INTEGER := 90;   -- RULE 7 (change here to change the rule)
  c_forecast_alert_factor  CONSTANT NUMBER      := 1.2;  -- warn when forecast > 120% of the usual week

  -- RULE 5 helper: 'Y' if the item is costly (costly category, or description says phone/cash/gold)
  FUNCTION is_costly(p_category_id NUMBER, p_description VARCHAR2) RETURN VARCHAR2;
  FUNCTION days_in_storage(p_item_id NUMBER) RETURN NUMBER;

  PROCEDURE record_found_item(p_item_code VARCHAR2, p_date_found DATE, p_city VARCHAR2,
                              p_terminal VARCHAR2, p_category VARCHAR2,
                              p_description VARCHAR2, p_note VARCHAR2 DEFAULT NULL);
  PROCEDURE search_items(p_city VARCHAR2 DEFAULT NULL, p_category VARCHAR2 DEFAULT NULL,
                         p_date_from DATE DEFAULT NULL);
  PROCEDURE mark_for_disposal(p_city VARCHAR2);
END pkg_items;
/

CREATE OR REPLACE PACKAGE BODY pkg_items AS

  FUNCTION is_costly(p_category_id NUMBER, p_description VARCHAR2) RETURN VARCHAR2 IS
    l_flag CHAR(1);
  BEGIN
    SELECT is_costly INTO l_flag FROM item_categories WHERE category_id = p_category_id;
    IF l_flag = 'Y' THEN RETURN 'Y'; END IF;
    -- whole words only, so "headphones" is NOT a phone
    IF REGEXP_LIKE(p_description, '(^|[^a-z])(mobile phone|smartphone|iphone|phone|cash|gold)([^a-z]|$)', 'i') THEN
      RETURN 'Y';
    END IF;
    RETURN 'N';
  EXCEPTION
    WHEN NO_DATA_FOUND THEN RETURN 'N';
  END is_costly;

  FUNCTION days_in_storage(p_item_id NUMBER) RETURN NUMBER IS
    l_days NUMBER;
  BEGIN
    SELECT TRUNC(SYSDATE) - date_found INTO l_days FROM found_items WHERE item_id = p_item_id;
    RETURN l_days;
  EXCEPTION
    WHEN NO_DATA_FOUND THEN RETURN NULL;
  END days_in_storage;

  PROCEDURE record_found_item(p_item_code VARCHAR2, p_date_found DATE, p_city VARCHAR2,
                              p_terminal VARCHAR2, p_category VARCHAR2,
                              p_description VARCHAR2, p_note VARCHAR2 DEFAULT NULL) IS
    l_airport NUMBER; l_cat NUMBER; l_id NUMBER; l_term VARCHAR2(15);
  BEGIN
    pkg_security.require_role('OFFICER', 'ADMIN');
    BEGIN
      SELECT airport_id INTO l_airport FROM airports WHERE UPPER(city_name) = UPPER(TRIM(p_city));
    EXCEPTION WHEN NO_DATA_FOUND THEN
      RAISE_APPLICATION_ERROR(-20001, 'Rule 1: unknown airport city: ' || p_city);
    END;
    BEGIN
      SELECT category_id INTO l_cat FROM item_categories WHERE UPPER(category_name) = UPPER(TRIM(p_category));
    EXCEPTION WHEN NO_DATA_FOUND THEN
      RAISE_APPLICATION_ERROR(-20001, 'Rule 1: unknown item category: ' || p_category);
    END;
    pkg_security.require_own_airport(l_airport);                         -- rule 6
    IF p_item_code IS NULL OR p_date_found IS NULL THEN
      RAISE_APPLICATION_ERROR(-20001, 'Rule 1: item code and date found are required.');
    END IF;
    IF p_date_found > TRUNC(SYSDATE) THEN                                 -- rule 1
      RAISE_APPLICATION_ERROR(-20001, 'Rule 1: the date found cannot be in the future.');
    END IF;
    l_term := CASE UPPER(TRIM(p_terminal)) WHEN 'DOMESTIC' THEN 'Domestic' WHEN 'INTERNATIONAL' THEN 'International' END;
    IF p_terminal IS NOT NULL AND l_term IS NULL THEN
      RAISE_APPLICATION_ERROR(-20001, 'Rule 1: terminal must be Domestic or International.');
    END IF;
    INSERT INTO found_items (item_code, date_found, airport_id, terminal, category_id,
                             description, note, photo_file, status, recorded_by)
    VALUES (UPPER(TRIM(p_item_code)), TRUNC(p_date_found), l_airport, l_term, l_cat,
            SUBSTR(NVL(p_description, 'No description'), 1, 400), SUBSTR(p_note, 1, 400),
            UPPER(TRIM(p_item_code)) || '.jpg', 'IN_STORAGE', pkg_security.current_user_id)
    RETURNING item_id INTO l_id;
    COMMIT;
    DBMS_OUTPUT.PUT_LINE('Item recorded: id ' || l_id || ', code ' || UPPER(TRIM(p_item_code)) || ' at ' || p_city);
  EXCEPTION
    WHEN DUP_VAL_ON_INDEX THEN
      RAISE_APPLICATION_ERROR(-20017, 'Item code ' || p_item_code || ' already exists.');
  END record_found_item;

  PROCEDURE search_items(p_city VARCHAR2 DEFAULT NULL, p_category VARCHAR2 DEFAULT NULL,
                         p_date_from DATE DEFAULT NULL) IS
    l_n PLS_INTEGER := 0;
    CURSOR c_items IS
      SELECT f.item_id, f.item_code, f.date_found, a.city_name, c.category_name,
             f.terminal, f.description
        FROM found_items f
        JOIN airports a        ON a.airport_id  = f.airport_id
        JOIN item_categories c ON c.category_id = f.category_id
       WHERE f.status IN ('IN_STORAGE', 'MATCHED')
         AND (p_city IS NULL     OR UPPER(a.city_name)     = UPPER(TRIM(p_city)))
         AND (p_category IS NULL OR UPPER(c.category_name) = UPPER(TRIM(p_category)))
         AND (p_date_from IS NULL OR f.date_found >= p_date_from)
       ORDER BY f.date_found DESC
       FETCH FIRST 15 ROWS ONLY;
  BEGIN
    pkg_security.require_role('PASSENGER', 'OFFICER', 'ADMIN');
    DBMS_OUTPUT.PUT_LINE('--- Found items (newest 15) ---');
    DBMS_OUTPUT.PUT_LINE(RPAD('ID', 8) || RPAD('CODE', 14) || RPAD('DATE', 12) || RPAD('CITY', 14) ||
                         RPAD('CATEGORY', 24) || 'DESCRIPTION');
    FOR r IN c_items LOOP
      l_n := l_n + 1;
      DBMS_OUTPUT.PUT_LINE(RPAD(r.item_id, 8) || RPAD(r.item_code, 14) || RPAD(TO_CHAR(r.date_found, 'DD-MM-YYYY'), 12) ||
                           RPAD(r.city_name, 14) || RPAD(SUBSTR(r.category_name, 1, 22), 24) || SUBSTR(r.description, 1, 50));
    END LOOP;
    IF l_n = 0 THEN DBMS_OUTPUT.PUT_LINE('No items found for these filters.'); END IF;
  END search_items;

  -- RULE 7: items in storage for more than 90 days become FOR_DISPOSAL (cannot be matched or claimed)
  PROCEDURE mark_for_disposal(p_city VARCHAR2) IS
    l_airport NUMBER; l_n PLS_INTEGER;
  BEGIN
    pkg_security.require_role('OFFICER', 'ADMIN');
    IF p_city IS NULL THEN
      RAISE_APPLICATION_ERROR(-20017, 'Give the airport city, e.g. EXEC pkg_items.mark_for_disposal(''Pune'');');
    END IF;
    BEGIN
      SELECT airport_id INTO l_airport FROM airports WHERE UPPER(city_name) = UPPER(TRIM(p_city));
    EXCEPTION WHEN NO_DATA_FOUND THEN
      RAISE_APPLICATION_ERROR(-20001, 'Rule 1: unknown airport city: ' || p_city);
    END;
    pkg_security.require_own_airport(l_airport);
    UPDATE found_items SET status = 'FOR_DISPOSAL'
     WHERE airport_id = l_airport AND status = 'IN_STORAGE'
       AND TRUNC(SYSDATE) - date_found > c_unclaimed_days;
    l_n := SQL%ROWCOUNT;
    COMMIT;
    DBMS_OUTPUT.PUT_LINE(l_n || ' unclaimed item(s) older than ' || c_unclaimed_days || ' days at ' || p_city || ' marked FOR_DISPOSAL.');
  END mark_for_disposal;
END pkg_items;
/
SHOW ERRORS
