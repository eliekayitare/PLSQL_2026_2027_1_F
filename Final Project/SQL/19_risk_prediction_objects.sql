set verify off
set serveroutput on size unlimited
set linesize 200
set timing on

declare
  l_count number;
begin
  if user <> 'NCD_CARE' then
    raise_application_error(-20001, 'connected as ' || user || ' - run this script as ncd_care');
  end if;
  select count(*) into l_count from user_objects
   where object_name = 'NCD_PATIENT_PKG' and object_type = 'PACKAGE BODY' and status = 'VALID';
  if l_count = 0 then
    raise_application_error(-20002, 'ncd_patient_pkg not found or invalid - run 12_patient_screening_package.sql first');
  end if;
end;
/

merge into system_config c
using (select 'risk_medium_threshold' as config_key, '0.15' as config_value,
              'a score from this value is Medium risk (tune after training the model)' as description from dual
       union all select 'risk_high_threshold', '0.35',
              'a score from this value is High risk (tune after training the model)' from dual
       union all select 'risk_model_method', 'python_logreg_v1',
              'method name that python stores with its predictions' from dual) s
   on (c.config_key = s.config_key)
 when matched then update set c.description = s.description
 when not matched then insert (config_key, config_value, description)
      values (s.config_key, s.config_value, s.description);
commit;

create or replace view v_risk_training_data as
select r.highbp as high_bp, r.highchol as high_chol, r.bmi, r.smoker, r.physactivity as phys_activity,
       r.genhlth as gen_health, r.age as age_category, r.sex, r.diabetes_binary as diabetes
  from brfss_respondents r;

create or replace package ncd_risk_pkg as

  function level_for_score (p_score in number) return varchar2;

  function age_category (p_date_of_birth in date, p_on_date in date) return number;

  function get_model_inputs (p_screening_id in number) return sys_refcursor;

  function get_unscored_screenings return sys_refcursor;

  function store_prediction (p_screening_id in number, p_risk_score in number, p_method in varchar2) return number;

  function get_latest_prediction (p_patient_id in number) return sys_refcursor;
  function get_prediction_history (p_patient_id in number) return sys_refcursor;
end ncd_risk_pkg;
/

show errors

