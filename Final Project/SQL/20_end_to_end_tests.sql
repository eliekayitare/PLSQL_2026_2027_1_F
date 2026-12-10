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
   where object_type = 'PACKAGE BODY' and status = 'VALID'
     and object_name in ('NCD_SECURITY_PKG', 'NCD_PATIENT_PKG', 'NCD_REFERENCE_PKG', 'NCD_CLINICAL_PKG', 'NCD_FOLLOWUP_PKG',
                         'NCD_FOLLOWUP_JOB_PKG', 'NCD_ALERT_PKG', 'NCD_AUDIT_PKG', 'NCD_REPORT_PKG', 'NCD_RISK_PKG');
  if l_count < 10 then
    raise_application_error(-20002, 'a package is missing or invalid - run scripts 08 and 12 to 19 first (script 21 lists them)');
  end if;
end;
/

declare
  c_pwd  constant varchar2(20) := 'Ncd@2026';
  l_pass number := 0;
  l_fail number := 0;
  l_district  number;
  l_centre    number;
  l_nurse     number;
  l_ph        number;
  l_sh        number;
  l_ah        number;
  l_fh        number;
  l_alert     number;
  l_dh        number;
  l_cp        number;
  l_ref       number;
  l_pl        number;
  l_sl        number;
  l_al        number;
  l_fl        number;
  l_alert2    number;
  l_tmp       number;
  l_x         number;
  l_c         number;
  l_n         number;
  l_u         number;
  l_before    number;
  l_after     number;
  l_date      date;
  l_text      varchar2(20);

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
                         where patient_id in (select patient_id from patients where full_name like 'E2E Test%'));
    delete from alerts where patient_id in (select patient_id from patients where full_name like 'E2E Test%');
    delete from referrals where patient_id in (select patient_id from patients where full_name like 'E2E Test%');
    delete from follow_ups where patient_id in (select patient_id from patients where full_name like 'E2E Test%');
    delete from care_plans
     where diagnosis_id in (select diagnosis_id from diagnoses
                             where patient_id in (select patient_id from patients where full_name like 'E2E Test%'));
    update diagnoses set status = 'Ruled out', change_reason = 'test cleanup ' || diagnosis_id
     where patient_id in (select patient_id from patients where full_name like 'E2E Test%') and status = 'Confirmed';
    delete from diagnoses where patient_id in (select patient_id from patients where full_name like 'E2E Test%');
    delete from risk_assessments
     where screening_id in (select screening_id from screenings
                             where patient_id in (select patient_id from patients where full_name like 'E2E Test%'));
    delete from screenings where patient_id in (select patient_id from patients where full_name like 'E2E Test%');
    delete from notifications
     where alert_id in (select alert_id from alerts
                         where patient_id in (select patient_id from patients where full_name like 'E2E Test%'));
    delete from alerts where patient_id in (select patient_id from patients where full_name like 'E2E Test%');
    delete from patients where full_name like 'E2E Test%';
    delete from user_roles where user_id in (select user_id from app_users where email like 'e2e.%@ncdcare.test');
    delete from app_users where email like 'e2e.%@ncdcare.test';
    commit;
  end cleanup;

  function notes_for (p_alert in number, p_email in varchar2) return number is
    l_count number;
  begin
    select count(*) into l_count
      from notifications n join app_users u on u.user_id = n.user_id
     where n.alert_id = p_alert and u.email = p_email;
    return l_count;
  end notes_for;

  function alerts_of (p_patient in number, p_type in varchar2) return number is
    l_count number;
  begin
    select count(*) into l_count from alerts where patient_id = p_patient and alert_type = p_type;
    return l_count;
  end alerts_of;

  function followup_status (p_id in number) return varchar2 is
    l_status follow_ups.status%type;
  begin
    select status into l_status from follow_ups where followup_id = p_id;
    return l_status;
  end followup_status;

  function open_alert_block (p_alert in number) return varchar2 is
  begin
    return 'declare c sys_refcursor; a number; b number; n varchar2(100); t varchar2(40); m varchar2(300); s varchar2(10); '
        || 'd timestamp; k number := 0; begin c := ncd_alert_pkg.get_open_alerts; loop fetch c into a, b, n, t, m, s, d; '
        || 'exit when c%notfound; if a = ' || p_alert || ' then k := k + 1; end if; end loop; close c; :1 := k; end;';
  end open_alert_block;

  function lines_block (p_call in varchar2) return varchar2 is
  begin
    return 'declare c sys_refcursor; a number; b timestamp; d number; e varchar2(100); f varchar2(120); g varchar2(30); '
        || 'h varchar2(50); i varchar2(10); j varchar2(4000); k varchar2(4000); m varchar2(300); n number := 0; '
        || 'begin c := ' || p_call || '; loop fetch c into a, b, d, e, f, g, h, i, j, k, m; exit when c%notfound; '
        || 'n := n + 1; end loop; close c; :1 := n; end;';
  end lines_block;

  function open_cursor_block (p_call in varchar2) return varchar2 is
  begin
    return 'declare c sys_refcursor; begin c := ' || p_call || '; close c; end;';
  end open_cursor_block;
