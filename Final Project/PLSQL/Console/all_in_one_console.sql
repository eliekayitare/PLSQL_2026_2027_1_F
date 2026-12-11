SET DEFINE OFF
-- all_in_one_console.sql - files 70 and 71

-- ===== 70_pkg_console.sql =====
SET SERVEROUTPUT ON
SET DEFINE OFF
-- 70_pkg_console.sql
CREATE OR REPLACE PACKAGE pkg_console AS
  PROCEDURE help;
  PROCEDURE whoami;
  PROCEDURE start_guest(p_session_id IN VARCHAR2 DEFAULT NULL);
  PROCEDURE check_activity(p_place IN VARCHAR2, p_activity IN VARCHAR2,
                           p_district IN VARCHAR2 DEFAULT NULL);
  PROCEDURE check_power(p_place IN VARCHAR2, p_power_kw IN NUMBER,
                        p_district IN VARCHAR2 DEFAULT NULL);
  PROCEDURE suggest_places(p_activity IN VARCHAR2, p_district IN VARCHAR2 DEFAULT NULL,
                           p_max_results IN NUMBER DEFAULT NULL);
  PROCEDURE outage_risk(p_place IN VARCHAR2, p_district IN VARCHAR2 DEFAULT NULL);
  PROCEDURE what_fits(p_place IN VARCHAR2, p_district IN VARCHAR2 DEFAULT NULL,
                      p_category IN VARCHAR2 DEFAULT NULL, p_max_results IN NUMBER DEFAULT NULL);
  PROCEDURE find_activity(p_text IN VARCHAR2 DEFAULT NULL, p_power_kw IN NUMBER DEFAULT NULL,
                          p_max_results IN NUMBER DEFAULT NULL);
  PROCEDURE explain(p_request_id IN NUMBER);
  PROCEDURE contribute_alias(p_sector_place IN VARCHAR2, p_district IN VARCHAR2,
                             p_alias_text IN VARCHAR2, p_alias_kind IN VARCHAR2,
                             p_note IN VARCHAR2 DEFAULT NULL);
  PROCEDURE contribute_correction(p_table IN VARCHAR2, p_row_key IN VARCHAR2,
                                  p_column IN VARCHAR2, p_new_value IN VARCHAR2,
                                  p_note IN VARCHAR2 DEFAULT NULL);
  PROCEDURE contribute_new_activity(p_name IN VARCHAR2, p_category_code IN VARCHAR2,
                                    p_scale_code IN VARCHAR2, p_min_kw IN NUMBER,
                                    p_typical_kw IN NUMBER, p_peak_kw IN NUMBER,
                                    p_zoning_group IN VARCHAR2, p_note IN VARCHAR2 DEFAULT NULL);
  PROCEDURE my_contributions;
  PROCEDURE tools;
  PROCEDURE rules;
  PROCEDURE notices;
  PROCEDURE admin_login(p_name IN VARCHAR2);
  PROCEDURE admin_logout;
  PROCEDURE pending;
  PROCEDURE approve(p_id IN NUMBER, p_note IN VARCHAR2 DEFAULT NULL);
  PROCEDURE reject(p_id IN NUMBER, p_note IN VARCHAR2 DEFAULT NULL);
  PROCEDURE admin_edit(p_table IN VARCHAR2, p_row_key IN VARCHAR2,
                       p_column IN VARCHAR2, p_new_value IN VARCHAR2,
                       p_note IN VARCHAR2 DEFAULT NULL);
  PROCEDURE admin_add(p_table IN VARCHAR2, p_payload_json IN CLOB,
                      p_note IN VARCHAR2 DEFAULT NULL);
  PROCEDURE history(p_table IN VARCHAR2 DEFAULT NULL, p_row_key IN VARCHAR2 DEFAULT NULL,
                   p_limit IN NUMBER DEFAULT NULL);
  PROCEDURE overview;
