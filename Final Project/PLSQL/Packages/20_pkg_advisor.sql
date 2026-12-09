-- PKG_ADVISOR: the approved functions the AI chooses from. This file holds tool 1: check_activity_at_place.
-- The function never raises to the caller: it returns one JSON text, either status OK (with verdict) or status ERROR (with a friendly message).
-- Rules used (proposal 1-4 of the capability catalogue):
--   zoning: Permitted / Conditional / Prohibited from v_sector_group_verdict
--   power : station OVER -> condition STATION_OVER (never a plain NO from power)
--           else peak_kw <= safe_single_load_kw -> fits, <= headroom_kw -> tight (condition), above -> exceeds (blocks)
--   verdict: NO if any BLOCKS reason, else CONDITIONAL if any CONDITION reason, else YES
CREATE OR REPLACE PACKAGE pkg_advisor AS
  FUNCTION check_activity_at_place(p_place IN VARCHAR2,
                                   p_district IN VARCHAR2 DEFAULT NULL,
                                   p_activity IN VARCHAR2 DEFAULT NULL,
                                   p_activity_id IN VARCHAR2 DEFAULT NULL,
                                   p_user_text IN VARCHAR2 DEFAULT NULL) RETURN CLOB;
END pkg_advisor;
/
CREATE OR REPLACE PACKAGE BODY pkg_advisor AS
  TYPE t_codes IS TABLE OF VARCHAR2(30) INDEX BY PLS_INTEGER;

  PROCEDURE add_code(p_list IN OUT NOCOPY t_codes, p_code IN VARCHAR2) IS
  BEGIN
    p_list(p_list.COUNT + 1) := p_code;
  END add_code;

  FUNCTION check_activity_at_place(p_place IN VARCHAR2,
                                   p_district IN VARCHAR2 DEFAULT NULL,
                                   p_activity IN VARCHAR2 DEFAULT NULL,
                                   p_activity_id IN VARCHAR2 DEFAULT NULL,
                                   p_user_text IN VARCHAR2 DEFAULT NULL) RETURN CLOB IS
    c_tool CONSTANT VARCHAR2(60) := 'check_activity_at_place';
    v_req NUMBER; v_enabled CHAR(1);
    v_sector NUMBER; v_sname sector.sector_name%TYPE; v_dname district.district_name%TYPE;
    v_act VARCHAR2(50); v_aname activity.activity_name%TYPE; v_group activity.zoning_group_code%TYPE;
    v_typ activity.typical_kw%TYPE; v_peak activity.peak_kw%TYPE;
    v_zstatus VARCHAR2(20); v_zones VARCHAR2(500); v_cond VARCHAR2(2000); v_zconf VARCHAR2(100);
    v_run NUMBER; v_stid NUMBER; v_stname station.station_name%TYPE; v_ststatus VARCHAR2(50);
    v_load NUMBER; v_head NUMBER; v_safe NUMBER;
    v_reasons t_codes; v_notes t_codes;
    v_blocks BOOLEAN := FALSE; v_conds BOOLEAN := FALSE; v_effect app_reason.effect%TYPE;
    v_verdict VARCHAR2(12);
    j JSON_OBJECT_T := JSON_OBJECT_T(); o JSON_OBJECT_T; arr JSON_ARRAY_T;
    v_text CLOB; v_err JSON_OBJECT_T; v_code VARCHAR2(10); v_msg VARCHAR2(4000); v_internal VARCHAR2(4000);
    v_params JSON_OBJECT_T := JSON_OBJECT_T();
  BEGIN
    v_params.put('place', p_place);
    IF p_district IS NOT NULL THEN v_params.put('district', p_district); END IF;
    IF p_activity IS NOT NULL THEN v_params.put('activity', p_activity); END IF;
    IF p_activity_id IS NOT NULL THEN v_params.put('activity_id', p_activity_id); END IF;
    v_req := pkg_errors.log_start(p_user_text, c_tool, v_params.to_string);

    -- tool switched on?
    BEGIN
      SELECT enabled INTO v_enabled FROM ai_tool WHERE tool_name = c_tool;
    EXCEPTION WHEN NO_DATA_FOUND THEN v_enabled := 'N';
    END;
    IF v_enabled <> 'Y' THEN pkg_errors.raise_app('E012'); END IF;

    -- resolve words to ids
    IF p_activity IS NULL AND p_activity_id IS NULL THEN pkg_errors.raise_app('E007'); END IF;
    pkg_resolve.resolve_sector(p_place, p_district, v_sector);
    pkg_resolve.resolve_activity(p_activity, p_activity_id, v_act);

    SELECT s.sector_name, d.district_name INTO v_sname, v_dname
      FROM sector s JOIN district d ON d.district_id = s.district_id WHERE s.sector_id = v_sector;
    SELECT activity_name, zoning_group_code, typical_kw, peak_kw INTO v_aname, v_group, v_typ, v_peak
      FROM activity WHERE activity_id = v_act;

    -- gate 1: zoning
    BEGIN
      SELECT status, allowed_in_zones INTO v_zstatus, v_zones
        FROM v_sector_group_verdict WHERE sector_id = v_sector AND zoning_group_code = v_group;
    EXCEPTION WHEN NO_DATA_FOUND THEN pkg_errors.raise_app('E008');
    END;
    IF v_zstatus = 'Conditional' THEN
      SELECT LISTAGG(DISTINCT zr.condition_text, '; ') WITHIN GROUP (ORDER BY zr.condition_text) INTO v_cond
        FROM sector_zone sz
        JOIN zone_rule zr ON zr.zone_code = sz.zone_code AND zr.zoning_group_code = v_group
                         AND zr.rule_status = 'Conditional'
       WHERE sz.sector_id = v_sector;
    END IF;
    add_code(v_reasons, 'ZONING_' || UPPER(v_zstatus));
    BEGIN
      SELECT confidence INTO v_zconf FROM sector_zoning WHERE sector_id = v_sector;
    EXCEPTION WHEN NO_DATA_FOUND THEN v_zconf := NULL;
    END;

    -- gate 2: power
    SELECT MAX(run_id) INTO v_run FROM model_run;
    BEGIN
      SELECT ss.station_id, st.station_name, r.status, r.loading_pct, r.headroom_kw, r.safe_single_load_kw
        INTO v_stid, v_stname, v_ststatus, v_load, v_head, v_safe
        FROM sector_station ss
        JOIN station st ON st.station_id = ss.station_id
        JOIN station_load_result r ON r.station_id = ss.station_id AND r.run_id = v_run
       WHERE ss.sector_id = v_sector;
    EXCEPTION WHEN NO_DATA_FOUND THEN pkg_errors.raise_app('E009');
    END;
    IF v_ststatus = 'OVER' THEN
      add_code(v_reasons, 'STATION_OVER');
    ELSE
      IF v_peak <= v_safe THEN add_code(v_reasons, 'POWER_FITS');
      ELSIF v_peak <= v_head THEN add_code(v_reasons, 'POWER_TIGHT');
      ELSE add_code(v_reasons, 'POWER_EXCEEDS');
      END IF;
      IF v_ststatus = 'RED' THEN add_code(v_reasons, 'STATION_RED'); END IF;
    END IF;

    -- verdict from the effect of each reason
    FOR i IN 1 .. v_reasons.COUNT LOOP
      SELECT effect INTO v_effect FROM app_reason WHERE reason_code = v_reasons(i);
      IF v_effect = 'BLOCKS' THEN v_blocks := TRUE; ELSIF v_effect = 'CONDITION' THEN v_conds := TRUE; END IF;
    END LOOP;
    v_verdict := CASE WHEN v_blocks THEN 'NO' WHEN v_conds THEN 'CONDITIONAL' ELSE 'YES' END;

    -- notices
    add_code(v_notes, 'N001'); add_code(v_notes, 'N002'); add_code(v_notes, 'N003');
    IF LOWER(v_zconf) = 'low' THEN add_code(v_notes, 'N004'); END IF;
    IF v_ststatus = 'OVER' THEN add_code(v_notes, 'N005'); END IF;
    add_code(v_notes, 'N006'); add_code(v_notes, 'N007');

    -- build the answer
    j.put('status', 'OK');
    j.put('tool', c_tool);
    j.put('verdict', v_verdict);
    o := JSON_OBJECT_T();
    o.put('sector_id', v_sector); o.put('sector', v_sname); o.put('district', v_dname);
    j.put('place', o);
    o := JSON_OBJECT_T();
    o.put('activity_id', v_act); o.put('activity', v_aname);
    o.put('typical_kw', v_typ); o.put('peak_kw', v_peak);
    j.put('activity', o);
    o := JSON_OBJECT_T();
    o.put('zoning_group', v_group); o.put('status', v_zstatus);
    IF v_zones IS NOT NULL THEN o.put('allowed_in_zones', v_zones); END IF;
    IF v_cond IS NOT NULL THEN o.put('condition', v_cond); END IF;
    j.put('zoning', o);
    o := JSON_OBJECT_T();
    o.put('station_id', v_stid); o.put('station', v_stname); o.put('station_status', v_ststatus);
    o.put('loading_pct', v_load); o.put('headroom_kw', v_head); o.put('safe_single_load_kw', v_safe);
    o.put('model_run_id', v_run);
    j.put('power', o);
    arr := JSON_ARRAY_T();
    FOR i IN 1 .. v_reasons.COUNT LOOP
      o := JSON_OBJECT_T();
      o.put('code', v_reasons(i));
      FOR r IN (SELECT effect, meaning FROM app_reason WHERE reason_code = v_reasons(i)) LOOP
        o.put('effect', r.effect); o.put('meaning', r.meaning);
      END LOOP;
      arr.append(o);
    END LOOP;
    j.put('reasons', arr);
    arr := JSON_ARRAY_T();
    FOR i IN 1 .. v_notes.COUNT LOOP
      FOR r IN (SELECT notice_code, message FROM app_notice WHERE notice_code = v_notes(i)) LOOP
        o := JSON_OBJECT_T(); o.put('code', r.notice_code); o.put('message', r.message); arr.append(o);
      END LOOP;
    END LOOP;
    j.put('notices', arr);
    j.put('request_id', v_req);
    v_text := j.to_clob;
    pkg_errors.log_finish(v_req, 'OK', v_verdict, NULL, NULL, v_text);
    RETURN v_text;
  EXCEPTION
    WHEN pkg_errors.e_app THEN
      v_msg := SQLERRM;
      v_code := pkg_errors.code_of(v_msg);
      v_err := pkg_errors.error_result(v_code, v_req);
      v_text := v_err.to_clob;
      pkg_errors.log_finish(v_req, 'ERROR', NULL, v_err.get_string('error_code'), NULL, v_text);
      RETURN v_text;
    WHEN OTHERS THEN
      v_internal := SUBSTR(SQLERRM || ' | ' || DBMS_UTILITY.FORMAT_ERROR_BACKTRACE, 1, 4000);
      v_err := pkg_errors.error_result('E011', v_req);
      v_text := v_err.to_clob;
      pkg_errors.log_finish(v_req, 'ERROR', NULL, 'E011', v_internal, v_text);
      RETURN v_text;
  END check_activity_at_place;
END pkg_advisor;
/
SHOW ERRORS