create or replace package body ncd_risk_pkg as

  function screening_patient (p_screening_id in number) return number is
    l_patient number;
  begin
    begin
      select patient_id into l_patient from screenings where screening_id = p_screening_id;
    exception
      when no_data_found then
        raise_application_error(-20316, 'screening not found');
    end;
    ncd_patient_pkg.require_patient_access(l_patient);
    return l_patient;
  end screening_patient;

  function level_for_score (p_score in number) return varchar2 is
    l_high   number := ncd_trg_support_pkg.config_number('risk_high_threshold', 0.35);
    l_medium number := ncd_trg_support_pkg.config_number('risk_medium_threshold', 0.15);
  begin
    if p_score >= l_high then
      return 'High';
    elsif p_score >= l_medium then
      return 'Medium';
    end if;
    return 'Low';
  end level_for_score;

  function age_category (p_date_of_birth in date, p_on_date in date) return number is
    l_age number := floor(months_between(trunc(p_on_date), p_date_of_birth) / 12);
  begin
    return case when l_age < 25 then 1 when l_age < 30 then 2 when l_age < 35 then 3 when l_age < 40 then 4
                when l_age < 45 then 5 when l_age < 50 then 6 when l_age < 55 then 7 when l_age < 60 then 8
                when l_age < 65 then 9 when l_age < 70 then 10 when l_age < 75 then 11 when l_age < 80 then 12
                else 13 end;
  end age_category;

  function get_model_inputs (p_screening_id in number) return sys_refcursor is
    l_patient number;
    l_cursor  sys_refcursor;
  begin
    ncd_security_pkg.require_permission(ncd_security_pkg.c_record_screening);
    l_patient := screening_patient(p_screening_id);
    open l_cursor for
      select s.screening_id, s.patient_id,
             case when s.systolic_bp >= 140 or s.diastolic_bp >= 90 then 1 else 0 end as high_bp,
             s.high_chol, s.bmi, s.smoker, s.phys_activity, s.gen_health,
             ncd_risk_pkg.age_category(p.date_of_birth, s.screening_date) as age_category,
             case when p.sex = 'M' then 1 else 0 end as sex
        from screenings s
        join patients p on p.patient_id = s.patient_id
       where s.screening_id = p_screening_id;
    return l_cursor;
  end get_model_inputs;

  function get_unscored_screenings return sys_refcursor is
    l_centre number;
    l_cursor sys_refcursor;
  begin
    ncd_security_pkg.require_permission(ncd_security_pkg.c_record_screening);
    l_centre := ncd_security_pkg.current_centre_id;
    open l_cursor for
      select s.screening_id, s.patient_id, p.full_name as patient_name, s.screening_date,
             s.bmi, s.systolic_bp, s.diastolic_bp
        from screenings s
        join patients p on p.patient_id = s.patient_id
       where p.registered_centre_id = l_centre
         and not exists (select 1 from risk_assessments r where r.screening_id = s.screening_id)
       order by s.screening_date desc, s.screening_id desc;
    return l_cursor;
  end get_unscored_screenings;

  function store_prediction (p_screening_id in number, p_risk_score in number, p_method in varchar2) return number is
    l_patient number;
    l_level   varchar2(10);
    l_id      number;
  begin
    ncd_security_pkg.require_permission(ncd_security_pkg.c_record_screening);
    l_patient := screening_patient(p_screening_id);
    if p_risk_score is null or p_risk_score < 0 or p_risk_score > 1 then
      raise_application_error(-20308, 'the risk score must be between 0 and 1');
    end if;
    if trim(p_method) is null then
      raise_application_error(-20317, 'the method name is required');
    end if;

    l_level := level_for_score(p_risk_score);

    select max(assessment_id) into l_id
      from risk_assessments
     where screening_id = p_screening_id
       and method = trim(p_method);

    if l_id is not null then
      update risk_assessments
         set risk_score  = p_risk_score,
             risk_level  = l_level,
             assessed_at = systimestamp
       where assessment_id = l_id;
    else
      insert into risk_assessments (screening_id, risk_score, risk_level, method)
      values (p_screening_id, p_risk_score, l_level, trim(p_method))
      returning assessment_id into l_id;
    end if;
    return l_id;
  end store_prediction;

  function get_latest_prediction (p_patient_id in number) return sys_refcursor is
    l_cursor sys_refcursor;
  begin
    ncd_patient_pkg.require_patient_access(p_patient_id);
    open l_cursor for
      select assessment_id, screening_id, screening_date, risk_score, risk_level, method, assessed_at
        from (select ra.assessment_id, ra.screening_id, s.screening_date, ra.risk_score, ra.risk_level, ra.method,
                     ra.assessed_at,
                     row_number() over (order by s.screening_date desc, ra.assessed_at desc, ra.assessment_id desc) as rn
                from risk_assessments ra
                join screenings s on s.screening_id = ra.screening_id
               where s.patient_id = p_patient_id)
       where rn = 1;
    return l_cursor;
  end get_latest_prediction;

  function get_prediction_history (p_patient_id in number) return sys_refcursor is
    l_cursor sys_refcursor;
  begin
    ncd_patient_pkg.require_patient_access(p_patient_id);
    open l_cursor for
      select ra.assessment_id, ra.screening_id, s.screening_date, ra.risk_score, ra.risk_level, ra.method, ra.assessed_at
        from risk_assessments ra
        join screenings s on s.screening_id = ra.screening_id
       where s.patient_id = p_patient_id
       order by s.screening_date desc, ra.assessed_at desc, ra.assessment_id desc;
    return l_cursor;
  end get_prediction_history;

end ncd_risk_pkg;
/

show errors

column object_name format a24
column object_type format a14
column status      format a8
select object_name, object_type, status
  from user_objects
 where object_name in ('V_RISK_TRAINING_DATA', 'NCD_RISK_PKG')
 order by object_type, object_name;

column config_key   format a24
column config_value format a18
select config_key, config_value
  from system_config
 where config_key like 'risk\_%' escape '\'
 order by config_key;

select (select count(*) from v_risk_training_data) as training_rows,
       (select count(*) from brfss_respondents) as respondents,
       (select round(100 * avg(diabetes), 1) from v_risk_training_data) as diabetes_pct
  from dual;

