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
  select count(*) into l_count from user_objects where object_name = 'NCD_RISK_PKG' and object_type = 'PACKAGE';
  if l_count = 0 then
    raise_application_error(-20002, 'ncd_risk_pkg not found - run 19_risk_prediction_objects.sql first');
  end if;
end;
/

create or replace view v_patient_conditions as
with latest as (
  select s.*, row_number() over (partition by s.patient_id order by s.screening_date desc, s.screening_id desc) as rn
    from v_screening_details s
)
select l.patient_id, l.patient_name, l.centre_id, l.centre_name, p.district_id, d.district_name,
       l.screening_id, l.screening_date, l.bmi,
       case when l.bmi < 18.5 then 'Underweight' when l.bmi < 25 then 'Normal'
            when l.bmi < 30 then 'Overweight' else 'Obese' end as bmi_category,
       l.systolic_bp, l.diastolic_bp,
       case when l.systolic_bp > 180 or l.diastolic_bp > 120 then 'Crisis'
            when l.systolic_bp >= 140 or l.diastolic_bp >= 90 then 'Stage 2'
            when l.systolic_bp >= 130 or l.diastolic_bp >= 80 then 'Stage 1'
            when l.systolic_bp >= 120 then 'Elevated'
            else 'Normal' end as bp_category,
       case when l.systolic_bp >= 140 or l.diastolic_bp >= 90 then 'Y' else 'N' end as hypertension,
       case when l.bmi >= 30 then 'Y' else 'N' end as obese,
       l.high_chol, l.smoker, l.risk_level as diabetes_risk, l.risk_score as diabetes_score
  from latest l
  join patients p on p.patient_id = l.patient_id
  join districts d on d.district_id = p.district_id
 where l.rn = 1;

create or replace view v_district_conditions as
select district_name,
       count(*) as patients_screened,
       sum(case when hypertension = 'Y' then 1 else 0 end) as hypertension,
       round(100 * avg(case when hypertension = 'Y' then 1 else 0 end), 1) as hypertension_pct,
       sum(case when obese = 'Y' then 1 else 0 end) as obese,
       round(100 * avg(case when obese = 'Y' then 1 else 0 end), 1) as obese_pct,
       sum(case when high_chol = 1 then 1 else 0 end) as high_cholesterol,
       sum(case when smoker = 1 then 1 else 0 end) as smokers,
       sum(case when diabetes_risk = 'High' then 1 else 0 end) as high_diabetes_risk
  from v_patient_conditions
 group by district_name;

create or replace package ncd_condition_pkg as
  function get_centre_conditions return sys_refcursor;

  function get_district_conditions return sys_refcursor;
end ncd_condition_pkg;
/

show errors

create or replace package body ncd_condition_pkg as

  function get_centre_conditions return sys_refcursor is
    l_centre number;
    l_cursor sys_refcursor;
  begin
    ncd_security_pkg.require_permission(ncd_security_pkg.c_view_centre_patients);
    l_centre := ncd_security_pkg.current_centre_id;
    open l_cursor for
      select patient_id, patient_name, screening_date, bmi, bmi_category, systolic_bp, diastolic_bp, bp_category,
             hypertension, obese, high_chol, smoker, diabetes_risk, diabetes_score
        from v_patient_conditions
       where centre_id = l_centre
       order by case bp_category when 'Crisis' then 1 when 'Stage 2' then 2 when 'Stage 1' then 3 else 4 end,
                bmi desc;
    return l_cursor;
  end get_centre_conditions;

  function get_district_conditions return sys_refcursor is
    l_cursor sys_refcursor;
  begin
    ncd_security_pkg.require_permission(ncd_security_pkg.c_view_aggregates);
    open l_cursor for select * from v_district_conditions order by district_name;
    return l_cursor;
  end get_district_conditions;

end ncd_condition_pkg;
/

show errors

column object_name format a28
column object_type format a14
column status      format a8
select object_name, object_type, status
  from user_objects
 where object_name in ('V_PATIENT_CONDITIONS', 'V_DISTRICT_CONDITIONS', 'NCD_CONDITION_PKG')
 order by object_name, object_type;

