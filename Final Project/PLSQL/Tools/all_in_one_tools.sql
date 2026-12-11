SET DEFINE OFF
-- all_in_one_tools.sql - files 60 to 64

-- ===== 60_answer_template.sql =====
SET DEFINE OFF
-- 60_answer_template.sql
BEGIN
  EXECUTE IMMEDIATE 'DROP TABLE answer_template CASCADE CONSTRAINTS PURGE';
EXCEPTION
  WHEN OTHERS THEN
    IF SQLCODE <> -942 THEN RAISE; END IF;
END;
/
CREATE TABLE answer_template (
  template_id NUMBER(10) NOT NULL,
  tool_name VARCHAR2(60 CHAR) NOT NULL,
  variant VARCHAR2(20 CHAR) NOT NULL,
  body VARCHAR2(2000 CHAR) NOT NULL,
  CONSTRAINT pk_answer_template PRIMARY KEY (template_id),
  CONSTRAINT uq_answer_template UNIQUE (tool_name, variant)
);
MERGE INTO answer_template t
USING (
  SELECT 1 template_id,'check_activity_at_place' tool_name,'YES' variant,
         'Yes. {activity.activity} can be done in {place.sector} ({place.district}). {zoning.status}. {power.detail}' body FROM dual UNION ALL
  SELECT 2,'check_activity_at_place','NO','No. {activity.activity} should not go in {place.sector} ({place.district}) because {first_blocking_reason}.' FROM dual UNION ALL
  SELECT 3,'check_activity_at_place','CONDITIONAL','Yes, under a condition. {condition}.' FROM dual UNION ALL
  SELECT 4,'check_power_at_place','YES','Yes. The requested {power.requested_kw} kW fits in {place.sector} ({place.district}).' FROM dual UNION ALL
  SELECT 5,'check_power_at_place','NO','No. The requested {power.requested_kw} kW does not fit in {place.sector} ({place.district}).' FROM dual UNION ALL
  SELECT 6,'check_power_at_place','CONDITIONAL','Yes, under a condition. {condition}.' FROM dual UNION ALL
  SELECT 7,'suggest_places_for_activity','HEADER','Here are suggested places for {activity.activity}.' FROM dual UNION ALL
  SELECT 8,'suggest_places_for_activity','ITEM','{place.sector}, {place.district}: {zoning.status}, {station.station_status}, spare {spare_kw_after} kW.' FROM dual UNION ALL
  SELECT 9,'what_fits_at_place','HEADER','Activities that may fit in {place.sector} ({place.district}).' FROM dual UNION ALL
  SELECT 10,'what_fits_at_place','ITEM','{activity.activity}: peak {activity.peak_kw} kW, {zoning.status}, {power_status}.' FROM dual UNION ALL
  SELECT 11,'find_activity','HEADER','Matching activities.' FROM dual UNION ALL
  SELECT 12,'find_activity','ITEM','{activity.activity}: typical {activity.typical_kw} kW, peak {activity.peak_kw} kW.' FROM dual UNION ALL
  SELECT 13,'area_outage_risk','BODY','{risk_text}' FROM dual UNION ALL
  SELECT 14,'explain_result','BODY','This result used {original_tool}.' FROM dual UNION ALL
  SELECT 15,'*','ERROR','{message} {hint}' FROM dual
) s
ON (t.template_id = s.template_id)
WHEN MATCHED THEN UPDATE SET t.tool_name=s.tool_name,t.variant=s.variant,t.body=s.body
WHEN NOT MATCHED THEN INSERT (template_id,tool_name,variant,body)
VALUES (s.template_id,s.tool_name,s.variant,s.body);
COMMIT;

-- Closed placeholder paths: place.sector, place.district, activity.activity,
-- activity.peak_kw, power.requested_kw, power.station, power.station_status,
-- power.loading_pct, power.headroom_kw, power.safe_single_load_kw,
-- zoning.status, zoning.condition, risk_text, message, hint,
-- first_blocking_reason, condition, spare_kw_after, power_status.

-- ===== 61_pkg_tools.sql =====
SET DEFINE OFF
-- 61_pkg_tools.sql
CREATE OR REPLACE PACKAGE pkg_tools AS
  FUNCTION check_power_at_place(p_place IN VARCHAR2, p_district IN VARCHAR2 DEFAULT NULL,
                                p_power_kw IN NUMBER, p_user_text IN VARCHAR2 DEFAULT NULL) RETURN CLOB;
  FUNCTION suggest_places_for_activity(p_activity IN VARCHAR2, p_district IN VARCHAR2 DEFAULT NULL,
                                       p_max_results IN NUMBER DEFAULT 5,
                                       p_activity_id IN VARCHAR2 DEFAULT NULL,
                                       p_user_text IN VARCHAR2 DEFAULT NULL) RETURN CLOB;
  FUNCTION area_outage_risk(p_place IN VARCHAR2, p_district IN VARCHAR2 DEFAULT NULL,
                            p_user_text IN VARCHAR2 DEFAULT NULL) RETURN CLOB;
  FUNCTION what_fits_at_place(p_place IN VARCHAR2, p_district IN VARCHAR2 DEFAULT NULL,
                              p_category IN VARCHAR2 DEFAULT NULL, p_max_results IN NUMBER DEFAULT 10,
                              p_user_text IN VARCHAR2 DEFAULT NULL) RETURN CLOB;
  FUNCTION find_activity(p_text IN VARCHAR2 DEFAULT NULL, p_power_kw IN NUMBER DEFAULT NULL,
                         p_max_results IN NUMBER DEFAULT 5,
                         p_user_text IN VARCHAR2 DEFAULT NULL) RETURN CLOB;
  FUNCTION explain_result(p_request_id IN NUMBER, p_user_text IN VARCHAR2 DEFAULT NULL) RETURN CLOB;
