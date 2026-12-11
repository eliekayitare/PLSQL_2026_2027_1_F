-- 11_interface_pkg.sql
-- Option B: PL/SQL interface package - one procedure per user action
-- Student: Mpole Qketzia (29027)
-- Run in SQL Developer with SET SERVEROUTPUT ON.

CREATE OR REPLACE PACKAGE pkg_interface AS
  PROCEDURE show_banner;
  PROCEDURE admin_create_user(p_actor VARCHAR2, p_username VARCHAR2, p_full_name VARCHAR2, p_role VARCHAR2);
  PROCEDURE admin_set_user_status(p_actor VARCHAR2, p_username VARCHAR2, p_status VARCHAR2);
  PROCEDURE officer_load_staging(p_actor VARCHAR2, p_batch_id OUT NUMBER);
  PROCEDURE officer_clean_load(p_actor VARCHAR2, p_batch_id NUMBER);
  PROCEDURE officer_load_report(p_actor VARCHAR2, p_batch_id NUMBER);
  PROCEDURE planner_compute_scores(p_actor VARCHAR2, p_period_id NUMBER DEFAULT 2021);
  PROCEDURE planner_region_ranking(p_actor VARCHAR2, p_period_id NUMBER DEFAULT 2021);
  PROCEDURE planner_equity_gaps(p_actor VARCHAR2);
  PROCEDURE planner_threshold_report(p_actor VARCHAR2);
  PROCEDURE planner_predictions(p_actor VARCHAR2, p_period_id NUMBER DEFAULT 2021);
  PROCEDURE view_alerts(p_actor VARCHAR2);
  PROCEDURE view_audit(p_actor VARCHAR2, p_limit NUMBER DEFAULT 20);
END pkg_interface;
/

