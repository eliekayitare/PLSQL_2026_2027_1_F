-- PKG_RESOLVE: turns the words a user typed into ids. Places: official sector names first, then nicknames (sector_alias).
-- Activities: exact name, then all words found in the name. Problems raise coded errors (E002..E005, E007).
CREATE OR REPLACE PACKAGE pkg_resolve AS
  TYPE t_ids IS TABLE OF NUMBER INDEX BY PLS_INTEGER;
  FUNCTION norm_key(p_text IN VARCHAR2) RETURN VARCHAR2 DETERMINISTIC;
  PROCEDURE resolve_sector(p_place IN VARCHAR2, p_district IN VARCHAR2, p_sector_id OUT NUMBER);
  PROCEDURE resolve_activity(p_text IN VARCHAR2, p_activity_id IN VARCHAR2, p_id OUT VARCHAR2);
END pkg_resolve;
/
CREATE OR REPLACE PACKAGE BODY pkg_resolve AS
  FUNCTION norm_key(p_text IN VARCHAR2) RETURN VARCHAR2 DETERMINISTIC IS
  BEGIN
    RETURN REGEXP_REPLACE(
             TRANSLATE(LOWER(p_text),
                       UNISTR('\00E9\00E8\00EA\00EB\00E0\00E2\00EE\00EF\00F4\00F9\00FB\00E7'),
                       'eeeeaaiiouuc'),
             '[^a-z0-9]', '');
  END norm_key;

  FUNCTION sector_list(p_ids IN t_ids) RETURN JSON_ARRAY_T IS
    a JSON_ARRAY_T := JSON_ARRAY_T();
    o JSON_OBJECT_T;
    v_name sector.sector_name%TYPE; v_dist district.district_name%TYPE;
  BEGIN
    FOR i IN 1 .. LEAST(p_ids.COUNT, 15) LOOP
      SELECT s.sector_name, d.district_name INTO v_name, v_dist
        FROM sector s JOIN district d ON d.district_id = s.district_id
       WHERE s.sector_id = p_ids(i);
      o := JSON_OBJECT_T();
      o.put('sector_id', p_ids(i)); o.put('sector', v_name); o.put('district', v_dist);
      a.append(o);
    END LOOP;
    RETURN a;
  END sector_list;

  PROCEDURE resolve_sector(p_place IN VARCHAR2, p_district IN VARCHAR2, p_sector_id OUT NUMBER) IS
    v_key  VARCHAR2(200) := norm_key(p_place);
    v_dkey VARCHAR2(200) := norm_key(p_district);
    v_ids  t_ids;
  BEGIN
    IF v_key IS NULL THEN pkg_errors.raise_app('E007'); END IF;
    SELECT s.sector_id BULK COLLECT INTO v_ids
      FROM sector s JOIN district d ON d.district_id = s.district_id
     WHERE norm_key(s.sector_name) = v_key
       AND (v_dkey IS NULL OR norm_key(d.district_name) = v_dkey)
     ORDER BY s.sector_id;
    IF v_ids.COUNT = 0 THEN
      SELECT x.sector_id BULK COLLECT INTO v_ids
        FROM (SELECT DISTINCT a.sector_id
                FROM sector_alias a
                JOIN sector s ON s.sector_id = a.sector_id
                JOIN district d ON d.district_id = s.district_id
               WHERE a.alias_key = v_key
                 AND (v_dkey IS NULL OR norm_key(d.district_name) = v_dkey)) x
       ORDER BY x.sector_id;
    END IF;
    IF v_ids.COUNT = 1 THEN
      p_sector_id := v_ids(1);
      RETURN;
    ELSIF v_ids.COUNT > 1 THEN
      pkg_errors.raise_app('E003', sector_list(v_ids));
    END IF;
    -- nothing matched: a district name alone gives the list of its sectors
    IF v_dkey IS NULL THEN
      SELECT s.sector_id BULK COLLECT INTO v_ids
        FROM sector s JOIN district d ON d.district_id = s.district_id
       WHERE norm_key(d.district_name) = v_key
       ORDER BY s.sector_id;
      IF v_ids.COUNT > 0 THEN pkg_errors.raise_app('E003', sector_list(v_ids)); END IF;
    END IF;
    pkg_errors.raise_app('E002');
  END resolve_sector;

  PROCEDURE resolve_activity(p_text IN VARCHAR2, p_activity_id IN VARCHAR2, p_id OUT VARCHAR2) IS
    v_key VARCHAR2(300) := norm_key(p_text);
    TYPE t_vc IS TABLE OF VARCHAR2(100) INDEX BY PLS_INTEGER;
    v_tok t_vc; v_tmp VARCHAR2(100); v_n PLS_INTEGER := 0; v_i PLS_INTEGER := 1;
    v_hit t_vc; v_ok BOOLEAN; a JSON_ARRAY_T; o JSON_OBJECT_T;
    v_name activity.activity_name%TYPE; v_scale activity.scale_code%TYPE;
    v_typ activity.typical_kw%TYPE; v_peak activity.peak_kw%TYPE;
  BEGIN
    IF p_activity_id IS NOT NULL THEN
      BEGIN
        SELECT activity_id INTO p_id FROM activity WHERE activity_id = p_activity_id;
      EXCEPTION WHEN NO_DATA_FOUND THEN pkg_errors.raise_app('E004');
      END;
      RETURN;
    END IF;
    IF v_key IS NULL THEN pkg_errors.raise_app('E007'); END IF;
    -- 1) exact name
    SELECT activity_id BULK COLLECT INTO v_hit FROM activity WHERE norm_key(activity_name) = v_key ORDER BY activity_id;
    IF v_hit.COUNT = 1 THEN p_id := v_hit(1); RETURN; END IF;
    v_hit.DELETE;
    -- 2) every word of the text appears in the name
    LOOP
      v_tmp := REGEXP_SUBSTR(LOWER(p_text), '[a-z0-9]+', 1, v_i);
      EXIT WHEN v_tmp IS NULL;
      v_i := v_i + 1;
      IF v_tmp NOT IN ('a','an','the','of','for','and','my','our','in','to','with') THEN
        IF LENGTH(v_tmp) > 3 AND SUBSTR(v_tmp, -1) = 's' THEN v_tmp := SUBSTR(v_tmp, 1, LENGTH(v_tmp) - 1); END IF;
        v_n := v_n + 1; v_tok(v_n) := v_tmp;
      END IF;
    END LOOP;
    IF v_n = 0 THEN pkg_errors.raise_app('E004'); END IF;
    FOR r IN (SELECT activity_id, LOWER(activity_name) AS nm FROM activity ORDER BY activity_id) LOOP
      v_ok := TRUE;
      FOR k IN 1 .. v_n LOOP
        IF INSTR(r.nm, v_tok(k)) = 0 THEN v_ok := FALSE; EXIT; END IF;
      END LOOP;
      IF v_ok THEN v_hit(v_hit.COUNT + 1) := r.activity_id; END IF;
    END LOOP;
    IF v_hit.COUNT = 0 THEN pkg_errors.raise_app('E004'); END IF;
    IF v_hit.COUNT = 1 THEN p_id := v_hit(1); RETURN; END IF;
    a := JSON_ARRAY_T();
    FOR k IN 1 .. LEAST(v_hit.COUNT, 8) LOOP
      SELECT activity_name, scale_code, typical_kw, peak_kw INTO v_name, v_scale, v_typ, v_peak
        FROM activity WHERE activity_id = v_hit(k);
      o := JSON_OBJECT_T();
      o.put('activity_id', v_hit(k)); o.put('activity', v_name); o.put('scale', v_scale);
      o.put('typical_kw', v_typ); o.put('peak_kw', v_peak);
      a.append(o);
    END LOOP;
    pkg_errors.raise_app('E005', a);
  END resolve_activity;
END pkg_resolve;
/
SHOW ERRORS