END pkg_console;
/
SHOW ERRORS
CREATE OR REPLACE PACKAGE BODY pkg_console AS

  PROCEDURE banner(p_title IN VARCHAR2) IS
  BEGIN
    DBMS_OUTPUT.PUT_LINE(RPAD('=',100,'='));
    DBMS_OUTPUT.PUT_LINE(p_title);
    DBMS_OUTPUT.PUT_LINE('Who: '||pkg_session.get_actor);
  END banner;

  PROCEDURE finish_line IS
  BEGIN
    DBMS_OUTPUT.PUT_LINE(RPAD('-',100,'-'));
  END finish_line;

  PROCEDURE put_line(p_text IN VARCHAR2) IS
    v VARCHAR2(4000):=NVL(p_text,'');
  BEGIN
    WHILE LENGTH(v)>100 LOOP
      DBMS_OUTPUT.PUT_LINE(SUBSTR(v,1,100));
      v:=SUBSTR(v,101);
    END LOOP;
    IF v IS NOT NULL THEN DBMS_OUTPUT.PUT_LINE(v); END IF;
  END put_line;

  PROCEDURE print_json_answer(p_json IN CLOB) IS
    j JSON_OBJECT_T; v_text CLOB; v_id NUMBER;
  BEGIN
    BEGIN
      j:=JSON_OBJECT_T.parse(p_json);
      IF j.has('request_id') THEN v_id:=j.get_number('request_id'); END IF;
    EXCEPTION WHEN OTHERS THEN v_id:=NULL;
    END;
    BEGIN
      v_text:=pkg_render.render(p_json);
      put_line(SUBSTR(v_text,1,4000));
    EXCEPTION WHEN OTHERS THEN
      put_line('Something went wrong on our side.');
    END;
    IF v_id IS NOT NULL THEN put_line('Request number: '||TO_CHAR(v_id)); END IF;
  END print_json_answer;

  PROCEDURE require_admin_or_print IS
  BEGIN
    IF NOT pkg_session.is_admin THEN
      put_line('You are not allowed to do that.');
      put_line('Log in as an administrator first.');
    END IF;
  END require_admin_or_print;

  PROCEDURE help IS
  BEGIN
    banner('HELP');
    put_line('help');
    put_line('whoami');
    put_line('start_guest(''session-id'')');
    put_line('check_activity(''Remera'',''Urban Bakery'',''Gasabo'')');
    put_line('check_power(''Gikondo'',1500,''Kicukiro'')');
    put_line('suggest_places(''Urban Bakery'',''Gasabo'',5)');
    put_line('outage_risk(''Remera'',''Gasabo'')');
    put_line('what_fits(''Remera'',''Gasabo'',''Residential'',10)');
    put_line('find_activity(''bakery'',NULL,5)');
    put_line('explain(42)');
    put_line('contribute_alias(''Remera'',''Gasabo'',''Nyamirambo'',''NICKNAME'',NULL)');
    put_line('contribute_correction(''activity'',''activity_id=A002'',''typical_kw'',''2'',NULL)');
    put_line('contribute_new_activity(''Test Bakery'',''COM'',''S'',1,2,3,''commercial_small'',NULL)');
    put_line('my_contributions');
    put_line('tools');
    put_line('rules');
    put_line('notices');
    put_line('admin_login(''admin'')');
    put_line('pending');
    put_line('approve(1,NULL)');
    put_line('reject(1,NULL)');
    put_line('admin_edit(''activity'',''activity_id=A002'',''typical_kw'',''2'',NULL)');
    put_line('admin_add(''sector_alias'',''{"sector_id":344}'',NULL)');
    put_line('history(''activity'',''activity_id=A002'',20)');
    put_line('overview');
    finish_line;
  END help;

  PROCEDURE whoami IS
  BEGIN banner('WHOAMI'); print_json_answer(pkg_session.whoami); finish_line; END whoami;

  PROCEDURE start_guest(p_session_id IN VARCHAR2 DEFAULT NULL) IS
  BEGIN banner('START GUEST'); print_json_answer(pkg_session.start_guest(p_session_id)); finish_line; END start_guest;

  PROCEDURE check_activity(p_place IN VARCHAR2,p_activity IN VARCHAR2,p_district IN VARCHAR2 DEFAULT NULL) IS
  BEGIN banner('CHECK ACTIVITY'); print_json_answer(pkg_advisor.check_activity_at_place(p_place,p_district,p_activity,NULL,NULL)); finish_line; END check_activity;

  PROCEDURE check_power(p_place IN VARCHAR2,p_power_kw IN NUMBER,p_district IN VARCHAR2 DEFAULT NULL) IS
  BEGIN banner('CHECK POWER'); print_json_answer(pkg_tools.check_power_at_place(p_place,p_district,p_power_kw,NULL)); finish_line; END check_power;

  PROCEDURE suggest_places(p_activity IN VARCHAR2,p_district IN VARCHAR2 DEFAULT NULL,p_max_results IN NUMBER DEFAULT NULL) IS
  BEGIN
    banner('SUGGEST PLACES');
    IF p_max_results IS NULL THEN print_json_answer(pkg_tools.suggest_places_for_activity(p_activity,p_district,5,NULL,NULL));
    ELSE print_json_answer(pkg_tools.suggest_places_for_activity(p_activity,p_district,p_max_results,NULL,NULL)); END IF;
    finish_line;
  END suggest_places;

  PROCEDURE outage_risk(p_place IN VARCHAR2,p_district IN VARCHAR2 DEFAULT NULL) IS
  BEGIN banner('OUTAGE RISK'); print_json_answer(pkg_tools.area_outage_risk(p_place,p_district,NULL)); finish_line; END outage_risk;

  PROCEDURE what_fits(p_place IN VARCHAR2,p_district IN VARCHAR2 DEFAULT NULL,p_category IN VARCHAR2 DEFAULT NULL,p_max_results IN NUMBER DEFAULT NULL) IS
  BEGIN
    banner('WHAT FITS');
    IF p_max_results IS NULL THEN print_json_answer(pkg_tools.what_fits_at_place(p_place,p_district,p_category,10,NULL));
    ELSE print_json_answer(pkg_tools.what_fits_at_place(p_place,p_district,p_category,p_max_results,NULL)); END IF;
    finish_line;
  END what_fits;

  PROCEDURE find_activity(p_text IN VARCHAR2 DEFAULT NULL,p_power_kw IN NUMBER DEFAULT NULL,p_max_results IN NUMBER DEFAULT NULL) IS
  BEGIN
    banner('FIND ACTIVITY');
    IF p_max_results IS NULL THEN print_json_answer(pkg_tools.find_activity(p_text,p_power_kw,5,NULL));
    ELSE print_json_answer(pkg_tools.find_activity(p_text,p_power_kw,p_max_results,NULL)); END IF;
    finish_line;
  END find_activity;

  PROCEDURE explain(p_request_id IN NUMBER) IS
  BEGIN banner('EXPLAIN RESULT'); print_json_answer(pkg_tools.explain_result(p_request_id,NULL)); finish_line; END explain;

  PROCEDURE contribute_alias(p_sector_place IN VARCHAR2,p_district IN VARCHAR2,p_alias_text IN VARCHAR2,p_alias_kind IN VARCHAR2,p_note IN VARCHAR2 DEFAULT NULL) IS
    v_sector NUMBER; o JSON_OBJECT_T:=JSON_OBJECT_T();
  BEGIN
    banner('CONTRIBUTE ALIAS');
    pkg_resolve.resolve_sector(p_sector_place,p_district,v_sector);
    o.put('sector_id',v_sector); o.put('alias_text',p_alias_text); o.put('alias_kind',p_alias_kind);
    print_json_answer(pkg_contrib.submit('sector_alias','NEW_ROW',NULL,NULL,NULL,o.to_clob,p_note));
    finish_line;
  END contribute_alias;

  PROCEDURE contribute_correction(p_table IN VARCHAR2,p_row_key IN VARCHAR2,p_column IN VARCHAR2,p_new_value IN VARCHAR2,p_note IN VARCHAR2 DEFAULT NULL) IS
  BEGIN banner('CONTRIBUTE CORRECTION');
    print_json_answer(pkg_contrib.submit(p_table,'CORRECTION',p_row_key,p_column,p_new_value,NULL,p_note)); finish_line;
  END contribute_correction;

  PROCEDURE contribute_new_activity(p_name IN VARCHAR2,p_category_code IN VARCHAR2,p_scale_code IN VARCHAR2,p_min_kw IN NUMBER,p_typical_kw IN NUMBER,p_peak_kw IN NUMBER,p_zoning_group IN VARCHAR2,p_note IN VARCHAR2 DEFAULT NULL) IS
    o JSON_OBJECT_T:=JSON_OBJECT_T();
  BEGIN
    banner('CONTRIBUTE NEW ACTIVITY');
    o.put('activity_name',p_name); o.put('category_code',p_category_code); o.put('scale_code',p_scale_code);
    o.put('min_kw',p_min_kw); o.put('typical_kw',p_typical_kw); o.put('peak_kw',p_peak_kw);
    o.put('zoning_group_code',p_zoning_group);
    print_json_answer(pkg_contrib.submit('activity','NEW_ROW',NULL,NULL,NULL,o.to_clob,p_note));
    finish_line;
  END contribute_new_activity;

  PROCEDURE my_contributions IS
  BEGIN banner('MY CONTRIBUTIONS'); print_json_answer(pkg_contrib.list_mine(20,NULL)); finish_line; END my_contributions;

  PROCEDURE tools IS
  BEGIN
    banner('TOOLS');
    FOR r IN (SELECT tool_id,tool_name,UPPER(plsql_name) plsql_name,result_kind,enabled FROM ai_tool ORDER BY sort_order) LOOP
      put_line(r.tool_id||' '||r.tool_name||' '||r.result_kind||' '||r.enabled||' '||r.plsql_name);
    END LOOP;
    finish_line;
  END tools;

  PROCEDURE rules IS
  BEGIN
    banner('BUSINESS RULES');
    FOR r IN (SELECT category,rule_id,rule_name,status,statement FROM business_rule ORDER BY category,rule_id) LOOP
      put_line(r.category||' '||r.rule_id||' '||r.status||' '||r.rule_name||': '||r.statement);
    END LOOP;
    finish_line;
  END rules;

  PROCEDURE notices IS
  BEGIN
    banner('NOTICES');
    FOR r IN (SELECT notice_code,message FROM app_notice ORDER BY notice_code) LOOP put_line(r.notice_code||' '||r.message); END LOOP;
    finish_line;
  END notices;

  PROCEDURE admin_login(p_name IN VARCHAR2) IS
  BEGIN banner('ADMIN LOGIN'); print_json_answer(pkg_session.login_admin(p_name)); finish_line; END admin_login;

  PROCEDURE admin_logout IS
  BEGIN banner('ADMIN LOGOUT'); pkg_session.end_session; put_line('Administrator session ended.'); finish_line; END admin_logout;

  PROCEDURE pending IS
  BEGIN
    banner('PENDING CONTRIBUTIONS');
    IF NOT pkg_session.is_admin THEN require_admin_or_print; finish_line; RETURN; END IF;
    print_json_answer(pkg_admin.list_pending(20)); finish_line;
  END pending;

  PROCEDURE approve(p_id IN NUMBER,p_note IN VARCHAR2 DEFAULT NULL) IS
  BEGIN banner('APPROVE');
    IF NOT pkg_session.is_admin THEN require_admin_or_print; finish_line; RETURN; END IF;
    print_json_answer(pkg_admin.approve(p_id,p_note)); finish_line;
  END approve;

  PROCEDURE reject(p_id IN NUMBER,p_note IN VARCHAR2 DEFAULT NULL) IS
  BEGIN banner('REJECT');
    IF NOT pkg_session.is_admin THEN require_admin_or_print; finish_line; RETURN; END IF;
    print_json_answer(pkg_admin.reject(p_id,p_note)); finish_line;
  END reject;

  PROCEDURE admin_edit(p_table IN VARCHAR2,p_row_key IN VARCHAR2,p_column IN VARCHAR2,p_new_value IN VARCHAR2,p_note IN VARCHAR2 DEFAULT NULL) IS
  BEGIN banner('ADMIN EDIT');
    IF NOT pkg_session.is_admin THEN require_admin_or_print; finish_line; RETURN; END IF;
    print_json_answer(pkg_admin.edit(p_table,p_row_key,p_column,p_new_value,p_note)); finish_line;
  END admin_edit;

  PROCEDURE admin_add(p_table IN VARCHAR2,p_payload_json IN CLOB,p_note IN VARCHAR2 DEFAULT NULL) IS
  BEGIN banner('ADMIN ADD');
    IF NOT pkg_session.is_admin THEN require_admin_or_print; finish_line; RETURN; END IF;
    print_json_answer(pkg_admin.add_row(p_table,p_payload_json,p_note)); finish_line;
  END admin_add;

  PROCEDURE history(p_table IN VARCHAR2 DEFAULT NULL,p_row_key IN VARCHAR2 DEFAULT NULL,p_limit IN NUMBER DEFAULT NULL) IS
  BEGIN
    banner('HISTORY');
    IF NOT pkg_session.is_admin THEN require_admin_or_print; finish_line; RETURN; END IF;
    IF p_limit IS NULL THEN print_json_answer(pkg_admin.history(p_table,p_row_key,20));
    ELSE print_json_answer(pkg_admin.history(p_table,p_row_key,p_limit)); END IF;
    finish_line;
  END history;

  PROCEDURE overview IS
  BEGIN banner('OVERVIEW');
    IF NOT pkg_session.is_admin THEN require_admin_or_print; finish_line; RETURN; END IF;
    print_json_answer(pkg_admin.overview); finish_line;
  END overview;

END pkg_console;
/
SHOW ERRORS

-- ===== 71_grants_step7.sql =====
-- 71_grants_step7.sql
GRANT EXECUTE ON pkg_console TO role_advisor_guest;
GRANT EXECUTE ON pkg_console TO role_advisor_admin;

SELECT grantee,table_name,privilege
  FROM user_tab_privs_made
 WHERE grantee IN ('ROLE_ADVISOR_GUEST','ROLE_ADVISOR_ADMIN')
   AND table_name='PKG_CONSOLE'
 ORDER BY grantee;