END pkg_tools;
/
SHOW ERRORS
CREATE OR REPLACE PACKAGE BODY pkg_tools AS

  PROCEDURE check_enabled(p_tool IN VARCHAR2) IS
    v CHAR(1);
  BEGIN
    BEGIN
      SELECT enabled INTO v FROM ai_tool WHERE tool_name = p_tool;
    EXCEPTION WHEN NO_DATA_FOUND THEN v := 'N';
    END;
    IF v <> 'Y' THEN pkg_errors.raise_app('E012'); END IF;
  END check_enabled;

  FUNCTION base_place(p_sector IN NUMBER) RETURN JSON_OBJECT_T IS
    o JSON_OBJECT_T := JSON_OBJECT_T();
    v_sector VARCHAR2(100);
    v_district VARCHAR2(100);
  BEGIN
    SELECT s.sector_name, d.district_name INTO v_sector, v_district
      FROM sector s JOIN district d ON d.district_id=s.district_id
     WHERE s.sector_id=p_sector;
    o.put('sector_id', p_sector);
    o.put('sector', v_sector);
    o.put('district', v_district);
    RETURN o;
  END base_place;

  PROCEDURE get_station(p_sector IN NUMBER, p_run OUT NUMBER, p_id OUT NUMBER,
                        p_name OUT VARCHAR2, p_status OUT VARCHAR2, p_load OUT NUMBER,
                        p_head OUT NUMBER, p_safe OUT NUMBER) IS
  BEGIN
    SELECT MAX(run_id) INTO p_run FROM model_run;
    BEGIN
      SELECT ss.station_id, st.station_name, r.status, r.loading_pct, r.headroom_kw, r.safe_single_load_kw
        INTO p_id,p_name,p_status,p_load,p_head,p_safe
        FROM sector_station ss JOIN station st ON st.station_id=ss.station_id
        JOIN station_load_result r ON r.station_id=ss.station_id AND r.run_id=p_run
       WHERE ss.sector_id=p_sector;
    EXCEPTION WHEN NO_DATA_FOUND THEN pkg_errors.raise_app('E009');
    END;
  END get_station;

  FUNCTION notice_array(p_codes IN VARCHAR2) RETURN JSON_ARRAY_T IS
    a JSON_ARRAY_T := JSON_ARRAY_T();
    o JSON_OBJECT_T;
  BEGIN
    FOR r IN (SELECT notice_code, message FROM app_notice
               WHERE INSTR('|'||p_codes||'|','|'||notice_code||'|')>0
               ORDER BY notice_code) LOOP
      o := JSON_OBJECT_T();
      o.put('code',r.notice_code);
      o.put('message',r.message);
      a.append(o);
    END LOOP;
    RETURN a;
  END notice_array;

  FUNCTION has_guest_marker(p_place IN VARCHAR2, p_sector IN NUMBER,
                            p_activity_id IN VARCHAR2 DEFAULT NULL) RETURN BOOLEAN IS
    v NUMBER := 0;
  BEGIN
    IF p_place IS NOT NULL THEN
      SELECT COUNT(*) INTO v FROM sector_alias
       WHERE sector_id=p_sector
         AND alias_key=pkg_resolve.norm_key(p_place)
         AND source_tag LIKE 'GUEST%';
    END IF;
    IF v=0 AND p_activity_id IS NOT NULL THEN
      SELECT COUNT(*) INTO v FROM activity
       WHERE activity_id=p_activity_id AND source_tag LIKE 'GUEST%';
    END IF;
    RETURN v>0;
  END has_guest_marker;

  FUNCTION check_power_at_place(p_place IN VARCHAR2,p_district IN VARCHAR2 DEFAULT NULL,
                                p_power_kw IN NUMBER,p_user_text IN VARCHAR2 DEFAULT NULL) RETURN CLOB IS
    c_tool CONSTANT VARCHAR2(60):='check_power_at_place';
    v_req NUMBER; v_sector NUMBER;
    v_run NUMBER; v_id NUMBER; v_name VARCHAR2(100); v_status VARCHAR2(50);
    v_load NUMBER; v_head NUMBER; v_safe NUMBER;
    v_verdict VARCHAR2(12); v_reason VARCHAR2(30); v_effect VARCHAR2(10);
    v_meaning VARCHAR2(300);
    v_params JSON_OBJECT_T:=JSON_OBJECT_T(); j JSON_OBJECT_T:=JSON_OBJECT_T();
    o JSON_OBJECT_T; arr JSON_ARRAY_T; v_text CLOB;
  BEGIN
    v_params.put('place',p_place); v_params.put('district',p_district); v_params.put('power_kw',p_power_kw);
    v_req:=pkg_errors.log_start(p_user_text,c_tool,v_params.to_string);
    check_enabled(c_tool);
    IF p_power_kw IS NULL OR p_power_kw<=0 THEN pkg_errors.raise_app('E006'); END IF;
    pkg_resolve.resolve_sector(p_place,p_district,v_sector);
    get_station(v_sector,v_run,v_id,v_name,v_status,v_load,v_head,v_safe);
    IF v_status='OVER' THEN
      v_verdict:='CONDITIONAL'; v_reason:='STATION_OVER';
    ELSE
      IF v_status='RED' THEN
        NULL;
      END IF;
      IF p_power_kw<=v_safe THEN v_verdict:='YES'; v_reason:='POWER_FITS';
      ELSIF p_power_kw<=v_head THEN v_verdict:='CONDITIONAL'; v_reason:='POWER_TIGHT';
      ELSE v_verdict:='NO'; v_reason:='POWER_EXCEEDS';
      END IF;
    END IF;
    j.put('status','OK'); j.put('tool',c_tool); j.put('verdict',v_verdict);
    j.put('place',base_place(v_sector));
    o:=JSON_OBJECT_T();
    o.put('requested_kw',p_power_kw); o.put('station_id',v_id); o.put('station',v_name);
    o.put('station_status',v_status); o.put('loading_pct',v_load); o.put('headroom_kw',v_head);
    o.put('safe_single_load_kw',v_safe); o.put('model_run_id',v_run);
    j.put('power',o);
    arr:=JSON_ARRAY_T();
    o:=JSON_OBJECT_T(); o.put('code',v_reason);
    BEGIN
      SELECT effect,meaning INTO v_effect,v_meaning FROM app_reason WHERE reason_code=v_reason;
    EXCEPTION WHEN NO_DATA_FOUND THEN v_effect:=NULL;
    END;
    o.put('effect',v_effect);
    o.put('meaning',v_meaning);
    arr.append(o);
    IF v_status='RED' THEN
      o:=JSON_OBJECT_T(); o.put('code','STATION_RED');
      BEGIN
        SELECT effect,meaning INTO v_effect,v_meaning FROM app_reason WHERE reason_code='STATION_RED';
      EXCEPTION WHEN NO_DATA_FOUND THEN v_effect:=NULL; v_meaning:=NULL;
      END;
      o.put('effect',v_effect);
      o.put('meaning',v_meaning);
      arr.append(o);
    END IF;
    j.put('reasons',arr);
    j.put('notices',notice_array('N002|N003|N006'||
      CASE WHEN v_status='OVER' THEN '|N005' ELSE '' END||
      CASE WHEN has_guest_marker(p_place,v_sector,NULL) THEN '|N008' ELSE '' END));
    j.put('request_id',v_req);
    v_text:=j.to_clob;
    pkg_errors.log_finish(v_req,'OK',v_verdict,NULL,NULL,v_text);
    RETURN v_text;
  EXCEPTION
    WHEN pkg_errors.e_app THEN
      v_text:=pkg_errors.error_result(pkg_errors.code_of(SQLERRM),v_req).to_clob;
      pkg_errors.log_finish(v_req,'ERROR',NULL,pkg_errors.code_of(SQLERRM),NULL,v_text);
      RETURN v_text;
    WHEN OTHERS THEN
      v_text:=pkg_errors.error_result('E011',v_req).to_clob;
      pkg_errors.log_finish(v_req,'ERROR',NULL,'E011',SUBSTR(SQLERRM||' | '||DBMS_UTILITY.FORMAT_ERROR_BACKTRACE,1,4000),v_text);
      RETURN v_text;
  END check_power_at_place;

  FUNCTION suggest_places_for_activity(p_activity IN VARCHAR2,p_district IN VARCHAR2 DEFAULT NULL,
                                       p_max_results IN NUMBER DEFAULT 5,p_activity_id IN VARCHAR2 DEFAULT NULL,
                                       p_user_text IN VARCHAR2 DEFAULT NULL) RETURN CLOB IS
    c_tool CONSTANT VARCHAR2(60):='suggest_places_for_activity';
    v_req NUMBER; v_act VARCHAR2(50); v_aname VARCHAR2(200); v_group VARCHAR2(50); v_peak NUMBER;
    v_lim PLS_INTEGER; v_run NUMBER; v_count PLS_INTEGER:=0;
    j JSON_OBJECT_T:=JSON_OBJECT_T(); arr JSON_ARRAY_T:=JSON_ARRAY_T(); o JSON_OBJECT_T;
    v_params JSON_OBJECT_T:=JSON_OBJECT_T(); v_text CLOB;
  BEGIN
    v_params.put('activity',p_activity); v_params.put('district',p_district); v_params.put('max_results',p_max_results);
    v_req:=pkg_errors.log_start(p_user_text,c_tool,v_params.to_string);
    check_enabled(c_tool);
    pkg_resolve.resolve_activity(p_activity,p_activity_id,v_act);
    SELECT activity_name,zoning_group_code,peak_kw INTO v_aname,v_group,v_peak
      FROM activity WHERE activity_id=v_act;
    IF p_max_results IS NULL THEN v_lim:=5;
    ELSE v_lim:=TRUNC(p_max_results); END IF;
    IF v_lim<=0 THEN pkg_errors.raise_app('E007'); END IF;
    v_lim:=LEAST(v_lim,10);
    j.put('status','OK'); j.put('tool',c_tool);
    o:=JSON_OBJECT_T(); o.put('activity_id',v_act); o.put('activity',v_aname); o.put('peak_kw',v_peak);
    j.put('activity',o); arr:=JSON_ARRAY_T();
    FOR r IN (
      SELECT s.sector_id,s.sector_name,d.district_name,v.status,
             st.station_name,rload.status station_status,rload.headroom_kw
        FROM sector s JOIN district d ON d.district_id=s.district_id
        JOIN v_sector_group_verdict v ON v.sector_id=s.sector_id AND v.zoning_group_code=v_group
        JOIN sector_station ss ON ss.sector_id=s.sector_id
        JOIN station st ON st.station_id=ss.station_id
        JOIN (SELECT station_id,status,headroom_kw,run_id FROM station_load_result
               WHERE run_id=(SELECT MAX(run_id) FROM model_run)) rload
          ON rload.station_id=st.station_id
       WHERE v.status IN ('Permitted','Conditional')
         AND rload.status<> 'OVER'
         AND rload.headroom_kw>=v_peak
         AND (p_district IS NULL OR UPPER(d.district_name)=UPPER(TRIM(p_district)))
       ORDER BY CASE v.status WHEN 'Permitted' THEN 1 ELSE 2 END,
                (rload.headroom_kw-v_peak) DESC,s.sector_id
       FETCH FIRST v_lim ROWS ONLY) LOOP
      v_count:=v_count+1;
      o:=JSON_OBJECT_T();
      o.put('sector_id',r.sector_id); o.put('sector',r.sector_name); o.put('district',r.district_name);
      o.put('zoning_status',r.status); o.put('station',r.station_name);
      o.put('station_status',r.station_status);
      o.put('spare_kw_after',r.headroom_kw-v_peak);
      arr.append(o);
    END LOOP;
    IF v_count=0 THEN pkg_errors.raise_app('E010'); END IF;
    j.put('items',arr);
    j.put('notices',notice_array('N001|N002|N003|N006|N007'||
      CASE WHEN has_guest_marker(NULL,0,v_act) THEN '|N008' ELSE '' END));
    j.put('request_id',v_req);
    v_text:=j.to_clob;
    pkg_errors.log_finish(v_req,'OK',NULL,NULL,NULL,v_text);
    RETURN v_text;
  EXCEPTION
    WHEN pkg_errors.e_app THEN
      v_text:=pkg_errors.error_result(pkg_errors.code_of(SQLERRM),v_req).to_clob;
      pkg_errors.log_finish(v_req,'ERROR',NULL,pkg_errors.code_of(SQLERRM),NULL,v_text);
      RETURN v_text;
    WHEN OTHERS THEN
      v_text:=pkg_errors.error_result('E011',v_req).to_clob;
      pkg_errors.log_finish(v_req,'ERROR',NULL,'E011',SUBSTR(SQLERRM||' | '||DBMS_UTILITY.FORMAT_ERROR_BACKTRACE,1,4000),v_text);
      RETURN v_text;
  END suggest_places_for_activity;

  FUNCTION area_outage_risk(p_place IN VARCHAR2,p_district IN VARCHAR2 DEFAULT NULL,
                            p_user_text IN VARCHAR2 DEFAULT NULL) RETURN CLOB IS
    c_tool CONSTANT VARCHAR2(60):='area_outage_risk';
    v_req NUMBER; v_sector NUMBER; v_run NUMBER; v_id NUMBER; v_name VARCHAR2(100);
    v_status VARCHAR2(50); v_load NUMBER; v_head NUMBER; v_safe NUMBER;
    v_risk VARCHAR2(10); v_text_out VARCHAR2(500);
    j JSON_OBJECT_T:=JSON_OBJECT_T(); o JSON_OBJECT_T;
    v_params JSON_OBJECT_T:=JSON_OBJECT_T(); v_text CLOB;
  BEGIN
    v_params.put('place',p_place); v_params.put('district',p_district);
    v_req:=pkg_errors.log_start(p_user_text,c_tool,v_params.to_string);
    check_enabled(c_tool);
    pkg_resolve.resolve_sector(p_place,p_district,v_sector);
    get_station(v_sector,v_run,v_id,v_name,v_status,v_load,v_head,v_safe);
    IF v_status IN ('OVER','RED') THEN v_risk:='HIGH';
      v_text_out:='The power supply serving this area is estimated to be above its safe limit, so outages are a real risk.';
    ELSIF v_status='AMBER' THEN v_risk:='MEDIUM';
      v_text_out:='The supply is getting busy; large new loads may cause trouble.';
    ELSE v_risk:='LOW';
      v_text_out:='The supply has room for growth.';
    END IF;
    j.put('status','OK'); j.put('tool',c_tool); j.put('place',base_place(v_sector));
    o:=JSON_OBJECT_T(); o.put('station_id',v_id); o.put('station',v_name); o.put('station_status',v_status);
    o.put('loading_pct',v_load); o.put('headroom_kw',v_head); o.put('model_run_id',v_run);
    j.put('power',o); j.put('risk_level',v_risk); j.put('risk_text',v_text_out);
    j.put('notices',notice_array('N002|N003|N006'||CASE WHEN v_status='OVER' THEN '|N005' ELSE '' END||
      CASE WHEN has_guest_marker(p_place,v_sector,NULL) THEN '|N008' ELSE '' END));
    j.put('request_id',v_req);
    v_text:=j.to_clob;
    pkg_errors.log_finish(v_req,'OK',NULL,NULL,NULL,v_text);
    RETURN v_text;
  EXCEPTION
    WHEN pkg_errors.e_app THEN
      v_text:=pkg_errors.error_result(pkg_errors.code_of(SQLERRM),v_req).to_clob;
      pkg_errors.log_finish(v_req,'ERROR',NULL,pkg_errors.code_of(SQLERRM),NULL,v_text);
      RETURN v_text;
    WHEN OTHERS THEN
      v_text:=pkg_errors.error_result('E011',v_req).to_clob;
      pkg_errors.log_finish(v_req,'ERROR',NULL,'E011',SUBSTR(SQLERRM||' | '||DBMS_UTILITY.FORMAT_ERROR_BACKTRACE,1,4000),v_text);
      RETURN v_text;
  END area_outage_risk;

  FUNCTION what_fits_at_place(p_place IN VARCHAR2,p_district IN VARCHAR2 DEFAULT NULL,
                              p_category IN VARCHAR2 DEFAULT NULL,p_max_results IN NUMBER DEFAULT 10,
                              p_user_text IN VARCHAR2 DEFAULT NULL) RETURN CLOB IS
    c_tool CONSTANT VARCHAR2(60):='what_fits_at_place';
    v_req NUMBER; v_sector NUMBER; v_run NUMBER; v_id NUMBER; v_name VARCHAR2(100);
    v_status VARCHAR2(50); v_load NUMBER; v_head NUMBER; v_safe NUMBER;
    v_cat VARCHAR2(10); v_lim PLS_INTEGER; v_count PLS_INTEGER:=0;
    j JSON_OBJECT_T:=JSON_OBJECT_T(); arr JSON_ARRAY_T:=JSON_ARRAY_T(); o JSON_OBJECT_T;
    v_params JSON_OBJECT_T:=JSON_OBJECT_T(); v_text CLOB;
  BEGIN
    v_params.put('place',p_place); v_params.put('district',p_district); v_params.put('category',p_category);
    v_params.put('max_results',p_max_results);
    v_req:=pkg_errors.log_start(p_user_text,c_tool,v_params.to_string);
    check_enabled(c_tool);
    pkg_resolve.resolve_sector(p_place,p_district,v_sector); get_station(v_sector,v_run,v_id,v_name,v_status,v_load,v_head,v_safe);
    IF p_category IS NOT NULL THEN
      BEGIN
        SELECT CASE UPPER(TRIM(p_category))
                 WHEN 'AGRICULTURAL' THEN 'AGR' WHEN 'COMMERCIAL' THEN 'COM'
                 WHEN 'INDUSTRIAL' THEN 'IND' WHEN 'INSTITUTIONAL' THEN 'INS'
                 WHEN 'PUBLIC' THEN 'PUB' WHEN 'RESIDENTIAL' THEN 'RES'
                 ELSE UPPER(TRIM(p_category)) END INTO v_cat FROM dual;
      END;
      IF v_cat NOT IN ('AGR','COM','IND','INS','PUB','RES') THEN pkg_errors.raise_app('E007'); END IF;
    END IF;
    IF p_max_results IS NULL THEN v_lim:=10; ELSE v_lim:=TRUNC(p_max_results); END IF;
    IF v_lim<=0 THEN pkg_errors.raise_app('E007'); END IF;
    v_lim:=LEAST(v_lim,25);
    j.put('status','OK'); j.put('tool',c_tool); j.put('place',base_place(v_sector));
    arr:=JSON_ARRAY_T();
    FOR r IN (
      SELECT a.activity_id,a.activity_name,a.category_code,a.scale_code,a.peak_kw,v.status
        FROM activity a
        JOIN v_sector_group_verdict v ON v.zoning_group_code=a.zoning_group_code
                                     AND v.sector_id=v_sector
       WHERE v.status IN ('Permitted','Conditional')
         AND (v_cat IS NULL OR a.category_code=v_cat)
         AND (v_status='OVER' OR a.peak_kw<=v_head)
       ORDER BY CASE WHEN v_status='OVER' THEN 1 ELSE
                       CASE WHEN a.peak_kw<=v_safe THEN 1 ELSE 2 END END,
                CASE WHEN v_status='OVER' THEN a.peak_kw END ASC,
                CASE WHEN v_status<>'OVER' THEN a.peak_kw END DESC,
                a.activity_id
       FETCH FIRST v_lim ROWS ONLY) LOOP
      v_count:=v_count+1;
      o:=JSON_OBJECT_T(); o.put('activity_id',r.activity_id); o.put('activity',r.activity_name);
      o.put('category_code',r.category_code); o.put('scale_code',r.scale_code); o.put('peak_kw',r.peak_kw);
      o.put('zoning_status',r.status);
      IF v_status='OVER' THEN o.put('power_status','STATION_OVER');
      ELSIF r.peak_kw<=v_safe THEN o.put('power_status','FITS');
      ELSE o.put('power_status','TIGHT'); END IF;
      arr.append(o);
    END LOOP;
    IF v_count=0 THEN pkg_errors.raise_app('E010'); END IF;
    j.put('items',arr);
    j.put('notices',notice_array('N001|N002|N003|N006|N007'||CASE WHEN v_status='OVER' THEN '|N005' ELSE '' END||
      CASE WHEN has_guest_marker(p_place,v_sector,NULL) THEN '|N008' ELSE '' END));
    j.put('request_id',v_req);
    v_text:=j.to_clob;
    pkg_errors.log_finish(v_req,'OK',NULL,NULL,NULL,v_text);
    RETURN v_text;
  EXCEPTION
    WHEN pkg_errors.e_app THEN
      v_text:=pkg_errors.error_result(pkg_errors.code_of(SQLERRM),v_req).to_clob;
      pkg_errors.log_finish(v_req,'ERROR',NULL,pkg_errors.code_of(SQLERRM),NULL,v_text);
      RETURN v_text;
    WHEN OTHERS THEN
      v_text:=pkg_errors.error_result('E011',v_req).to_clob;
      pkg_errors.log_finish(v_req,'ERROR',NULL,'E011',SUBSTR(SQLERRM||' | '||DBMS_UTILITY.FORMAT_ERROR_BACKTRACE,1,4000),v_text);
      RETURN v_text;
  END what_fits_at_place;

  FUNCTION find_activity(p_text IN VARCHAR2 DEFAULT NULL,p_power_kw IN NUMBER DEFAULT NULL,
                         p_max_results IN NUMBER DEFAULT 5,p_user_text IN VARCHAR2 DEFAULT NULL) RETURN CLOB IS
    c_tool CONSTANT VARCHAR2(60):='find_activity';
    v_req NUMBER; v_lim PLS_INTEGER; v_count PLS_INTEGER:=0;
    j JSON_OBJECT_T:=JSON_OBJECT_T(); arr JSON_ARRAY_T:=JSON_ARRAY_T(); o JSON_OBJECT_T;
    v_params JSON_OBJECT_T:=JSON_OBJECT_T(); v_text CLOB;
  BEGIN
    v_params.put('text',p_text); v_params.put('power_kw',p_power_kw); v_params.put('max_results',p_max_results);
    v_req:=pkg_errors.log_start(p_user_text,c_tool,v_params.to_string);
    check_enabled(c_tool);
    IF p_text IS NULL AND p_power_kw IS NULL THEN pkg_errors.raise_app('E007'); END IF;
    IF p_power_kw IS NOT NULL AND p_power_kw<=0 THEN pkg_errors.raise_app('E006'); END IF;
    IF p_max_results IS NULL THEN v_lim:=5; ELSE v_lim:=TRUNC(p_max_results); END IF;
    IF v_lim<=0 THEN pkg_errors.raise_app('E007'); END IF;
    v_lim:=LEAST(v_lim,25);
    j.put('status','OK'); j.put('tool',c_tool);
    FOR r IN (
      SELECT activity_id,activity_name,category_code,scale_code,typical_kw,peak_kw,zoning_group_code
        FROM activity
       WHERE p_text IS NULL OR (
         LOWER(activity_name) LIKE '%'||LOWER(TRIM(p_text))||'%'
         OR pkg_resolve.norm_key(activity_name)=pkg_resolve.norm_key(p_text))
       ORDER BY CASE WHEN p_power_kw IS NULL THEN 0 ELSE ABS(NVL(peak_kw,0)-p_power_kw) END,
                CASE WHEN p_power_kw IS NULL THEN activity_id ELSE activity_id END
       FETCH FIRST v_lim ROWS ONLY) LOOP
      v_count:=v_count+1;
      o:=JSON_OBJECT_T(); o.put('activity_id',r.activity_id); o.put('activity',r.activity_name);
      o.put('category_code',r.category_code); o.put('scale_code',r.scale_code);
      o.put('typical_kw',r.typical_kw); o.put('peak_kw',r.peak_kw); o.put('zoning_group',r.zoning_group_code);
      arr.append(o);
    END LOOP;
    IF v_count=0 THEN pkg_errors.raise_app('E004'); END IF;
    j.put('items',arr); j.put('notices',notice_array('N007'));
    j.put('request_id',v_req);
    v_text:=j.to_clob;
    pkg_errors.log_finish(v_req,'OK',NULL,NULL,NULL,v_text);
    RETURN v_text;
  EXCEPTION
    WHEN pkg_errors.e_app THEN
      v_text:=pkg_errors.error_result(pkg_errors.code_of(SQLERRM),v_req).to_clob;
      pkg_errors.log_finish(v_req,'ERROR',NULL,pkg_errors.code_of(SQLERRM),NULL,v_text);
      RETURN v_text;
    WHEN OTHERS THEN
      v_text:=pkg_errors.error_result('E011',v_req).to_clob;
      pkg_errors.log_finish(v_req,'ERROR',NULL,'E011',SUBSTR(SQLERRM||' | '||DBMS_UTILITY.FORMAT_ERROR_BACKTRACE,1,4000),v_text);
      RETURN v_text;
  END find_activity;

  FUNCTION explain_result(p_request_id IN NUMBER,p_user_text IN VARCHAR2 DEFAULT NULL) RETURN CLOB IS
    c_tool CONSTANT VARCHAR2(60):='explain_result';
    v_req NUMBER; v_actor VARCHAR2(100); v_old_actor VARCHAR2(100);
    v_json CLOB; v_status VARCHAR2(10); v_tool NUMBER; v_tool_name VARCHAR2(60);
    v_orig JSON_OBJECT_T; v_out JSON_OBJECT_T:=JSON_OBJECT_T(); arr JSON_ARRAY_T:=JSON_ARRAY_T();
    o JSON_OBJECT_T; v_rule_obj JSON_OBJECT_T; v_rule_ids JSON_ARRAY_T:=JSON_ARRAY_T();
    v_rules JSON_ARRAY_T:=JSON_ARRAY_T(); v_code VARCHAR2(30); v_text CLOB;
  BEGIN
    v_req:=pkg_errors.log_start(p_user_text,c_tool,'{"request_id":'||TO_CHAR(p_request_id)||'}');
    check_enabled(c_tool);
    BEGIN
      SELECT result_json,actor INTO v_json,v_old_actor FROM request_log WHERE request_id=p_request_id;
    EXCEPTION WHEN NO_DATA_FOUND THEN pkg_errors.raise_app('E013');
    END;
    v_actor:=pkg_trg_util.actor;
    IF v_old_actor IS NOT NULL AND v_actor<>v_old_actor AND NOT pkg_trg_util.is_system
       AND NOT pkg_session.is_admin THEN pkg_errors.raise_app('E013'); END IF;
    v_orig:=JSON_OBJECT_T.parse(v_json);
    v_status:=v_orig.get_string('status');
    IF v_status='ERROR' THEN
      v_out.put('status','ERROR'); v_out.put('error_code',v_orig.get_string('error_code'));
      v_out.put('message',v_orig.get_string('message'));
      IF v_orig.has('hint') THEN v_out.put('hint',v_orig.get_string('hint')); END IF;
    ELSE
      v_out.put('status','OK'); v_out.put('original_request_id',p_request_id);
      v_out.put('original_tool',v_orig.get_string('tool'));
      IF v_orig.has('verdict') THEN v_out.put('original_verdict',v_orig.get_string('verdict')); END IF;
      IF v_orig.has('place') THEN v_out.put('place',v_orig.get_object('place')); END IF;
      IF v_orig.has('activity') THEN v_out.put('activity',v_orig.get_object('activity')); END IF;
      IF v_orig.has('zoning') THEN v_out.put('zoning',v_orig.get_object('zoning')); END IF;
      IF v_orig.has('power') THEN v_out.put('power',v_orig.get_object('power')); END IF;
      IF v_orig.has('reasons') THEN
        FOR i IN 0 .. v_orig.get_array('reasons').get_size-1 LOOP
          o:=TREAT(v_orig.get_array('reasons').get(i) AS JSON_OBJECT_T);
          v_code:=o.get_string('code');
          v_rule_ids:=JSON_ARRAY_T();
          IF v_code LIKE 'ZONING_%' THEN
            v_rule_ids.append('BR01'); v_rule_ids.append('BR03');
          ELSIF v_code LIKE 'POWER_%' THEN
            v_rule_ids.append('BR12'); v_rule_ids.append('BR13');
          ELSIF v_code='STATION_OVER' THEN
            v_rule_ids.append('BR11'); v_rule_ids.append('BR14');
          ELSIF v_code='STATION_RED' THEN
            v_rule_ids.append('BR11');
          END IF;
          v_rule_ids.append('BR16');
          o.put('rule_ids',v_rule_ids);
          arr.append(o);
        END LOOP;
      END IF;
      v_rule_ids:=JSON_ARRAY_T(); v_rule_ids.append('BR16');
      v_rules:=JSON_ARRAY_T();
      FOR r IN (SELECT rule_id,rule_name,statement FROM business_rule
                 WHERE rule_id IN ('BR01','BR03','BR11','BR12','BR13','BR14','BR16')
                 ORDER BY rule_id) LOOP
        v_rule_obj:=JSON_OBJECT_T();
        v_rule_obj.put('rule_id',r.rule_id);
        v_rule_obj.put('rule_name',r.rule_name);
        v_rule_obj.put('statement',r.statement);
        v_rules.append(v_rule_obj);
      END LOOP;
      v_out.put('rules',v_rules);
      v_out.put('reasons',arr);
      IF v_orig.has('notices') THEN v_out.put('notices',v_orig.get_array('notices')); END IF;
    END IF;
    v_out.put('request_id',v_req);
    v_text:=v_out.to_clob;
    pkg_errors.log_finish(v_req,'OK',NULL,NULL,NULL,v_text);
    RETURN v_text;
  EXCEPTION
    WHEN pkg_errors.e_app THEN
      v_text:=pkg_errors.error_result(pkg_errors.code_of(SQLERRM),v_req).to_clob;
      pkg_errors.log_finish(v_req,'ERROR',NULL,pkg_errors.code_of(SQLERRM),NULL,v_text);
      RETURN v_text;
    WHEN OTHERS THEN
      v_text:=pkg_errors.error_result('E011',v_req).to_clob;
      pkg_errors.log_finish(v_req,'ERROR',NULL,'E011',SUBSTR(SQLERRM||' | '||DBMS_UTILITY.FORMAT_ERROR_BACKTRACE,1,4000),v_text);
      RETURN v_text;
  END explain_result;

