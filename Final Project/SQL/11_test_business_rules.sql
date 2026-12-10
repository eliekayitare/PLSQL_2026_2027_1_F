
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
   where object_name = 'NCD_SECURITY_PKG' and object_type = 'PACKAGE BODY' and status = 'VALID';
  if l_count = 0 then
    raise_application_error(-20002, 'ncd_security_pkg not found or invalid - run 08_security_package.sql first');
  end if;
  select count(*) into l_count from user_triggers where trigger_name like 'TRG\_%' escape '\' and status = 'ENABLED';
  if l_count < 14 then
    raise_application_error(-20003, 'the 14 business rule triggers were not found - run 10_business_rule_triggers.sql first');
  end if;
end;
/

declare
  c_pwd     constant varchar2(20) := 'Ncd@2026';
  c_tmp_doc constant varchar2(60) := 'brtest.doctor@ncdcare.test';
  c_tmp_nrs constant varchar2(60) := 'brtest.nurse@ncdcare.test';

  l_pass      number := 0;
  l_fail      number := 0;
  l_day       number := 0;
  l_admin     number;
  l_nurse     number;
  l_doctor    number;
  l_manager   number;
  l_tmp_doc   number;
  l_tmp_nrs   number;
  l_centre    number;
  l_district  number;
  l_p1        number;
  l_p2        number;
  l_scr       number;
  l_low       number;
  l_med       number;
  l_high      number;
  l_conf      number;
  l_susp      number;
  l_id        number;
  l_count     number;
  l_date      date;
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

  function nd return number is
  begin
    l_day := l_day + 1;
    return l_day;
  end nd;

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

  procedure try_insert (p_label in varchar2, p_sql in varchar2, p_expected in varchar2, p_id out number) is
    l_actual varchar2(20);
  begin
    p_id := null;
    begin
      execute immediate p_sql returning into p_id;
      l_actual := 'OK';
    exception
      when others then
        l_actual := to_char(sqlcode);
        p_id := null;
    end;
    result_row(p_label, p_expected, l_actual);
  end try_insert;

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

  function scr_sql (p_patient in number, p_by in number, p_day in number,
                    p_bmi in varchar2, p_sys in varchar2, p_dia in varchar2) return varchar2 is
  begin
    return 'insert into screenings (patient_id, centre_id, screened_by, screening_date, bmi, systolic_bp, diastolic_bp) values ('
        || p_patient || ', ' || l_centre || ', ' || p_by || ', trunc(sysdate) - ' || p_day || ', '
        || p_bmi || ', ' || p_sys || ', ' || p_dia || ')';
  end scr_sql;

  function patient_sql (p_name in varchar2, p_months in number) return varchar2 is
  begin
    return 'insert into patients (full_name, sex, date_of_birth, district_id, registered_centre_id) values ('''
        || p_name || ''', ''F'', add_months(trunc(sysdate), ' || p_months || '), ' || l_district || ', ' || l_centre
        || ') returning patient_id into :1';
  end patient_sql;

  procedure cleanup is
  begin
    delete from notifications
     where alert_id in (select alert_id from alerts
                         where patient_id in (select patient_id from patients where full_name like 'Rule Test%'));
    delete from alerts where patient_id in (select patient_id from patients where full_name like 'Rule Test%');
    delete from referrals
     where patient_id in (select patient_id from patients where full_name like 'Rule Test%');
    delete from follow_ups
     where patient_id in (select patient_id from patients where full_name like 'Rule Test%');
    delete from care_plans
     where diagnosis_id in (select diagnosis_id from diagnoses
                             where patient_id in (select patient_id from patients where full_name like 'Rule Test%'));
    update diagnoses
       set status = 'Ruled out', change_reason = 'test cleanup ' || diagnosis_id
     where patient_id in (select patient_id from patients where full_name like 'Rule Test%')
       and status = 'Confirmed';
    delete from diagnoses
     where patient_id in (select patient_id from patients where full_name like 'Rule Test%');
    delete from risk_assessments
     where screening_id in (select screening_id from screenings
                             where patient_id in (select patient_id from patients where full_name like 'Rule Test%'));
    delete from screenings
     where patient_id in (select patient_id from patients where full_name like 'Rule Test%');
    delete from notifications
     where alert_id in (select alert_id from alerts
                         where patient_id in (select patient_id from patients where full_name like 'Rule Test%'));
    delete from alerts where patient_id in (select patient_id from patients where full_name like 'Rule Test%');
    delete from patients where full_name like 'Rule Test%';
    delete from user_roles where user_id in (select user_id from app_users where email like 'brtest.%@ncdcare.test');
    delete from app_users where email like 'brtest.%@ncdcare.test';
    commit;
  end cleanup;
begin
  cleanup;
  select user_id into l_admin   from app_users where email = 'admin@ncdcare.test';
  select user_id into l_nurse   from app_users where email = 'nurse@ncdcare.test';
  select user_id into l_doctor  from app_users where email = 'doctor@ncdcare.test';
  select user_id into l_manager from app_users where email = 'manager@ncdcare.test';
  select centre_id into l_centre from health_centres where centre_name = 'Gasabo Health Centre';
  select district_id into l_district from districts where district_name = 'Gasabo';

  login_as('admin@ncdcare.test');
  l_tmp_doc := ncd_security_pkg.create_user('Brtest Doctor', c_tmp_doc, 'Strong#Pass1', 'Doctor', l_centre);
  l_tmp_nrs := ncd_security_pkg.create_user('Brtest Nurse', c_tmp_nrs, 'Strong#Pass1', 'Nurse', l_centre);
  ncd_security_pkg.set_user_active(l_tmp_doc, 'N');
  ncd_security_pkg.set_user_active(l_tmp_nrs, 'N');

  login_as('doctor@ncdcare.test');
  insert into patients (full_name, sex, date_of_birth, district_id, registered_centre_id)
  values ('Rule Test Patient', 'F', add_months(trunc(sysdate), -360), l_district, l_centre)
  returning patient_id into l_p1;
  insert into patients (full_name, sex, date_of_birth, district_id, registered_centre_id)
  values ('Rule Test Patient 2', 'M', add_months(trunc(sysdate), -480), l_district, l_centre)
  returning patient_id into l_p2;
  insert into screenings (patient_id, centre_id, screened_by, screening_date, bmi, systolic_bp, diastolic_bp)
  values (l_p1, l_centre, l_nurse, trunc(sysdate), 28, 130, 85) returning screening_id into l_scr;
  insert into risk_assessments (screening_id, risk_score, risk_level, method)
  values (l_scr, 0.1, 'Low', 'rule test low') returning assessment_id into l_low;
  insert into risk_assessments (screening_id, risk_score, risk_level, method)
  values (l_scr, 0.5, 'Medium', 'rule test medium') returning assessment_id into l_med;
  insert into risk_assessments (screening_id, risk_score, risk_level, method)
  values (l_scr, 0.9, 'High', 'rule test high') returning assessment_id into l_high;
  insert into diagnoses (patient_id, diagnosed_by, condition)
  values (l_p1, l_doctor, 'Type 2 diabetes') returning diagnosis_id into l_conf;
  update diagnoses set status = 'Confirmed', change_reason = 'lab result confirmed' where diagnosis_id = l_conf;
  insert into diagnoses (patient_id, diagnosed_by, condition)
  values (l_p1, l_doctor, 'Hypertension') returning diagnosis_id into l_susp;

  heading('RULE 1: every action checks the role; an inactive account cannot act');
  result_row('a deactivated user cannot log in', '-20102', login_code(c_tmp_doc, 'Strong#Pass1'));
  login_as('doctor@ncdcare.test');
  try_sql('a deactivated doctor cannot diagnose',
    'insert into diagnoses (patient_id, diagnosed_by, condition) values (' || l_p1 || ', ' || l_tmp_doc || ', ''Asthma'')',
    '-20203');
  try_sql('a deactivated nurse cannot record a screening',
    scr_sql(l_p1, l_tmp_nrs, 20, '25', '120', '80'), '-20209');
  ncd_security_pkg.logout;
  try_sql('nobody is logged in: any action is refused',
    'begin ncd_security_pkg.require_permission(''DIAGNOSE''); end;', '-20103');
  login_as('admin@ncdcare.test');
  ncd_security_pkg.set_user_active(l_tmp_doc, 'Y');
  login_as('doctor@ncdcare.test');
  try_insert('the same doctor, activated again, can diagnose',
    'insert into diagnoses (patient_id, diagnosed_by, condition) values (' || l_p1 || ', ' || l_tmp_doc
    || ', ''Asthma'') returning diagnosis_id into :1', 'OK', l_id);

  heading('RULE 2: only a Nurse or Doctor records a screening; only a Doctor diagnoses, plans care or refers');
  try_sql('screening recorded by a nurse', scr_sql(l_p1, l_nurse, nd, '25', '120', '80'), 'OK');
  try_sql('screening recorded by a doctor', scr_sql(l_p1, l_doctor, nd, '26', '121', '81'), 'OK');
  try_sql('screening recorded by an admin', scr_sql(l_p1, l_admin, 20, '25', '120', '80'), '-20209');
  try_sql('screening recorded by a district manager', scr_sql(l_p1, l_manager, 20, '25', '120', '80'), '-20209');
  try_sql('diagnosis made by a nurse',
    'insert into diagnoses (patient_id, diagnosed_by, condition) values (' || l_p1 || ', ' || l_nurse || ', ''Obesity'')',
    '-20203');
  try_sql('diagnosis made by a doctor',
    'insert into diagnoses (patient_id, diagnosed_by, condition) values (' || l_p1 || ', ' || l_doctor || ', ''Obesity'')',
    'OK');
  try_sql('care plan created by a nurse',
    'insert into care_plans (diagnosis_id, created_by, plan_details) values (' || l_conf || ', ' || l_nurse || ', ''diet'')',
    '-20210');
  try_sql('care plan created by a doctor',
    'insert into care_plans (diagnosis_id, created_by, plan_details) values (' || l_conf || ', ' || l_doctor || ', ''diet'')',
    'OK');
  try_sql('referral made by a nurse',
    'insert into referrals (patient_id, referred_by, assessment_id, destination_facility) values ('
    || l_p1 || ', ' || l_nurse || ', ' || l_high || ', ''Test Hospital'')', '-20211');
  try_sql('referral made by a doctor',
    'insert into referrals (patient_id, referred_by, assessment_id, destination_facility) values ('
    || l_p1 || ', ' || l_doctor || ', ' || l_high || ', ''Test Hospital'')', 'OK');

  heading('RULE 3: bmi 12-70 and valid blood pressure (on and just outside each limit)');
  try_sql('bmi 11.9 is refused',  scr_sql(l_p1, l_nurse, 20, '11.9', '120', '80'), '-2290');
  try_sql('bmi 12 is accepted',   scr_sql(l_p1, l_nurse, nd, '12', '120', '80'), 'OK');
  try_sql('bmi 70 is accepted',   scr_sql(l_p1, l_nurse, nd, '70', '120', '80'), 'OK');
  try_sql('bmi 70.1 is refused',  scr_sql(l_p1, l_nurse, 20, '70.1', '120', '80'), '-2290');
  try_sql('systolic 69 is refused',  scr_sql(l_p1, l_nurse, 20, '25', '69', '50'), '-2290');
  try_sql('systolic 70 is accepted', scr_sql(l_p1, l_nurse, nd, '25', '70', '60'), 'OK');
  try_sql('systolic 250 is accepted', scr_sql(l_p1, l_nurse, nd, '25', '250', '100'), 'OK');
  try_sql('systolic 251 is refused', scr_sql(l_p1, l_nurse, 20, '25', '251', '100'), '-2290');
  try_sql('diastolic 39 is refused', scr_sql(l_p1, l_nurse, 20, '25', '100', '39'), '-2290');
  try_sql('diastolic 40 is accepted', scr_sql(l_p1, l_nurse, nd, '25', '100', '40'), 'OK');
  try_sql('diastolic 150 is accepted', scr_sql(l_p1, l_nurse, nd, '25', '250', '150'), 'OK');
  try_sql('diastolic 151 is refused', scr_sql(l_p1, l_nurse, 20, '25', '250', '151'), '-2290');
  try_sql('systolic not above diastolic is refused', scr_sql(l_p1, l_nurse, 20, '25', '90', '90'), '-2290');

  heading('RULE 4: patients are 18 or older; one screening per patient per day');
  try_insert('a patient aged 17 is refused', patient_sql('Rule Test Age 17', -204), '-20201', l_id);
  try_insert('a patient aged exactly 18 is accepted', patient_sql('Rule Test Age 18', -216), 'OK', l_id);
  try_sql('changing a birth date to make a patient 17 is refused',
    'update patients set date_of_birth = add_months(trunc(sysdate), -204) where patient_id = ' || l_p1, '-20201');
  try_sql('a second screening of the same patient on the same day is refused',
    scr_sql(l_p1, l_nurse, 0, '26', '118', '78'), '-1');
  try_sql('a screening of another patient on the same day is accepted',
    scr_sql(l_p2, l_nurse, 0, '24', '115', '75'), 'OK');

  heading('RULE 5: a High risk assessment gets a follow-up within 30 days of the screening');
  select count(*) into l_count from follow_ups where assessment_id = l_low;
  result_row('a Low risk assessment creates no follow-up (follow-ups found)', '0', to_char(l_count));
  select count(*) into l_count from follow_ups where assessment_id = l_med;
  result_row('a Medium risk assessment creates no follow-up (follow-ups found)', '0', to_char(l_count));
  select count(*), max(scheduled_date) into l_count, l_date from follow_ups where assessment_id = l_high;
  result_row('a High risk assessment creates one follow-up (follow-ups found)', '1', to_char(l_count));
  result_row('that follow-up is due 30 days after the screening', 'yes',
             case when l_date = trunc(sysdate) + 30 then 'yes' else 'no' end);
  try_sql('another follow-up 31 days after the screening is refused',
    'insert into follow_ups (patient_id, assessment_id, centre_id, scheduled_date) values ('
    || l_p1 || ', ' || l_high || ', ' || l_centre || ', trunc(sysdate) + 31)', '-20212');
  try_sql('another follow-up 30 days after the screening is accepted',
    'insert into follow_ups (patient_id, assessment_id, centre_id, scheduled_date) values ('
    || l_p1 || ', ' || l_high || ', ' || l_centre || ', trunc(sysdate) + 30)', 'OK');
  try_sql('another follow-up 10 days after the screening is accepted',
    'insert into follow_ups (patient_id, assessment_id, centre_id, scheduled_date) values ('
    || l_p1 || ', ' || l_high || ', ' || l_centre || ', trunc(sysdate) + 10)', 'OK');
  update risk_assessments set risk_level = 'High', risk_score = 0.8 where assessment_id = l_med;
  select count(*) into l_count from follow_ups where assessment_id = l_med;
  result_row('a Medium assessment changed to High creates its follow-up (found)', '1', to_char(l_count));

  heading('RULE 6: a referral needs a High risk assessment or a Confirmed diagnosis');
  try_sql('referral based on a Low risk assessment',
    'insert into referrals (patient_id, referred_by, assessment_id, destination_facility) values ('
    || l_p1 || ', ' || l_doctor || ', ' || l_low || ', ''Test Hospital'')', '-20207');
  try_sql('referral based on a Suspected diagnosis',
    'insert into referrals (patient_id, referred_by, diagnosis_id, destination_facility) values ('
    || l_p1 || ', ' || l_doctor || ', ' || l_susp || ', ''Test Hospital'')', '-20207');
  try_sql('referral based on nothing',
    'insert into referrals (patient_id, referred_by, destination_facility) values ('
    || l_p1 || ', ' || l_doctor || ', ''Test Hospital'')', '-20207');
  try_sql('referral based on a High risk assessment',
    'insert into referrals (patient_id, referred_by, assessment_id, destination_facility) values ('
    || l_p1 || ', ' || l_doctor || ', ' || l_high || ', ''Test Hospital'')', 'OK');
  try_sql('referral based on a Confirmed diagnosis',
    'insert into referrals (patient_id, referred_by, diagnosis_id, destination_facility) values ('
    || l_p1 || ', ' || l_doctor || ', ' || l_conf || ', ''Test Hospital'')', 'OK');

  heading('RULE 7: a follow-up cannot be scheduled in the past');
  try_sql('a follow-up scheduled yesterday',
    'insert into follow_ups (patient_id, centre_id, scheduled_date) values (' || l_p1 || ', ' || l_centre
    || ', trunc(sysdate) - 1)', '-20206');
  try_sql('a follow-up scheduled today',
    'insert into follow_ups (patient_id, centre_id, scheduled_date) values (' || l_p1 || ', ' || l_centre
    || ', trunc(sysdate))', 'OK');
  try_sql('a follow-up scheduled tomorrow',
    'insert into follow_ups (patient_id, centre_id, scheduled_date) values (' || l_p1 || ', ' || l_centre
    || ', trunc(sysdate) + 1)', 'OK');
  line('note: marking a follow-up missed by more than 7 days as Defaulted is done by the scheduled job of the follow-up package');

  heading('RULE 8: a confirmed diagnosis cannot be deleted; every change needs a reason and is recorded');
  try_sql('deleting a confirmed diagnosis', 'delete from diagnoses where diagnosis_id = ' || l_conf, '-20204');
  try_sql('changing a diagnosis without a reason',
    'update diagnoses set condition = ''Pre-hypertension'' where diagnosis_id = ' || l_susp, '-20205');
  select count(*) into l_before from audit_log where table_name = 'DIAGNOSES' and record_id = to_char(l_susp);
  try_sql('changing a diagnosis with a reason',
    'update diagnoses set condition = ''Pre-hypertension'', change_reason = ''repeat reading is lower'' where diagnosis_id = '
    || l_susp, 'OK');
  select count(*) into l_after from audit_log where table_name = 'DIAGNOSES' and record_id = to_char(l_susp);
  result_row('that change is recorded in the history (new lines)', '1', to_char(l_after - l_before));
  try_sql('changing it again with the same reason',
    'update diagnoses set status = ''Ruled out'', change_reason = ''repeat reading is lower'' where diagnosis_id = '
    || l_susp, '-20205');
  try_sql('changing the diagnosis date without a new reason',
    'update diagnoses set diagnosis_date = diagnosis_date - 1 where diagnosis_id = ' || l_susp, '-20205');
  try_sql('a history line cannot be updated',
    'update audit_log set reason = ''changed'' where log_id = (select min(log_id) from audit_log)', '-20208');
  try_sql('a history line cannot be deleted',
    'delete from audit_log where log_id = (select min(log_id) from audit_log)', '-20208');
  try_sql('a diagnosis that is not confirmed can be deleted',
    'delete from diagnoses where diagnosis_id = ' || l_susp, 'OK');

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

column table_name format a12
column action     format a8
column reason     format a28
column new_value  format a60
select log_id, user_id, record_id, action, new_value, reason
  from (select log_id, user_id, record_id, action, new_value, reason
          from audit_log
         where table_name = 'DIAGNOSES'
         order by log_id desc
         fetch first 8 rows only)
 order by log_id;