CREATE OR REPLACE PACKAGE BODY pkg_interface AS

  PROCEDURE hr IS BEGIN DBMS_OUTPUT.PUT_LINE(RPAD('-',78,'-')); END;

  PROCEDURE show_banner IS
  BEGIN
    hr;
    DBMS_OUTPUT.PUT_LINE('HOUSEHOLD SERVICE-ACCESS EQUITY MONITOR (Nigeria MICS 2021)');
    DBMS_OUTPUT.PUT_LINE('Student: Mpole Qketzia (29027) | INSY 8311');
    hr;
  END;

  PROCEDURE admin_create_user(p_actor VARCHAR2, p_username VARCHAR2, p_full_name VARCHAR2, p_role VARCHAR2) IS
  BEGIN
    pkg_security_rules.assert_role(p_actor, SYS.ODCIVARCHAR2LIST('ADMIN'));
    INSERT INTO app_users(user_id,username,full_name,role_code,status)
    VALUES (seq_user.NEXTVAL, LOWER(TRIM(p_username)), TRIM(p_full_name), UPPER(TRIM(p_role)), 'ACTIVE');
    COMMIT;
    DBMS_OUTPUT.PUT_LINE('User created: '||p_username||' role='||p_role);
  EXCEPTION
    WHEN DUP_VAL_ON_INDEX THEN
      RAISE_APPLICATION_ERROR(-20023,'Username "'||p_username||'" already exists.');
  END;

  PROCEDURE admin_set_user_status(p_actor VARCHAR2, p_username VARCHAR2, p_status VARCHAR2) IS
  BEGIN
    pkg_security_rules.assert_role(p_actor, SYS.ODCIVARCHAR2LIST('ADMIN'));
    UPDATE app_users SET status = UPPER(TRIM(p_status)) WHERE username = LOWER(TRIM(p_username));
    IF SQL%ROWCOUNT = 0 THEN RAISE_APPLICATION_ERROR(-20010,'User "'||p_username||'" not found.'); END IF;
    COMMIT;
    DBMS_OUTPUT.PUT_LINE('User '||p_username||' status set to '||UPPER(p_status));
  END;

  PROCEDURE officer_load_staging(p_actor VARCHAR2, p_batch_id OUT NUMBER) IS
  BEGIN
    pkg_security_rules.assert_role(p_actor, SYS.ODCIVARCHAR2LIST('DATA_OFFICER','ADMIN'));
    pkg_data_load.load_staging_from_external(p_batch_id, p_actor);
  END;

  PROCEDURE officer_clean_load(p_actor VARCHAR2, p_batch_id NUMBER) IS
  BEGIN
    pkg_security_rules.assert_role(p_actor, SYS.ODCIVARCHAR2LIST('DATA_OFFICER','ADMIN'));
    pkg_data_load.clean_and_load(p_batch_id, p_actor);
  END;

  PROCEDURE officer_load_report(p_actor VARCHAR2, p_batch_id NUMBER) IS
  BEGIN
    pkg_security_rules.assert_role(p_actor, SYS.ODCIVARCHAR2LIST('DATA_OFFICER','ADMIN','PLANNER'));
    pkg_data_load.print_load_report(p_batch_id);
  END;

  PROCEDURE planner_compute_scores(p_actor VARCHAR2, p_period_id NUMBER DEFAULT 2021) IS
  BEGIN
    pkg_security_rules.assert_role(p_actor, SYS.ODCIVARCHAR2LIST('PLANNER','ADMIN'));
    pkg_equity_scoring.compute_scores(p_period_id, p_actor);
  END;

  PROCEDURE planner_region_ranking(p_actor VARCHAR2, p_period_id NUMBER DEFAULT 2021) IS
  BEGIN
    pkg_security_rules.assert_role(p_actor, SYS.ODCIVARCHAR2LIST('PLANNER','ADMIN','DATA_OFFICER'));
    hr; DBMS_OUTPUT.PUT_LINE('Q4: Region ranking by composite service-access score (period '||p_period_id||')'); hr;
    DBMS_OUTPUT.PUT_LINE(RPAD('RANK',5)||RPAD('STATE',22)||RPAD('ZONE',14)||RPAD('AVG',8)||RPAD('WATER',8)||RPAD('SANIT',8)||RPAD('ELEC',8)||'COOK');
    FOR r IN (
      SELECT score_rank, state_name, zone_name, avg_access_score, pct_improved_water, pct_improved_sanitation, pct_electricity, pct_clean_cooking
      FROM vw_q4_region_ranking WHERE period_id=p_period_id ORDER BY score_rank
    ) LOOP
      DBMS_OUTPUT.PUT_LINE(RPAD(r.score_rank,5)||RPAD(r.state_name,22)||RPAD(r.zone_name,14)||RPAD(r.avg_access_score,8)||
        RPAD(r.pct_improved_water,8)||RPAD(r.pct_improved_sanitation,8)||RPAD(r.pct_electricity,8)||r.pct_clean_cooking);
    END LOOP;
  END;

  PROCEDURE planner_equity_gaps(p_actor VARCHAR2) IS
  BEGIN
    pkg_security_rules.assert_role(p_actor, SYS.ODCIVARCHAR2LIST('PLANNER','ADMIN'));
    hr; DBMS_OUTPUT.PUT_LINE('Q2: Equity gaps by area and wealth quintile'); hr;
    DBMS_OUTPUT.PUT_LINE(RPAD('AREA',8)||RPAD('QUINTILE',10)||RPAD('HH',8)||RPAD('AVG_SCORE',10)||RPAD('WATER',8)||RPAD('SANIT',8)||'ELEC');
    FOR r IN (SELECT * FROM vw_q2_equity_gaps ORDER BY area_name, wealth_quintile) LOOP
      DBMS_OUTPUT.PUT_LINE(RPAD(r.area_name,8)||RPAD(r.wealth_quintile,10)||RPAD(r.households,8)||RPAD(r.avg_access_score,10)||
        RPAD(r.pct_improved_water,8)||RPAD(r.pct_improved_sanitation,8)||r.pct_electricity);
    END LOOP;
  END;

  PROCEDURE planner_threshold_report(p_actor VARCHAR2) IS
  BEGIN
    pkg_security_rules.assert_role(p_actor, SYS.ODCIVARCHAR2LIST('PLANNER','ADMIN'));
    hr; DBMS_OUTPUT.PUT_LINE('Q3: Regions below threshold flags'); hr;
    FOR r IN (SELECT * FROM vw_q3_region_thresholds ORDER BY state_name) LOOP
      DBMS_OUTPUT.PUT_LINE(RPAD(r.state_name,20)||' water='||r.water_flag||' sanit='||r.sanitation_flag||
        ' elec='||r.electricity_flag||' cook='||r.cooking_flag||
        ' | W='||r.pct_improved_water||' S='||r.pct_improved_sanitation||' E='||r.pct_electricity||' C='||r.pct_clean_cooking);
    END LOOP;
  END;

  PROCEDURE planner_predictions(p_actor VARCHAR2, p_period_id NUMBER DEFAULT 2021) IS
  BEGIN
    pkg_security_rules.assert_role(p_actor, SYS.ODCIVARCHAR2LIST('PLANNER','ADMIN'));
    pkg_prediction.generate_predictions(p_period_id, p_actor);
    pkg_prediction.print_prediction_report(p_period_id);
  END;

  PROCEDURE view_alerts(p_actor VARCHAR2) IS
  BEGIN
    pkg_security_rules.assert_role(p_actor, SYS.ODCIVARCHAR2LIST('PLANNER','ADMIN','DATA_OFFICER'));
    hr; DBMS_OUTPUT.PUT_LINE('Recent alerts'); hr;
    FOR r IN (SELECT * FROM (SELECT alert_id,alert_type,scope_level,scope_id,metric_value,threshold_value,SUBSTR(alert_message,1,90) msg,created_at FROM alerts ORDER BY created_at DESC) WHERE ROWNUM<=20) LOOP
      DBMS_OUTPUT.PUT_LINE('['||r.alert_id||'] '||r.alert_type||' '||r.scope_level||':'||r.scope_id||' val='||r.metric_value||' thr='||r.threshold_value||' | '||r.msg);
    END LOOP;
  END;

  PROCEDURE view_audit(p_actor VARCHAR2, p_limit NUMBER DEFAULT 20) IS
  BEGIN
    pkg_security_rules.assert_role(p_actor, SYS.ODCIVARCHAR2LIST('ADMIN'));
    hr; DBMS_OUTPUT.PUT_LINE('Recent audit log'); hr;
    FOR r IN (
      SELECT * FROM (
        SELECT audit_id, table_name, action_type, record_key, changed_by, TO_CHAR(changed_at,'YYYY-MM-DD HH24:MI:SS') ts
        FROM audit_log ORDER BY changed_at DESC
      ) WHERE ROWNUM <= p_limit
    ) LOOP
      DBMS_OUTPUT.PUT_LINE('['||r.audit_id||'] '||r.ts||' '||r.table_name||' '||r.action_type||' key='||r.record_key||' by='||r.changed_by);
    END LOOP;
  END;

END pkg_interface;
/
