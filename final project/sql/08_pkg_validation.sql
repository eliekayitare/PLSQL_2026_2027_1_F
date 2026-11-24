-- Business rules 1, 2 and 4 as PL/SQL. Each broken rule raises its own custom exception
-- with a clear message that contains the offending value.
-- Assumes the session decimal separator is '.', so run: ALTER SESSION SET NLS_NUMERIC_CHARACTERS='.,';

CREATE OR REPLACE PACKAGE pkg_validation AS
  e_date_missing     EXCEPTION;   -- rule 1: valid date
  e_date_incomplete  EXCEPTION;
  e_date_too_old     EXCEPTION;
  e_date_future      EXCEPTION;
  e_coord_missing    EXCEPTION;   -- rule 2: coordinates inside Rwanda
  e_coord_outside    EXCEPTION;
  e_duplicate        EXCEPTION;   -- rule 3: used in Step 5 for single inserts
  e_unknown_species  EXCEPTION;   -- rule 4: known species
  PRAGMA EXCEPTION_INIT(e_date_missing,    -20101);
  PRAGMA EXCEPTION_INIT(e_date_incomplete, -20102);
  PRAGMA EXCEPTION_INIT(e_date_too_old,    -20103);
  PRAGMA EXCEPTION_INIT(e_date_future,     -20104);
  PRAGMA EXCEPTION_INIT(e_coord_missing,   -20111);
  PRAGMA EXCEPTION_INIT(e_coord_outside,   -20112);
  PRAGMA EXCEPTION_INIT(e_unknown_species, -20121);
  PRAGMA EXCEPTION_INIT(e_duplicate,       -20131);

  TYPE t_limits IS RECORD (
    lat_min NUMBER, lat_max NUMBER, lon_min NUMBER, lon_max NUMBER, min_year NUMBER);

  FUNCTION  get_limits RETURN t_limits;
  FUNCTION  parse_event_date(p_raw IN VARCHAR2, p_limits IN t_limits) RETURN DATE;
  PROCEDURE check_coordinates(p_lat_raw IN VARCHAR2, p_lon_raw IN VARCHAR2,
                              p_limits  IN t_limits,
                              p_lat OUT NUMBER, p_lon OUT NUMBER);
  FUNCTION  find_species_id(p_species_name IN VARCHAR2) RETURN NUMBER;
  PROCEDURE check_species(p_species_id IN NUMBER, p_species_name IN VARCHAR2);
  FUNCTION  rule_code_of(p_sqlcode IN NUMBER) RETURN VARCHAR2;
  FUNCTION  clean_message(p_sqlerrm IN VARCHAR2) RETURN VARCHAR2;
END pkg_validation;
/