declare
  c_pwd  constant varchar2(20) := 'Ncd@2026';
  l_pass number := 0;
  l_fail number := 0;
  l_centre    number;
  l_district  number;
  l_p1        number;
  l_p2        number;
  l_s         number;
  l_dummy     number;
  l_rows      number;
  l_before    number;
  l_after     number;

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

  function login_code (p_email in varchar2, p_pwd in varchar2) return varchar2 is
    l_id number;
  begin
    ncd_security_pkg.logout;
    l_id := ncd_security_pkg.login(p_email, p_pwd);
    return 'OK';
  exception
    when others then
      return to_char(sqlcode);
  end login_code;

  procedure login_as (p_email in varchar2) is
  begin
    if login_code(p_email, c_pwd) <> 'OK' then
      raise_application_error(-20999, 'test login failed for ' || p_email);
    end if;
  end login_as;

  procedure cleanup is
  begin
    delete from risk_assessments
     where screening_id in (select screening_id from screenings
                             where patient_id in (select patient_id from patients where full_name like 'Cond Test%'));
    delete from screenings where patient_id in (select patient_id from patients where full_name like 'Cond Test%');
    delete from patients where full_name like 'Cond Test%';
    commit;
  end cleanup;

  function cond_value (p_patient in number, p_column in varchar2) return varchar2 is
    l_cursor sys_refcursor;
    l_id     number;
    l_name   varchar2(200);
    l_date   date;
    l_bmi    number;
    l_bmicat varchar2(20);
    l_sys    number;
    l_dia    number;
    l_bpcat  varchar2(20);
    l_hyp    varchar2(1);
    l_obese  varchar2(1);
    l_chol   number;
    l_smoker number;
    l_risk   varchar2(10);
    l_score  number;
  begin
    l_cursor := ncd_condition_pkg.get_centre_conditions;
    loop
      fetch l_cursor into l_id, l_name, l_date, l_bmi, l_bmicat, l_sys, l_dia, l_bpcat, l_hyp, l_obese, l_chol, l_smoker, l_risk, l_score;
      exit when l_cursor%notfound;
      if l_id = p_patient then
        close l_cursor;
        return case p_column when 'BP' then l_bpcat when 'BMI' then l_bmicat when 'HYP' then l_hyp when 'OBESE' then l_obese end;
      end if;
    end loop;
    close l_cursor;
    return 'none';
  end cond_value;
begin
  cleanup;
  select centre_id into l_centre from health_centres where centre_name = 'Gasabo Health Centre';
  select district_id into l_district from districts where district_name = 'Gasabo';

  login_as('nurse@ncdcare.test');
  l_p1 := ncd_patient_pkg.register_patient('Cond Test Hypertensive', 'M', add_months(trunc(sysdate), -600), null, l_district);
  l_s  := ncd_patient_pkg.record_screening(l_p1, 34, 165, 105, 1, 1, 0, 4);
  l_p2 := ncd_patient_pkg.register_patient('Cond Test Healthy', 'F', add_months(trunc(sysdate), -360), null, l_district);
  l_s  := ncd_patient_pkg.record_screening(l_p2, 22, 112, 72, 0, 0, 1, 2);

  heading('CONDITIONS SHOWN BY THE LATEST SCREENING');
  result_row('165/105 is blood pressure category', 'Stage 2', cond_value(l_p1, 'BP'));
  result_row('165/105 counts as hypertension', 'Y', cond_value(l_p1, 'HYP'));
  result_row('bmi 34 is category', 'Obese', cond_value(l_p1, 'BMI'));
  result_row('bmi 34 counts as obese', 'Y', cond_value(l_p1, 'OBESE'));
  result_row('112/72 is blood pressure category', 'Normal', cond_value(l_p2, 'BP'));
  result_row('112/72 does not count as hypertension', 'N', cond_value(l_p2, 'HYP'));
  result_row('bmi 22 is category', 'Normal', cond_value(l_p2, 'BMI'));

  update screenings set screening_date = screening_date - 10 where patient_id = l_p1;
  l_s := ncd_patient_pkg.record_screening(l_p1, 27, 128, 78, 1, 1, 0, 4);
  result_row('the newest screening is used (128/78)', 'Elevated', cond_value(l_p1, 'BP'));
  result_row('the newest screening is used (bmi 27)', 'Overweight', cond_value(l_p1, 'BMI'));

  heading('ROLES');
  login_as('manager@ncdcare.test');
  try_sql('district manager reads the district conditions',
    'declare c sys_refcursor; begin c := ncd_condition_pkg.get_district_conditions; close c; end;', 'OK');
  try_sql('district manager reads the conditions of patients',
    'declare c sys_refcursor; begin c := ncd_condition_pkg.get_centre_conditions; close c; end;', '-20104');
  login_as('nurse@ncdcare.test');
  try_sql('nurse reads the conditions of the centre',
    'declare c sys_refcursor; begin c := ncd_condition_pkg.get_centre_conditions; close c; end;', 'OK');
  try_sql('nurse reads the district conditions',
    'declare c sys_refcursor; begin c := ncd_condition_pkg.get_district_conditions; close c; end;', '-20104');
  login_as('admin@ncdcare.test');
  try_sql('admin reads the conditions of patients',
    'declare c sys_refcursor; begin c := ncd_condition_pkg.get_centre_conditions; close c; end;', '-20104');
  login_as('doctor2@ncdcare.test');
  result_row('a doctor of another centre does not see the patient', 'none', cond_value(l_p2, 'BP'));
  ncd_security_pkg.logout;

  cleanup;
  line(chr(10) || rpad('=', 98, '='));
  line(l_pass || ' passed, ' || l_fail || ' failed');
exception
  when others then
    rollback;
    cleanup;
    raise;
end;
/