END pkg_tools;
/
SHOW ERRORS

-- ===== 62_pkg_render.sql =====
SET DEFINE OFF
-- 62_pkg_render.sql
CREATE OR REPLACE PACKAGE pkg_render AS
  FUNCTION render(p_json IN CLOB) RETURN CLOB;
END pkg_render;
/
SHOW ERRORS
CREATE OR REPLACE PACKAGE BODY pkg_render AS

  FUNCTION get_text(o IN JSON_OBJECT_T, p_key IN VARCHAR2) RETURN VARCHAR2 IS
  BEGIN
    IF o IS NULL OR NOT o.has(p_key) THEN RETURN NULL; END IF;
    IF o.get(p_key).is_string THEN RETURN o.get_string(p_key); END IF;
    IF o.get(p_key).is_number THEN
      RETURN pkg_trg_util.num_text(o.get_number(p_key));
    END IF;
    RETURN NULL;
  END get_text;

  FUNCTION nested_text(o IN JSON_OBJECT_T, p_name IN VARCHAR2) RETURN VARCHAR2 IS
    v_dot PLS_INTEGER; v_parent VARCHAR2(30); v_key VARCHAR2(30); n JSON_OBJECT_T;
  BEGIN
    v_dot:=INSTR(p_name,'.');
    IF v_dot=0 THEN RETURN get_text(o,p_name); END IF;
    v_parent:=SUBSTR(p_name,1,v_dot-1);
    v_key:=SUBSTR(p_name,v_dot+1);
    IF NOT o.has(v_parent) THEN RETURN NULL; END IF;
    n:=o.get_object(v_parent);
    RETURN get_text(n,v_key);
  END nested_text;

  FUNCTION render(p_json IN CLOB) RETURN CLOB IS
    j JSON_OBJECT_T; status VARCHAR2(10); tool VARCHAR2(60); verdict VARCHAR2(20);
    out_text CLOB := EMPTY_CLOB(); line_text VARCHAR2(4000);
    place_o JSON_OBJECT_T; activity_o JSON_OBJECT_T; zoning_o JSON_OBJECT_T; power_o JSON_OBJECT_T;
    reasons JSON_ARRAY_T; arr JSON_ARRAY_T; item JSON_OBJECT_T;
    reason_o JSON_OBJECT_T; notice_o JSON_OBJECT_T;
    message VARCHAR2(500); hint VARCHAR2(500); i PLS_INTEGER;
  BEGIN
    IF p_json IS NULL THEN RETURN 'I could not format the answer.'; END IF;
    BEGIN
      j:=JSON_OBJECT_T.parse(p_json);
      status:=get_text(j,'status');
    EXCEPTION WHEN OTHERS THEN RETURN 'I could not format the answer.'; END;
    IF status IS NULL THEN RETURN 'I could not format the answer.'; END IF;

    IF status='ERROR' THEN
      message:=get_text(j,'message');
      hint:=get_text(j,'hint');
      out_text:=NVL(message,'I could not format the answer.');
      IF hint IS NOT NULL THEN out_text:=out_text||CHR(10)||hint; END IF;
      IF j.has('candidates') THEN
        arr:=j.get_array('candidates');
        FOR i IN 0 .. arr.get_size-1 LOOP
          item:=TREAT(arr.get(i) AS JSON_OBJECT_T);
          IF item.has('sector') THEN
            line_text:=get_text(item,'sector');
            IF item.has('district') THEN line_text:=line_text||' ('||get_text(item,'district')||')'; END IF;
          ELSIF item.has('activity') THEN
            line_text:=get_text(item,'activity');
          ELSE
            line_text:=item.to_clob;
          END IF;
          out_text:=out_text||CHR(10)||(i+1)||') '||line_text;
        END LOOP;
      END IF;
      RETURN out_text;
    END IF;

    IF NOT j.has('tool') THEN RETURN 'I could not format the answer.'; END IF;
    tool:=get_text(j,'tool');

    IF j.has('place') THEN place_o:=j.get_object('place'); END IF;
    IF j.has('activity') THEN activity_o:=j.get_object('activity'); END IF;
    IF j.has('zoning') THEN zoning_o:=j.get_object('zoning'); END IF;
    IF j.has('power') THEN power_o:=j.get_object('power'); END IF;

    IF j.has('verdict') THEN
      verdict:=get_text(j,'verdict');
      IF tool='check_power_at_place' THEN
        IF verdict='YES' THEN
          out_text:='Yes. The requested '||get_text(power_o,'requested_kw')||' kW fits in '||
                    get_text(place_o,'sector')||' ('||get_text(place_o,'district')||').';
        ELSIF verdict='NO' THEN
          out_text:='No. The requested '||get_text(power_o,'requested_kw')||' kW does not fit in '||
                    get_text(place_o,'sector')||' ('||get_text(place_o,'district')||').';
        ELSE
          out_text:='Yes, under a condition.';
          IF j.has('reasons') THEN
            reasons:=j.get_array('reasons');
            FOR i IN 0 .. reasons.get_size-1 LOOP
              reason_o:=TREAT(reasons.get(i) AS JSON_OBJECT_T);
              IF get_text(reason_o,'effect')='CONDITION' THEN
                out_text:=out_text||' '||get_text(reason_o,'meaning');
                EXIT;
              END IF;
            END LOOP;
          END IF;
        END IF;
      ELSE
        IF verdict='YES' THEN
          out_text:='Yes. '||get_text(activity_o,'activity')||' can be done in '||
                    get_text(place_o,'sector')||' ('||get_text(place_o,'district')||'). '||
                    'The zoning status is '||LOWER(get_text(zoning_o,'status'))||'.';
        ELSIF verdict='NO' THEN
          out_text:='No. '||get_text(activity_o,'activity')||' should not go in '||
                    get_text(place_o,'sector')||' ('||get_text(place_o,'district')||')';
          IF j.has('reasons') THEN
            reasons:=j.get_array('reasons');
            FOR i IN 0 .. reasons.get_size-1 LOOP
              reason_o:=TREAT(reasons.get(i) AS JSON_OBJECT_T);
              IF get_text(reason_o,'effect')='BLOCKS' THEN
                out_text:=out_text||' because '||get_text(reason_o,'meaning');
                EXIT;
              END IF;
            END LOOP;
          END IF;
          out_text:=out_text||'.';
        ELSE
          out_text:='Yes, under a condition.';
          IF j.has('reasons') THEN
            reasons:=j.get_array('reasons');
            FOR i IN 0 .. reasons.get_size-1 LOOP
              reason_o:=TREAT(reasons.get(i) AS JSON_OBJECT_T);
              IF get_text(reason_o,'effect')='CONDITION' THEN
                out_text:=out_text||' '||get_text(reason_o,'meaning');
                EXIT;
              END IF;
            END LOOP;
          END IF;
        END IF;
      END IF;
    ELSIF tool='suggest_places_for_activity' THEN
      out_text:='Here are suggested places for '||get_text(activity_o,'activity')||'.';
    ELSIF tool='what_fits_at_place' THEN
      out_text:='Activities that may fit in '||get_text(place_o,'sector')||
                ' ('||get_text(place_o,'district')||').';
    ELSIF tool='find_activity' THEN
      out_text:='Matching activities.';
    ELSIF tool='area_outage_risk' THEN
      out_text:=get_text(j,'risk_text');
    ELSE
      out_text:=get_text(j,'risk_text');
      IF out_text IS NULL THEN out_text:='I could not format the answer.'; END IF;
    END IF;

    IF j.has('items') THEN
      arr:=j.get_array('items');
      FOR i IN 0 .. arr.get_size-1 LOOP
        item:=TREAT(arr.get(i) AS JSON_OBJECT_T);
        IF tool='suggest_places_for_activity' THEN
          line_text:=get_text(item,'sector')||', '||get_text(item,'district')||
                     ': '||get_text(item,'zoning_status')||', '||
                     get_text(item,'station_status')||', spare '||
                     get_text(item,'spare_kw_after')||' kW';
        ELSIF tool='what_fits_at_place' THEN
          line_text:=get_text(item,'activity')||': peak '||get_text(item,'peak_kw')||
                     ' kW, '||get_text(item,'zoning_status')||', '||get_text(item,'power_status');
        ELSE
          line_text:=get_text(item,'activity')||': typical '||get_text(item,'typical_kw')||
                     ' kW, peak '||get_text(item,'peak_kw')||' kW';
        END IF;
        out_text:=out_text||CHR(10)||(i+1)||') '||line_text;
      END LOOP;
    END IF;

    IF power_o IS NOT NULL THEN
      out_text:=out_text||CHR(10)||'Details: station '||get_text(power_o,'station')||
                ', status '||get_text(power_o,'station_status')||
                ', loading '||get_text(power_o,'loading_pct')||
                '%, headroom '||get_text(power_o,'headroom_kw')||
                ' kW, safe single load '||get_text(power_o,'safe_single_load_kw')||' kW.';
    END IF;

    IF j.has('notices') THEN
      arr:=j.get_array('notices');
      IF arr.get_size>0 THEN
        out_text:=out_text||CHR(10)||'Please note:';
        FOR i IN 0 .. arr.get_size-1 LOOP
          notice_o:=TREAT(arr.get(i) AS JSON_OBJECT_T);
          out_text:=out_text||CHR(10)||'- '||get_text(notice_o,'message');
        END LOOP;
      END IF;
    END IF;

    IF INSTR(out_text,'{')>0 OR INSTR(out_text,'}')>0 THEN
      RETURN 'I could not format the answer.';
    END IF;
    RETURN out_text;
  EXCEPTION
    WHEN OTHERS THEN
      RETURN 'I could not format the answer.';
  END render;