declare
  c_pwd  constant varchar2(20) := 'Ncd@2026';
  l_pass number := 0;
  l_fail number := 0;
  l_nurse     number;
  l_centre    number;
  l_district  number;
  l_p         number;
  l_s1        number;
  l_s2        number;
  l_a         number;
  l_x         number;
  l_c         number;
  l_n         number;
  l_high      number := ncd_trg_support_pkg.config_number('risk_high_threshold', 0.35);
  l_medium    number := ncd_trg_support_pkg.config_number('risk_medium_threshold', 0.15);
  l_level     risk_assessments.risk_level%type;

  procedure line (p_text in varchar2) is
  begin
    dbms_output.put_line(p_text);
  end line;

  procedure heading (p_title in varchar2) is
  begin
    line(chr(10) || p_title);
    line(rpad('test', 70) || rpad('expected', 10) || rpad('actual', 10) || 'result');
    line(rpad('-', 98, '-'));
  end heading;

  procedure result_row (p_label in varchar2, p_expected in varchar2, p_actual in varchar2) is
    l_result varchar2(4);
  begin
    if p_expected = p_actual then
      l_pass := l_pass + 1;
      l_result := 'PASS';
    else
      l_fail := l_fail + 1;
      l_result := 'FAIL';
    end if;
    line(rpad(p_label, 70) || rpad(p_expected, 10) || rpad(p_actual, 10) || l_result);
  end result_row;

  procedure try_sql (p_label in varchar2, p_sql in varchar2, p_expected in varchar2) is
    l_actual varchar2(20);
  begin
    begin
      execute immediate p_sql;
      l_actual := 'OK';
    exception
      when others then
        l_actual := to_char(sqlcode);
    end;
    result_row(p_label, p_expected, l_actual);
  end try_sql;

  procedure try_func (p_label in varchar2, p_block in varchar2, p_expected in varchar2, p_result out number) is
    l_actual varchar2(20);
  begin
    p_result := null;
    begin
      execute immediate p_block using out p_result;
      l_actual := 'OK';
    exception
      when others then
        l_actual := to_char(sqlcode);
        p_result := null;
    end;
    result_row(p_label, p_expected, l_actual);
  end try_func;

  function login_code (p_email in varchar2, p_pwd in varchar2) return varchar2 is
    l_dummy number;
  begin
    ncd_security_pkg.logout;
    l_dummy := ncd_security_pkg.login(p_email, p_pwd);
    return 'OK';
  exception
    when others then
      return to_char(sqlcode);
  end login_code;

  procedure login_as (p_email in varchar2) is
  begin
    if login_code(p_email, c_pwd) <> 'OK' then
      raise_application_error(-20999, 'test login failed for ' || p_email || ' - was 07_seed_reference_data.sql run?');
    end if;
  end login_as;
  procedure cleanup is
  begin
    delete from notifications
     where alert_id in (select alert_id from alerts
                         where patient_id in (select patient_id from patients where full_name like 'Risk Test%'));
    delete from alerts where patient_id in (select patient_id from patients where full_name like 'Risk Test%');
    delete from follow_ups where patient_id in (select patient_id from patients where full_name like 'Risk Test%');
    delete from risk_assessments
     where screening_id in (select screening_id from screenings
                             where patient_id in (select patient_id from patients where full_name like 'Risk Test%'));
    delete from screenings where patient_id in (select patient_id from patients where full_name like 'Risk Test%');
    delete from patients where full_name like 'Risk Test%';
    commit;
  end cleanup;

  function inputs_block (p_screening in number, p_pick in varchar2) return varchar2 is
  begin
    return 'declare c sys_refcursor; a number; b number; d number; e number; f number; g number; h number; i number; '
        || 'j number; k number; begin c := ncd_risk_pkg.get_model_inputs(' || p_screening || '); '
        || 'fetch c into a, b, d, e, f, g, h, i, j, k; close c; :1 := ' || p_pick || '; end;';
  end inputs_block;

  function unscored_block (p_screening in number) return varchar2 is
  begin
    return 'declare c sys_refcursor; a number; b number; n varchar2(100); d date; e number; f number; g number; '
        || 'k number := 0; begin c := ncd_risk_pkg.get_unscored_screenings; loop fetch c into a, b, n, d, e, f, g; '
        || 'exit when c%notfound; if a = ' || p_screening || ' then k := k + 1; end if; end loop; close c; :1 := k; end;';
  end unscored_block;