begin
  cleanup;
  select district_id into l_district from districts where district_name = 'Gasabo';
  select centre_id into l_centre from health_centres where centre_name = 'Gasabo Health Centre';
  select high_risk into l_before from (select nvl(max(high_risk), 0) as high_risk from v_district_risk_summary where district_name = 'Gasabo');

  heading('SCENARIO A: A HIGH RISK PATIENT, FROM REGISTRATION TO CLOSED FOLLOW-UP');
  login_as('nurse@ncdcare.test');
  try_func('nurse registers the patient',
    'begin :1 := ncd_patient_pkg.register_patient(''E2E Test High'', ''F'', add_months(trunc(sysdate), -660), ''0782000001'', '
    || l_district || '); end;', 'OK', l_ph);
  try_func('nurse records the screening (bmi 34, pressure 165/105)',
    'begin :1 := ncd_patient_pkg.record_screening(' || l_ph || ', 34, 165, 105, 1, 1, 0, 4, ''end to end test''); end;', 'OK', l_sh);
  try_func('nurse lists the screenings waiting for a score (this one is there)',
    'declare c sys_refcursor; a number; b number; n varchar2(100); d date; e number; f number; g number; k number := 0; '
    || 'begin c := ncd_risk_pkg.get_unscored_screenings; loop fetch c into a, b, n, d, e, f, g; exit when c%notfound; '
    || 'if a = ' || l_sh || ' then k := k + 1; end if; end loop; close c; :1 := k; end;', 'OK', l_c);
  result_row('  the screening is waiting', '1', to_char(l_c));
  try_func('python stores the prediction through the nurse session (score 0.62)',
    'begin :1 := ncd_risk_pkg.store_prediction(' || l_sh || ', 0.62, ''e2e_model''); end;', 'OK', l_ah);
  select risk_level into l_text from risk_assessments where assessment_id = l_ah;
  result_row('  the level is High', 'High', l_text);
  select count(*), max(scheduled_date) into l_n, l_date from follow_ups where assessment_id = l_ah;
  result_row('  one follow-up was created automatically', '1', to_char(l_n));
  result_row('  it is due 30 days after the screening', 'yes', case when l_date = trunc(sysdate) + 30 then 'yes' else 'no' end);
  select followup_id into l_fh from follow_ups where assessment_id = l_ah;
  result_row('  one HIGH_RISK alert was raised', '1', to_char(alerts_of(l_ph, 'HIGH_RISK')));
  select alert_id into l_alert from alerts where patient_id = l_ph and alert_type = 'HIGH_RISK';
  result_row('  the nurse is notified', '1', to_char(notes_for(l_alert, 'nurse@ncdcare.test')));
  result_row('  the doctor is notified', '1', to_char(notes_for(l_alert, 'doctor@ncdcare.test')));
  result_row('  the district manager is notified', '1', to_char(notes_for(l_alert, 'manager@ncdcare.test')));
  result_row('  the doctor of another health centre is not notified', '0', to_char(notes_for(l_alert, 'doctor2@ncdcare.test')));
  try_func('nurse sees the alert in the open alerts', open_alert_block(l_alert), 'OK', l_c);
  result_row('  the alert is in the list', '1', to_char(l_c));

  login_as('doctor@ncdcare.test');
  try_func('doctor sees the alert in the open alerts', open_alert_block(l_alert), 'OK', l_c);
  result_row('  the alert is in the list', '1', to_char(l_c));
  try_sql('doctor reads the patient, the screenings and the latest prediction',
    'declare a sys_refcursor; b sys_refcursor; c sys_refcursor; begin a := ncd_patient_pkg.get_patient(' || l_ph
    || '); b := ncd_patient_pkg.get_screenings(' || l_ph || '); c := ncd_risk_pkg.get_latest_prediction(' || l_ph
    || '); close a; close b; close c; end;', 'OK');
  try_func('doctor diagnoses type 2 diabetes',
    'begin :1 := ncd_clinical_pkg.create_diagnosis(' || l_ph || ', ''Type 2 diabetes''); end;', 'OK', l_dh);
  try_sql('doctor confirms the diagnosis with a reason',
    'begin ncd_clinical_pkg.change_diagnosis(' || l_dh || ', null, ''Confirmed'', ''lab result confirmed''); end;', 'OK');
  try_func('doctor creates the care plan',
    'begin :1 := ncd_clinical_pkg.create_care_plan(' || l_dh || ', ''diet, exercise and review in one month''); end;', 'OK', l_cp);
  try_func('doctor creates the referral (High risk and Confirmed diagnosis)',
    'begin :1 := ncd_clinical_pkg.create_referral(' || l_ph || ', ' || l_ah || ', ' || l_dh
    || ', ''District Hospital'', ''high risk and confirmed''); end;', 'OK', l_ref);
  try_sql('doctor approves the referral', 'begin ncd_clinical_pkg.approve_referral(' || l_ref || '); end;', 'OK');
  try_sql('doctor closes the automatic follow-up', 'begin ncd_followup_pkg.complete_followup(' || l_fh || '); end;', 'OK');
  result_row('  the follow-up is Done', 'Done', followup_status(l_fh));
  try_sql('doctor resolves the alert', 'begin ncd_alert_pkg.resolve_alert(' || l_alert || '); end;', 'OK');
  try_func('  the alert is no longer in the open alerts', open_alert_block(l_alert), 'OK', l_c);
  result_row('  the alert is gone from the list', '0', to_char(l_c));
  try_func('doctor reads the history of the patient (lines found)',
    lines_block('ncd_audit_pkg.get_patient_history(' || l_ph || ')'), 'OK', l_c);
  result_row('  patient, screening, assessment, follow-up, diagnosis and referral lines (8 or more)', 'yes',
             case when l_c >= 8 then 'yes' else 'no' end);

  login_as('nurse@ncdcare.test');
  try_func('nurse counts the unread notifications', 'begin :1 := ncd_alert_pkg.unread_count; end;', 'OK', l_u);
  result_row('  at least one is unread', 'yes', case when l_u >= 1 then 'yes' else 'no' end);
  try_sql('nurse marks all notifications as read', 'begin ncd_alert_pkg.mark_all_read; end;', 'OK');
  try_func('nurse counts the unread notifications again', 'begin :1 := ncd_alert_pkg.unread_count; end;', 'OK', l_u);
  result_row('  none is unread', '0', to_char(l_u));

  login_as('manager@ncdcare.test');
  try_sql('district manager reads the district risk report',
    open_cursor_block('ncd_report_pkg.get_district_risk'), 'OK');
  select nvl(max(high_risk), 0) into l_after from v_district_risk_summary where district_name = 'Gasabo';
  result_row('  Gasabo shows one more High risk screening', '1', to_char(l_after - l_before));
  try_sql('district manager reads the patient',
    open_cursor_block('ncd_patient_pkg.get_patient(' || l_ph || ')'), '-20104');
  try_sql('district manager reads the diagnoses',
    open_cursor_block('ncd_clinical_pkg.get_diagnoses(' || l_ph || ')'), '-20104');

  heading('SCENARIO B: A LOW RISK PATIENT CREATES NO FOLLOW-UP AND NO ALERT');
  login_as('nurse@ncdcare.test');
  try_func('nurse registers the patient',
    'begin :1 := ncd_patient_pkg.register_patient(''E2E Test Low'', ''M'', add_months(trunc(sysdate), -480), ''0782000002'', '
    || l_district || '); end;', 'OK', l_pl);
  try_func('nurse records the screening (bmi 24, pressure 118/76)',
    'begin :1 := ncd_patient_pkg.record_screening(' || l_pl || ', 24, 118, 76, 0, 0, 1, 2); end;', 'OK', l_sl);
  try_func('python stores the prediction (score 0.05)',
    'begin :1 := ncd_risk_pkg.store_prediction(' || l_sl || ', 0.05, ''e2e_model''); end;', 'OK', l_al);
  select risk_level into l_text from risk_assessments where assessment_id = l_al;
  result_row('  the level is Low', 'Low', l_text);
  select count(*) into l_n from follow_ups where assessment_id = l_al;
  result_row('  no follow-up was created', '0', to_char(l_n));
  result_row('  no alert was raised', '0', to_char(alerts_of(l_pl, 'HIGH_RISK')));

  heading('SCENARIO C: A MISSED FOLLOW-UP BECOMES DEFAULTED');
  try_func('nurse schedules a follow-up in 5 days',
    'begin :1 := ncd_followup_pkg.schedule_followup(' || l_pl || ', trunc(sysdate) + 5); end;', 'OK', l_fl);
  update follow_ups set scheduled_date = trunc(sysdate) - 9 where followup_id = l_fl; 
  result_row('  the follow-up is still Pending before the job runs', 'Pending', followup_status(l_fl));
  try_sql('the daily job procedure runs', 'begin ncd_followup_job_pkg.mark_defaulted; end;', 'OK');
  result_row('  the follow-up is now Defaulted', 'Defaulted', followup_status(l_fl));
  result_row('  a FOLLOW_UP_DEFAULTED alert was raised', '1', to_char(alerts_of(l_pl, 'FOLLOW_UP_DEFAULTED')));
  select alert_id into l_alert2 from alerts where patient_id = l_pl and alert_type = 'FOLLOW_UP_DEFAULTED';
  result_row('  the nurse is notified', '1', to_char(notes_for(l_alert2, 'nurse@ncdcare.test')));
  try_func('nurse sees the alert in the open alerts', open_alert_block(l_alert2), 'OK', l_c);
  result_row('  the alert is in the list', '1', to_char(l_c));
  login_as('doctor@ncdcare.test');
  try_sql('doctor closes the defaulted follow-up (the patient came late)',
    'begin ncd_followup_pkg.complete_followup(' || l_fl || '); end;', 'OK');
  result_row('  the follow-up is Done', 'Done', followup_status(l_fl));

  heading('SCENARIO D: A DOCTOR OF ANOTHER HEALTH CENTRE SEES AND CHANGES NOTHING');
  login_as('doctor2@ncdcare.test');
  try_sql('reads the patient', open_cursor_block('ncd_patient_pkg.get_patient(' || l_ph || ')'), '-20303');
  try_sql('reads the screenings', open_cursor_block('ncd_patient_pkg.get_screenings(' || l_ph || ')'), '-20303');
  try_sql('reads the diagnoses', open_cursor_block('ncd_clinical_pkg.get_diagnoses(' || l_ph || ')'), '-20303');
  try_sql('reads the history of the patient', open_cursor_block('ncd_audit_pkg.get_patient_history(' || l_ph || ')'), '-20303');
  try_sql('reads the latest prediction', open_cursor_block('ncd_risk_pkg.get_latest_prediction(' || l_ph || ')'), '-20303');
  try_func('creates a diagnosis',
    'begin :1 := ncd_clinical_pkg.create_diagnosis(' || l_ph || ', ''Hypertension''); end;', '-20303', l_x);
  try_func('creates a referral',
    'begin :1 := ncd_clinical_pkg.create_referral(' || l_ph || ', ' || l_ah || ', null, ''District Hospital''); end;', '-20303', l_x);
  try_sql('closes a follow-up', 'begin ncd_followup_pkg.complete_followup(' || l_fl || '); end;', '-20303');
  try_func('reads the alert list for the patient (the High risk alert is not in it)', open_alert_block(l_alert), 'OK', l_c);
  result_row('  the alert is not in the list', '0', to_char(l_c));

  heading('SCENARIO E: AN ACCOUNT DEACTIVATED WHILE IN USE CAN NO LONGER ACT');
  login_as('admin@ncdcare.test');
  l_tmp := ncd_security_pkg.create_user('E2E Nurse', 'e2e.nurse@ncdcare.test', 'Strong#Pass1', 'Nurse', l_centre);
  dbms_session.set_identifier(to_char(l_tmp));
  try_sql('the new nurse can list the patients of the centre',
    open_cursor_block('ncd_patient_pkg.list_patients(''E2E Test'')'), 'OK');
  login_as('admin@ncdcare.test');
  ncd_security_pkg.set_user_active(l_tmp, 'N');
  dbms_session.set_identifier(to_char(l_tmp));
  try_sql('the same session, after the account was deactivated, lists the patients',
    open_cursor_block('ncd_patient_pkg.list_patients(''E2E Test'')'), '-20104');
  try_func('and records a screening',
    'begin :1 := ncd_patient_pkg.record_screening(' || l_ph || ', 25, 120, 80, p_screening_date => trunc(sysdate) - 5); end;',
    '-20104', l_x);
  result_row('and cannot log in again', '-20102', login_code('e2e.nurse@ncdcare.test', 'Strong#Pass1'));

  heading('SCENARIO F: THE BUSINESS RULES STILL HOLD WHEN THE PACKAGES ARE USED');
  login_as('nurse@ncdcare.test');
  try_func('nurse registers a patient aged 17',
    'begin :1 := ncd_patient_pkg.register_patient(''E2E Test Minor'', ''F'', add_months(trunc(sysdate), -204), null, '
    || l_district || '); end;', '-20201', l_x);
  try_func('nurse records a screening with a bmi of 90',
    'begin :1 := ncd_patient_pkg.record_screening(' || l_ph || ', 90, 120, 80, p_screening_date => trunc(sysdate) - 6); end;',
    '-2290', l_x);
  try_func('nurse records a second screening on the same day',
    'begin :1 := ncd_patient_pkg.record_screening(' || l_ph || ', 30, 130, 85); end;', '-1', l_x);
  try_func('nurse schedules a follow-up in the past',
    'begin :1 := ncd_followup_pkg.schedule_followup(' || l_ph || ', trunc(sysdate) - 1); end;', '-20306', l_x);
  try_func('nurse makes a referral',
    'begin :1 := ncd_clinical_pkg.create_referral(' || l_ph || ', ' || l_ah || ', null, ''District Hospital''); end;', '-20104', l_x);
  login_as('doctor@ncdcare.test');
  try_func('doctor refers a patient on a Low risk assessment',
    'begin :1 := ncd_clinical_pkg.create_referral(' || l_pl || ', ' || l_al || ', null, ''District Hospital''); end;', '-20207', l_x);
  try_sql('doctor deletes the confirmed diagnosis', 'begin ncd_clinical_pkg.delete_diagnosis(' || l_dh || '); end;', '-20204');
  try_sql('doctor changes the diagnosis with the same reason as before',
    'begin ncd_clinical_pkg.change_diagnosis(' || l_dh || ', ''Type 2 diabetes mellitus'', null, ''lab result confirmed''); end;',
    '-20205');
  try_sql('doctor changes the diagnosis without a reason',
    'begin ncd_clinical_pkg.change_diagnosis(' || l_dh || ', ''Type 2 diabetes mellitus'', null, null); end;', '-20304');

  heading('SCENARIO G: THE ADMIN, THE HISTORY AND THE LIMITS OF THE OTHER ROLES');
  login_as('admin@ncdcare.test');
  try_sql('admin changes a system setting (same value)', 'begin ncd_reference_pkg.set_config(''bmi_max'', ''70''); end;', 'OK');
  try_func('admin reads the history of the diagnosis (lines found)',
    lines_block('ncd_audit_pkg.get_record_history(''DIAGNOSES'', ''' || l_dh || ''')'), 'OK', l_c);
  result_row('  the creation and the confirmation are there (2 lines or more)', 'yes', case when l_c >= 2 then 'yes' else 'no' end);
  try_func('admin reads the history of the system settings (lines found)',
    lines_block('ncd_audit_pkg.get_record_history(''SYSTEM_CONFIG'', ''bmi_max'')'), 'OK', l_c);
  result_row('  the change of bmi_max is there (1 line or more)', 'yes', case when l_c >= 1 then 'yes' else 'no' end);
  try_sql('admin reads the patients of a centre', open_cursor_block('ncd_report_pkg.get_centre_patients'), '-20104');
  login_as('nurse@ncdcare.test');
  try_sql('nurse reads the whole history', open_cursor_block('ncd_audit_pkg.get_audit_history'), '-20104');
  try_sql('nurse changes a system setting', 'begin ncd_reference_pkg.set_config(''bmi_max'', ''80''); end;', '-20104');
  login_as('manager@ncdcare.test');
  try_sql('district manager reads the whole history', open_cursor_block('ncd_audit_pkg.get_audit_history'), '-20104');
  try_sql('district manager reads the patients of a centre', open_cursor_block('ncd_report_pkg.get_centre_patients'), '-20104');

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