END pkg_render;
/
SHOW ERRORS

-- ===== 63_update_ai_tool.sql =====
-- 63_update_ai_tool.sql
UPDATE ai_tool SET plsql_name='PKG_TOOLS.CHECK_POWER_AT_PLACE' WHERE tool_id=2;
UPDATE ai_tool SET plsql_name='PKG_TOOLS.SUGGEST_PLACES_FOR_ACTIVITY' WHERE tool_id=3;
UPDATE ai_tool SET plsql_name='PKG_TOOLS.AREA_OUTAGE_RISK' WHERE tool_id=4;
UPDATE ai_tool SET plsql_name='PKG_TOOLS.WHAT_FITS_AT_PLACE' WHERE tool_id=5;
UPDATE ai_tool SET plsql_name='PKG_TOOLS.FIND_ACTIVITY' WHERE tool_id=6;
UPDATE ai_tool SET plsql_name='PKG_TOOLS.EXPLAIN_RESULT' WHERE tool_id=7;

SELECT tool_id,tool_name,UPPER(plsql_name) plsql_name,result_kind,enabled
  FROM ai_tool
 ORDER BY tool_id;

-- ===== 64_grants_step6.sql =====
-- 64_grants_step6.sql
GRANT EXECUTE ON pkg_tools TO role_advisor_guest;
GRANT EXECUTE ON pkg_render TO role_advisor_guest;

SELECT grantee,table_name,privilege
  FROM user_tab_privs_made
 WHERE grantee='ROLE_ADVISOR_GUEST'
   AND table_name IN ('PKG_TOOLS','PKG_RENDER')
 ORDER BY table_name;