begin
  cleanup;
  select user_id into l_nurse from app_users where email = 'nurse@ncdcare.test';
  select centre_id into l_centre from health_centres where centre_name = 'Gasabo Health Centre';
  select district_id into l_district from districts where district_name = 'Gasabo';

  heading('HELPER FUNCTIONS');
  result_row('a score on the High threshold is High', 'High', ncd_risk_pkg.level_for_score(l_high));
  result_row('a score just under the High threshold is Medium', 'Medium', ncd_risk_pkg.level_for_score(l_high - 0.0001));
  result_row('a score on the Medium threshold is Medium', 'Medium', ncd_risk_pkg.level_for_score(l_medium));
  result_row('a score just under the Medium threshold is Low', 'Low', ncd_risk_pkg.level_for_score(l_medium - 0.0001));
  result_row('a score of 0 is Low', 'Low', ncd_risk_pkg.level_for_score(0));
  result_row('a score of 1 is High', 'High', ncd_risk_pkg.level_for_score(1));
  result_row('age 18 is category 1', '1', to_char(ncd_risk_pkg.age_category(add_months(trunc(sysdate), -216), trunc(sysdate))));
  result_row('age 30 is category 3', '3', to_char(ncd_risk_pkg.age_category(add_months(trunc(sysdate), -360), trunc(sysdate))));
  result_row('age 59 is category 8', '8', to_char(ncd_risk_pkg.age_category(add_months(trunc(sysdate), -708), trunc(sysdate))));
  result_row('age 85 is category 13', '13', to_char(ncd_risk_pkg.age_category(add_months(trunc(sysdate), -1020), trunc(sysdate))));

  login_as('nurse@ncdcare.test');
  l_p := ncd_patient_pkg.register_patient('Risk Test Patient', 'M', add_months(trunc(sysdate), -360), null, l_district);
  l_s1 := ncd_patient_pkg.record_screening(l_p, 31.5, 150, 95, 1, 1, 0, 4);
  l_s2 := ncd_patient_pkg.record_screening(l_p, 24, 118, 76, 0, 0, 1, 2, p_screening_date => trunc(sysdate) - 1);

  heading('MODEL INPUTS');
  try_func('nurse reads the high blood pressure feature of 150/95', inputs_block(l_s1, 'd'), 'OK', l_x);
  result_row('  high_bp is 1', '1', to_char(l_x));
  try_func('nurse reads the high blood pressure feature of 118/76', inputs_block(l_s2, 'd'), 'OK', l_x);
  result_row('  high_bp is 0', '0', to_char(l_x));
  try_func('nurse reads the bmi feature', inputs_block(l_s1, 'f'), 'OK', l_x);
  result_row('  bmi is 31.5', '31.5', to_char(l_x));
  try_func('nurse reads the age category feature', inputs_block(l_s1, 'j'), 'OK', l_x);
  result_row('  age 30 is category 3', '3', to_char(l_x));
  try_func('nurse reads the sex feature', inputs_block(l_s1, 'k'), 'OK', l_x);
  result_row('  a male patient is 1', '1', to_char(l_x));
  login_as('doctor2@ncdcare.test');
  try_func('doctor of another health centre reads the features', inputs_block(l_s1, 'd'), '-20303', l_x);
  login_as('manager@ncdcare.test');
  try_func('district manager reads the features', inputs_block(l_s1, 'd'), '-20104', l_x);
  login_as('nurse@ncdcare.test');
  try_func('nurse reads the features of a screening that does not exist', inputs_block(0, 'd'), '-20316', l_x);

  heading('SCREENINGS WAITING FOR A SCORE');
  try_func('nurse lists the unscored screenings (the first screening is there)', unscored_block(l_s1), 'OK', l_c);
  result_row('  found once', '1', to_char(l_c));
  login_as('doctor2@ncdcare.test');
  try_func('doctor of another health centre lists them (the first screening is not there)', unscored_block(l_s1), 'OK', l_c);
  result_row('  found zero times', '0', to_char(l_c));

  heading('STORING PREDICTIONS');
  login_as('manager@ncdcare.test');
  try_func('district manager stores a prediction',
    'begin :1 := ncd_risk_pkg.store_prediction(' || l_s1 || ', 0.5, ''risk_test''); end;', '-20104', l_x);
  login_as('doctor2@ncdcare.test');
  try_func('doctor of another health centre stores a prediction',
    'begin :1 := ncd_risk_pkg.store_prediction(' || l_s1 || ', 0.5, ''risk_test''); end;', '-20303', l_x);
  login_as('nurse@ncdcare.test');
  try_func('nurse stores a score of 1.5',
    'begin :1 := ncd_risk_pkg.store_prediction(' || l_s1 || ', 1.5, ''risk_test''); end;', '-20308', l_x);
  try_func('nurse stores a negative score',
    'begin :1 := ncd_risk_pkg.store_prediction(' || l_s1 || ', -0.1, ''risk_test''); end;', '-20308', l_x);
  try_func('nurse stores a score without a method',
    'begin :1 := ncd_risk_pkg.store_prediction(' || l_s1 || ', 0.5, null); end;', '-20317', l_x);
  try_func('nurse stores a prediction for a screening that does not exist',
    'begin :1 := ncd_risk_pkg.store_prediction(0, 0.5, ''risk_test''); end;', '-20316', l_x);
  try_func('nurse stores a High score (0.60)',
    'begin :1 := ncd_risk_pkg.store_prediction(' || l_s1 || ', 0.60, ''risk_test''); end;', 'OK', l_a);
  select risk_level into l_level from risk_assessments where assessment_id = l_a;
  result_row('  the level is High', 'High', l_level);
  select count(*) into l_n from follow_ups where assessment_id = l_a;
  result_row('  the 30-day follow-up was created by the trigger', '1', to_char(l_n));
  select count(*) into l_n from alerts where patient_id = l_p and alert_type = 'HIGH_RISK';
  result_row('  the alert exists when 16_alerts_notifications.sql has run (1) or not yet (0)', 'ok',
             case when l_n in (0, 1) then 'ok' else 'bad' end);
  try_func('nurse scores the same method again with a Low score (0.05)',
    'begin :1 := ncd_risk_pkg.store_prediction(' || l_s1 || ', 0.05, ''risk_test''); end;', 'OK', l_x);
  result_row('  the same assessment was updated, not duplicated', to_char(l_a), to_char(l_x));
  select risk_level into l_level from risk_assessments where assessment_id = l_a;
  result_row('  the level is now Low', 'Low', l_level);
  select count(*) into l_n from risk_assessments where screening_id = l_s1;
  result_row('  the screening still has one assessment', '1', to_char(l_n));
  try_func('nurse stores a Medium score for the second screening',
    'begin :1 := ncd_risk_pkg.store_prediction(' || l_s2 || ', ' || to_char(l_medium + 0.01, 'FM0.00') || ', ''risk_test''); end;',
    'OK', l_x);
  select risk_level into l_level from risk_assessments where assessment_id = l_x;
  result_row('  the level is Medium', 'Medium', l_level);
  select count(*) into l_n from follow_ups f join risk_assessments r on r.assessment_id = f.assessment_id where r.assessment_id = l_x;
  result_row('  a Medium score creates no follow-up', '0', to_char(l_n));
  try_func('nurse lists the unscored screenings again (the first screening is gone)', unscored_block(l_s1), 'OK', l_c);
  result_row('  found zero times', '0', to_char(l_c));

  heading('READING PREDICTIONS');
  try_sql('nurse reads the latest prediction',
    'declare c sys_refcursor; begin c := ncd_risk_pkg.get_latest_prediction(' || l_p || '); close c; end;', 'OK');
  try_sql('nurse reads the prediction history',
    'declare c sys_refcursor; begin c := ncd_risk_pkg.get_prediction_history(' || l_p || '); close c; end;', 'OK');
  login_as('doctor2@ncdcare.test');
  try_sql('doctor of another health centre reads the latest prediction',
    'declare c sys_refcursor; begin c := ncd_risk_pkg.get_latest_prediction(' || l_p || '); close c; end;', '-20303');
  login_as('manager@ncdcare.test');
  try_sql('district manager reads the prediction history',
    'declare c sys_refcursor; begin c := ncd_risk_pkg.get_prediction_history(' || l_p || '); close c; end;', '-20104');

  cleanup;
  ncd_security_pkg.logout;
  line(chr(10) || rpad('=', 98, '='));
  line(l_pass || ' passed, ' || l_fail || ' failed');
exception
  when others then
    rollback;
    cleanup;
    ncd_security_pkg.logout;
    raise;
end;
/