CREATE OR REPLACE PACKAGE BODY pkg_validation AS

  -- get_limits: reads the adjustable limits from rule_parameters. Nothing is cached,
  -- so an UPDATE of a limit is used by the next call.
  FUNCTION get_limits RETURN t_limits IS
    l_lim t_limits;
  BEGIN
    SELECT MAX(CASE param_name WHEN 'LAT_MIN'        THEN TO_NUMBER(param_value) END),
           MAX(CASE param_name WHEN 'LAT_MAX'        THEN TO_NUMBER(param_value) END),
           MAX(CASE param_name WHEN 'LON_MIN'        THEN TO_NUMBER(param_value) END),
           MAX(CASE param_name WHEN 'LON_MAX'        THEN TO_NUMBER(param_value) END),
           MAX(CASE param_name WHEN 'MIN_EVENT_YEAR' THEN TO_NUMBER(param_value) END)
      INTO l_lim.lat_min, l_lim.lat_max, l_lim.lon_min, l_lim.lon_max, l_lim.min_year
      FROM rule_parameters
     WHERE param_name IN ('LAT_MIN','LAT_MAX','LON_MIN','LON_MAX','MIN_EVENT_YEAR');

    IF l_lim.lat_min IS NULL OR l_lim.lat_max IS NULL OR l_lim.lon_min IS NULL
       OR l_lim.lon_max IS NULL OR l_lim.min_year IS NULL THEN
      RAISE_APPLICATION_ERROR(-20190,
        'rule_parameters is missing LAT_MIN, LAT_MAX, LON_MIN, LON_MAX or MIN_EVENT_YEAR');
    END IF;
    RETURN l_lim;
  END get_limits;

  -- parse_event_date (rule 1): turns raw GBIF text into a DATE or raises a date exception.
  -- Accepts YYYY-MM-DD, optionally followed by a time (T...). The time part is dropped.
  FUNCTION parse_event_date(p_raw IN VARCHAR2, p_limits IN t_limits) RETURN DATE IS
    l_raw  VARCHAR2(200) := TRIM(p_raw);
    l_date DATE;
  BEGIN
    IF l_raw IS NULL THEN
      RAISE_APPLICATION_ERROR(-20101, 'Sighting date is missing');
    ELSIF INSTR(l_raw, '/') > 0 THEN
      RAISE_APPLICATION_ERROR(-20102, 'Sighting date is a range, not a single day: ' || l_raw);
    ELSIF REGEXP_LIKE(l_raw, '^[0-9]{4}(-[0-9]{2})?$') THEN
      RAISE_APPLICATION_ERROR(-20102, 'Sighting date is incomplete (no day): ' || l_raw);
    ELSIF NOT REGEXP_LIKE(l_raw, '^[0-9]{4}-[0-9]{2}-[0-9]{2}(T.*)?$') THEN
      RAISE_APPLICATION_ERROR(-20101, 'Sighting date is not readable: ' || l_raw);
    END IF;

    BEGIN
      l_date := TO_DATE(SUBSTR(l_raw, 1, 10), 'YYYY-MM-DD');
    EXCEPTION
      WHEN OTHERS THEN
        RAISE_APPLICATION_ERROR(-20101, 'Sighting date is not a real calendar date: ' || l_raw);
    END;

    IF TO_NUMBER(TO_CHAR(l_date, 'YYYY')) < p_limits.min_year THEN
      RAISE_APPLICATION_ERROR(-20103, 'Sighting date ' || l_raw
                              || ' is before the earliest accepted year ' || p_limits.min_year);
    END IF;
    IF l_date > TRUNC(SYSDATE) THEN
      RAISE_APPLICATION_ERROR(-20104, 'Sighting date ' || l_raw || ' is in the future');
    END IF;
    RETURN l_date;
  END parse_event_date;

  -- check_coordinates (rule 2): converts raw text to numbers and checks the Rwanda box.
  PROCEDURE check_coordinates(p_lat_raw IN VARCHAR2, p_lon_raw IN VARCHAR2,
                              p_limits  IN t_limits,
                              p_lat OUT NUMBER, p_lon OUT NUMBER) IS
  BEGIN
    IF TRIM(p_lat_raw) IS NULL OR TRIM(p_lon_raw) IS NULL THEN
      RAISE_APPLICATION_ERROR(-20111, 'Latitude or longitude is missing');
    END IF;

    BEGIN
      p_lat := TO_NUMBER(TRIM(p_lat_raw));
      p_lon := TO_NUMBER(TRIM(p_lon_raw));
    EXCEPTION
      WHEN OTHERS THEN
        RAISE_APPLICATION_ERROR(-20111, 'Latitude or longitude is not a number: '
                                || p_lat_raw || ', ' || p_lon_raw);
    END;

    IF p_lat NOT BETWEEN p_limits.lat_min AND p_limits.lat_max
       OR p_lon NOT BETWEEN p_limits.lon_min AND p_limits.lon_max THEN
      RAISE_APPLICATION_ERROR(-20112, 'Coordinates (' || p_lat || ', ' || p_lon
          || ') are outside Rwanda (latitude ' || p_limits.lat_min || ' to ' || p_limits.lat_max
          || ', longitude ' || p_limits.lon_min || ' to ' || p_limits.lon_max || ')');
    END IF;
  END check_coordinates;

  -- find_species_id: looks a species name up in the species table (case/space-insensitive).
  -- Returns NULL if it is not there.
  FUNCTION find_species_id(p_species_name IN VARCHAR2) RETURN NUMBER IS
    l_id species.species_id%TYPE;
  BEGIN
    SELECT species_id INTO l_id
      FROM species
     WHERE name_normalized = UPPER(TRIM(p_species_name));
    RETURN l_id;
  EXCEPTION
    WHEN NO_DATA_FOUND THEN RETURN NULL;
  END find_species_id;

  -- check_species (rule 4): raises -20121 when no species id was found for the record.
  PROCEDURE check_species(p_species_id IN NUMBER, p_species_name IN VARCHAR2) IS
  BEGIN
    IF p_species_id IS NULL THEN
      IF TRIM(p_species_name) IS NULL THEN
        RAISE_APPLICATION_ERROR(-20121,
          'No species name: the record is identified only above species level');
      ELSE
        RAISE_APPLICATION_ERROR(-20121,
          'Species name not found in the species table: ' || p_species_name);
      END IF;
    END IF;
  END check_species;

  -- rule_code_of: maps an error number to the code stored in rejection_log.rule_code.
  FUNCTION rule_code_of(p_sqlcode IN NUMBER) RETURN VARCHAR2 IS
  BEGIN
    RETURN CASE p_sqlcode
             WHEN -20101 THEN 'DATE_MISSING'
             WHEN -20102 THEN 'DATE_INCOMPLETE'
             WHEN -20103 THEN 'DATE_TOO_OLD'
             WHEN -20104 THEN 'DATE_FUTURE'
             WHEN -20111 THEN 'COORD_MISSING'
             WHEN -20112 THEN 'COORD_OUTSIDE'
             WHEN -20121 THEN 'UNKNOWN_SPECIES'
             WHEN -20131 THEN 'DUPLICATE'
             ELSE 'LOAD_ERROR'
           END;
  END rule_code_of;

  -- clean_message: removes the "ORA-20101: " prefix from SQLERRM.
  FUNCTION clean_message(p_sqlerrm IN VARCHAR2) RETURN VARCHAR2 IS
  BEGIN
    RETURN SUBSTR(REGEXP_REPLACE(p_sqlerrm, '^ORA-[0-9]{5}: ', ''), 1, 500);
  END clean_message;

END pkg_validation;
/