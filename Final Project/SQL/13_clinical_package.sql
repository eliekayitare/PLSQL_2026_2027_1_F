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

create or replace package ncd_clinical_pkg as

  function create_diagnosis (p_patient_id in number, p_condition in varchar2, p_status in varchar2 default 'Suspected') return number;

  procedure change_diagnosis (p_diagnosis_id in number, p_condition in varchar2, p_status in varchar2, p_reason in varchar2);

  procedure delete_diagnosis (p_diagnosis_id in number);

  function create_care_plan (p_diagnosis_id in number, p_details in varchar2,
                             p_start_date in date default null, p_end_date in date default null) return number;

  procedure set_care_plan_status (p_plan_id in number, p_status in varchar2);

  function create_referral (p_patient_id in number, p_assessment_id in number default null,
                            p_diagnosis_id in number default null, p_destination in varchar2 default null,
                            p_reason in varchar2 default null) return number;

  procedure approve_referral (p_referral_id in number);

  procedure set_referral_status (p_referral_id in number, p_status in varchar2);

  function get_diagnoses (p_patient_id in number) return sys_refcursor;
  function get_care_plans (p_patient_id in number) return sys_refcursor;
  function get_referrals (p_patient_id in number) return sys_refcursor;

  function get_diagnosis_history (p_diagnosis_id in number) return sys_refcursor;
end ncd_clinical_pkg;
/

show errors

create or replace package body ncd_clinical_pkg as

  function diagnosis_patient (p_diagnosis_id in number) return number is
    l_patient number;
  begin
    select patient_id into l_patient from diagnoses where diagnosis_id = p_diagnosis_id;
    return l_patient;
  exception
    when no_data_found then
      raise_application_error(-20311, 'diagnosis not found');
  end diagnosis_patient;

  function plan_patient (p_plan_id in number) return number is
    l_patient number;
  begin
    select d.patient_id
      into l_patient
      from care_plans c
      join diagnoses d on d.diagnosis_id = c.diagnosis_id
     where c.plan_id = p_plan_id;
    return l_patient;
  exception
    when no_data_found then
      raise_application_error(-20312, 'care plan not found');
  end plan_patient;

  function referral_patient (p_referral_id in number) return number is
    l_patient number;
  begin
    select patient_id into l_patient from referrals where referral_id = p_referral_id;
    return l_patient;
  exception
    when no_data_found then
      raise_application_error(-20313, 'referral not found');
  end referral_patient;

  function create_diagnosis (p_patient_id in number, p_condition in varchar2, p_status in varchar2) return number is
    l_status varchar2(12) := nvl(p_status, 'Suspected');
    l_id     number;
  begin
    ncd_security_pkg.require_permission(ncd_security_pkg.c_diagnose);
    ncd_patient_pkg.require_patient_access(p_patient_id);
    if trim(p_condition) is null then
      raise_application_error(-20302, 'the condition is required');
    end if;
    if l_status not in ('Suspected', 'Confirmed') then
      raise_application_error(-20315, 'a new diagnosis is Suspected or Confirmed');
    end if;

    insert into diagnoses (patient_id, diagnosed_by, condition, status)
    values (p_patient_id, ncd_security_pkg.current_user_id, trim(p_condition), l_status)
    returning diagnosis_id into l_id;
    return l_id;
  end create_diagnosis;

  procedure change_diagnosis (p_diagnosis_id in number, p_condition in varchar2, p_status in varchar2, p_reason in varchar2) is
    l_patient number;
  begin
    ncd_security_pkg.require_permission(ncd_security_pkg.c_diagnose);
    l_patient := diagnosis_patient(p_diagnosis_id);
    ncd_patient_pkg.require_patient_access(l_patient);
    if trim(p_reason) is null then
      raise_application_error(-20304, 'a reason is required to change a diagnosis');
    end if;
    if p_status is not null and p_status not in ('Suspected', 'Confirmed', 'Ruled out') then
      raise_application_error(-20315, 'the status must be Suspected, Confirmed or Ruled out');
    end if;

    update diagnoses
       set condition     = nvl(trim(p_condition), condition),
           status        = nvl(p_status, status),
           change_reason = trim(p_reason)
     where diagnosis_id = p_diagnosis_id;
  end change_diagnosis;

  procedure delete_diagnosis (p_diagnosis_id in number) is
    l_patient number;
  begin
    ncd_security_pkg.require_permission(ncd_security_pkg.c_diagnose);
    l_patient := diagnosis_patient(p_diagnosis_id);
    ncd_patient_pkg.require_patient_access(l_patient);

    delete from diagnoses where diagnosis_id = p_diagnosis_id;
  end delete_diagnosis;

  function create_care_plan (p_diagnosis_id in number, p_details in varchar2,
                             p_start_date in date, p_end_date in date) return number is
    l_patient number;
    l_id      number;
  begin
    ncd_security_pkg.require_permission(ncd_security_pkg.c_create_care_plan);
    l_patient := diagnosis_patient(p_diagnosis_id);
    ncd_patient_pkg.require_patient_access(l_patient);
    if trim(p_details) is null then
      raise_application_error(-20302, 'the plan details are required');
    end if;

    insert into care_plans (diagnosis_id, created_by, plan_details, start_date, end_date)
    values (p_diagnosis_id, ncd_security_pkg.current_user_id, trim(p_details),
            nvl(trunc(p_start_date), trunc(sysdate)), trunc(p_end_date))
    returning plan_id into l_id;
    return l_id;
  end create_care_plan;

  procedure set_care_plan_status (p_plan_id in number, p_status in varchar2) is
    l_patient number;
  begin
    ncd_security_pkg.require_permission(ncd_security_pkg.c_create_care_plan);
    l_patient := plan_patient(p_plan_id);
    ncd_patient_pkg.require_patient_access(l_patient);
    if p_status is null or p_status not in ('Active', 'Completed', 'Cancelled') then
      raise_application_error(-20315, 'the status must be Active, Completed or Cancelled');
    end if;

    update care_plans
       set status   = p_status,
           end_date = case when p_status in ('Completed', 'Cancelled')
                           then nvl(end_date, greatest(trunc(sysdate), start_date))
                           else end_date end
     where plan_id = p_plan_id;
  end set_care_plan_status;

  function create_referral (p_patient_id in number, p_assessment_id in number,
                            p_diagnosis_id in number, p_destination in varchar2,
                            p_reason in varchar2) return number is
    l_id number;
  begin
    ncd_security_pkg.require_permission(ncd_security_pkg.c_approve_referral);
    ncd_patient_pkg.require_patient_access(p_patient_id);
    if trim(p_destination) is null then
      raise_application_error(-20317, 'the destination facility is required');
    end if;

    insert into referrals (patient_id, referred_by, assessment_id, diagnosis_id, destination_facility, reason)
    values (p_patient_id, ncd_security_pkg.current_user_id, p_assessment_id, p_diagnosis_id,
            trim(p_destination), trim(p_reason))
    returning referral_id into l_id;
    return l_id;
  end create_referral;

  procedure approve_referral (p_referral_id in number) is
    l_patient number;
    l_status  referrals.status%type;
  begin
    ncd_security_pkg.require_permission(ncd_security_pkg.c_approve_referral);
    l_patient := referral_patient(p_referral_id);
    ncd_patient_pkg.require_patient_access(l_patient);

    select status into l_status from referrals where referral_id = p_referral_id;
    if l_status <> 'Pending' then
      raise_application_error(-20315, 'only a pending referral can be approved');
    end if;

    update referrals set status = 'Approved' where referral_id = p_referral_id;
  end approve_referral;

  procedure set_referral_status (p_referral_id in number, p_status in varchar2) is
    l_patient number;
  begin
    ncd_security_pkg.require_permission(ncd_security_pkg.c_approve_referral);
    l_patient := referral_patient(p_referral_id);
    ncd_patient_pkg.require_patient_access(l_patient);
    if p_status is null or p_status not in ('Completed', 'Cancelled') then
      raise_application_error(-20315, 'the status must be Completed or Cancelled');
    end if;

    update referrals set status = p_status where referral_id = p_referral_id;
  end set_referral_status;

  function get_diagnoses (p_patient_id in number) return sys_refcursor is
    l_cursor sys_refcursor;
  begin
    ncd_security_pkg.require_permission(ncd_security_pkg.c_diagnose);
    ncd_patient_pkg.require_patient_access(p_patient_id);
    open l_cursor for
      select g.diagnosis_id, g.condition, g.status, g.diagnosis_date, g.change_reason,
             u.full_name as diagnosed_by_name
        from diagnoses g
        join app_users u on u.user_id = g.diagnosed_by
       where g.patient_id = p_patient_id
       order by g.diagnosis_date desc, g.diagnosis_id desc;
    return l_cursor;
  end get_diagnoses;

  function get_care_plans (p_patient_id in number) return sys_refcursor is
    l_cursor sys_refcursor;
  begin
    ncd_security_pkg.require_permission(ncd_security_pkg.c_diagnose);
    ncd_patient_pkg.require_patient_access(p_patient_id);
    open l_cursor for
      select c.plan_id, c.diagnosis_id, g.condition, c.plan_details, c.start_date, c.end_date, c.status,
             u.full_name as created_by_name
        from care_plans c
        join diagnoses g on g.diagnosis_id = c.diagnosis_id
        join app_users u on u.user_id = c.created_by
       where g.patient_id = p_patient_id
       order by c.start_date desc, c.plan_id desc;
    return l_cursor;
  end get_care_plans;

  function get_referrals (p_patient_id in number) return sys_refcursor is
    l_cursor sys_refcursor;
  begin
    ncd_security_pkg.require_permission(ncd_security_pkg.c_diagnose);
    ncd_patient_pkg.require_patient_access(p_patient_id);
    open l_cursor for
      select r.referral_id, r.assessment_id, r.diagnosis_id, r.destination_facility, r.reason,
             r.referral_date, r.status, u.full_name as referred_by_name
        from referrals r
        join app_users u on u.user_id = r.referred_by
       where r.patient_id = p_patient_id
       order by r.referral_date desc, r.referral_id desc;
    return l_cursor;
  end get_referrals;

  function get_diagnosis_history (p_diagnosis_id in number) return sys_refcursor is
    l_patient number;
    l_cursor  sys_refcursor;
  begin
    ncd_security_pkg.require_permission(ncd_security_pkg.c_diagnose);
    l_patient := diagnosis_patient(p_diagnosis_id);
    ncd_patient_pkg.require_patient_access(l_patient);
    open l_cursor for
      select l.log_id, u.full_name as user_name, l.action, l.old_value, l.new_value, l.reason, l.logged_at
        from audit_log l
        left join app_users u on u.user_id = l.user_id
       where l.table_name = 'DIAGNOSES'
         and l.record_id = to_char(p_diagnosis_id)
       order by l.log_id;
    return l_cursor;
  end get_diagnosis_history;

end ncd_clinical_pkg;
/

show errors

column object_name format a20
column object_type format a14
column status      format a8
select object_name, object_type, status
  from user_objects
 where object_name = 'NCD_CLINICAL_PKG'
 order by object_type;

declare
  c_pwd  constant varchar2(20) := 'Ncd@2026';
  l_pass number := 0;
  l_fail number := 0;
  l_nurse     number;
  l_doctor    number;
  l_centre    number;
  l_district  number;
  l_p         number;
  l_scr       number;
  l_low       number;
  l_high      number;
  l_d         number;
  l_cp        number;
  l_r         number;
  l_x         number;
  l_c         number;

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
    delete from referrals where patient_id in (select patient_id from patients where full_name like 'Clin Test%');
    delete from care_plans
     where diagnosis_id in (select diagnosis_id from diagnoses
                             where patient_id in (select patient_id from patients where full_name like 'Clin Test%'));
    update diagnoses set status = 'Ruled out', change_reason = 'test cleanup ' || diagnosis_id
     where patient_id in (select patient_id from patients where full_name like 'Clin Test%') and status = 'Confirmed';
    delete from diagnoses where patient_id in (select patient_id from patients where full_name like 'Clin Test%');
    delete from notifications
     where alert_id in (select alert_id from alerts
                         where patient_id in (select patient_id from patients where full_name like 'Clin Test%'));
    delete from alerts where patient_id in (select patient_id from patients where full_name like 'Clin Test%');
    delete from follow_ups where patient_id in (select patient_id from patients where full_name like 'Clin Test%');
    delete from risk_assessments
     where screening_id in (select screening_id from screenings
                             where patient_id in (select patient_id from patients where full_name like 'Clin Test%'));
    delete from screenings where patient_id in (select patient_id from patients where full_name like 'Clin Test%');
    delete from patients where full_name like 'Clin Test%';
    commit;
  end cleanup;
begin
  cleanup;
  select user_id into l_nurse  from app_users where email = 'nurse@ncdcare.test';
  select user_id into l_doctor from app_users where email = 'doctor@ncdcare.test';
  select centre_id into l_centre from health_centres where centre_name = 'Gasabo Health Centre';
  select district_id into l_district from districts where district_name = 'Gasabo';

  login_as('doctor@ncdcare.test');
  insert into patients (full_name, sex, date_of_birth, district_id, registered_centre_id)
  values ('Clin Test Patient', 'F', add_months(trunc(sysdate), -480), l_district, l_centre)
  returning patient_id into l_p;
  insert into screenings (patient_id, centre_id, screened_by, screening_date, bmi, systolic_bp, diastolic_bp)
  values (l_p, l_centre, l_nurse, trunc(sysdate), 31, 150, 95) returning screening_id into l_scr;
  insert into risk_assessments (screening_id, risk_score, risk_level, method)
  values (l_scr, 0.1, 'Low', 'clin test low') returning assessment_id into l_low;
  insert into risk_assessments (screening_id, risk_score, risk_level, method)
  values (l_scr, 0.8, 'High', 'clin test high') returning assessment_id into l_high;

  heading('DIAGNOSES');
  login_as('nurse@ncdcare.test');
  try_func('nurse creates a diagnosis',
    'begin :1 := ncd_clinical_pkg.create_diagnosis(' || l_p || ', ''Type 2 diabetes''); end;', '-20104', l_x);
  login_as('manager@ncdcare.test');
  try_func('district manager creates a diagnosis',
    'begin :1 := ncd_clinical_pkg.create_diagnosis(' || l_p || ', ''Type 2 diabetes''); end;', '-20104', l_x);
  login_as('doctor2@ncdcare.test');
  try_func('doctor of another health centre creates a diagnosis',
    'begin :1 := ncd_clinical_pkg.create_diagnosis(' || l_p || ', ''Type 2 diabetes''); end;', '-20303', l_x);
  login_as('doctor@ncdcare.test');
  try_func('doctor creates a diagnosis without a condition',
    'begin :1 := ncd_clinical_pkg.create_diagnosis(' || l_p || ', ''  ''); end;', '-20302', l_x);
  try_func('doctor creates a diagnosis already Ruled out',
    'begin :1 := ncd_clinical_pkg.create_diagnosis(' || l_p || ', ''Type 2 diabetes'', ''Ruled out''); end;', '-20315', l_x);
  try_func('doctor creates a diagnosis',
    'begin :1 := ncd_clinical_pkg.create_diagnosis(' || l_p || ', ''Type 2 diabetes''); end;', 'OK', l_d);
  try_sql('doctor changes the status without a reason',
    'begin ncd_clinical_pkg.change_diagnosis(' || l_d || ', null, ''Confirmed'', null); end;', '-20304');
  try_sql('doctor confirms the diagnosis with a reason',
    'begin ncd_clinical_pkg.change_diagnosis(' || l_d || ', null, ''Confirmed'', ''lab result confirmed''); end;', 'OK');
  try_sql('doctor changes it again with the same reason',
    'begin ncd_clinical_pkg.change_diagnosis(' || l_d || ', ''Type 2 diabetes mellitus'', null, ''lab result confirmed''); end;',
    '-20205');
  try_sql('doctor changes the condition with a new reason',
    'begin ncd_clinical_pkg.change_diagnosis(' || l_d || ', ''Type 2 diabetes mellitus'', null, ''more precise name''); end;', 'OK');
  try_sql('doctor deletes the confirmed diagnosis',
    'begin ncd_clinical_pkg.delete_diagnosis(' || l_d || '); end;', '-20204');
  login_as('nurse@ncdcare.test');
  try_sql('nurse reads the diagnoses',
    'declare c sys_refcursor; begin c := ncd_clinical_pkg.get_diagnoses(' || l_p || '); close c; end;', '-20104');
  login_as('doctor2@ncdcare.test');
  try_sql('doctor of another health centre reads the diagnoses',
    'declare c sys_refcursor; begin c := ncd_clinical_pkg.get_diagnoses(' || l_p || '); close c; end;', '-20303');
  login_as('doctor@ncdcare.test');
  try_sql('doctor reads the diagnoses',
    'declare c sys_refcursor; begin c := ncd_clinical_pkg.get_diagnoses(' || l_p || '); close c; end;', 'OK');
  try_func('doctor reads the history of the diagnosis (lines found)',
    'declare c sys_refcursor; a number; u varchar2(100); ac varchar2(10); o varchar2(4000); n varchar2(4000); '
    || 'r varchar2(300); t timestamp; k number := 0; begin c := ncd_clinical_pkg.get_diagnosis_history(' || l_d || '); '
    || 'loop fetch c into a, u, ac, o, n, r, t; exit when c%notfound; k := k + 1; end loop; close c; :1 := k; end;',
    'OK', l_c);
  result_row('  the history has the creation and the two changes (3 lines or more)', 'yes',
             case when l_c >= 3 then 'yes' else 'no' end);

  heading('CARE PLANS');
  login_as('nurse@ncdcare.test');
  try_func('nurse creates a care plan',
    'begin :1 := ncd_clinical_pkg.create_care_plan(' || l_d || ', ''diet and exercise''); end;', '-20104', l_x);
  login_as('doctor2@ncdcare.test');
  try_func('doctor of another health centre creates a care plan',
    'begin :1 := ncd_clinical_pkg.create_care_plan(' || l_d || ', ''diet and exercise''); end;', '-20303', l_x);
  login_as('doctor@ncdcare.test');
  try_func('doctor creates a care plan',
    'begin :1 := ncd_clinical_pkg.create_care_plan(' || l_d || ', ''diet and exercise''); end;', 'OK', l_cp);
  try_sql('doctor sets an invalid care plan status',
    'begin ncd_clinical_pkg.set_care_plan_status(' || l_cp || ', ''Paused''); end;', '-20315');
  try_sql('doctor completes the care plan',
    'begin ncd_clinical_pkg.set_care_plan_status(' || l_cp || ', ''Completed''); end;', 'OK');
  try_sql('doctor reads the care plans',
    'declare c sys_refcursor; begin c := ncd_clinical_pkg.get_care_plans(' || l_p || '); close c; end;', 'OK');

  heading('REFERRALS');
  login_as('nurse@ncdcare.test');
  try_func('nurse creates a referral',
    'begin :1 := ncd_clinical_pkg.create_referral(' || l_p || ', ' || l_high || ', null, ''District Hospital''); end;',
    '-20104', l_x);
  login_as('doctor2@ncdcare.test');
  try_func('doctor of another health centre creates a referral',
    'begin :1 := ncd_clinical_pkg.create_referral(' || l_p || ', ' || l_high || ', null, ''District Hospital''); end;',
    '-20303', l_x);
  login_as('doctor@ncdcare.test');
  try_func('doctor creates a referral from a Low risk assessment',
    'begin :1 := ncd_clinical_pkg.create_referral(' || l_p || ', ' || l_low || ', null, ''District Hospital''); end;',
    '-20207', l_x);
  try_func('doctor creates a referral without a destination',
    'begin :1 := ncd_clinical_pkg.create_referral(' || l_p || ', ' || l_high || ', null, null); end;', '-20317', l_x);
  try_func('doctor creates a referral from a High risk assessment',
    'begin :1 := ncd_clinical_pkg.create_referral(' || l_p || ', ' || l_high || ', null, ''District Hospital'', ''high risk''); end;',
    'OK', l_x);
  try_func('doctor creates a referral from a Confirmed diagnosis',
    'begin :1 := ncd_clinical_pkg.create_referral(' || l_p || ', null, ' || l_d || ', ''District Hospital'', ''confirmed''); end;',
    'OK', l_r);
  login_as('nurse@ncdcare.test');
  try_sql('nurse approves a referral', 'begin ncd_clinical_pkg.approve_referral(' || l_r || '); end;', '-20104');
  login_as('doctor2@ncdcare.test');
  try_sql('doctor of another health centre approves a referral',
    'begin ncd_clinical_pkg.approve_referral(' || l_r || '); end;', '-20303');
  login_as('doctor@ncdcare.test');
  try_sql('doctor approves the referral', 'begin ncd_clinical_pkg.approve_referral(' || l_r || '); end;', 'OK');
  try_sql('doctor approves it a second time', 'begin ncd_clinical_pkg.approve_referral(' || l_r || '); end;', '-20315');
  try_sql('doctor sets an invalid referral status',
    'begin ncd_clinical_pkg.set_referral_status(' || l_r || ', ''Lost''); end;', '-20315');
  try_sql('doctor completes the referral',
    'begin ncd_clinical_pkg.set_referral_status(' || l_r || ', ''Completed''); end;', 'OK');
  try_sql('doctor reads the referrals',
    'declare c sys_refcursor; begin c := ncd_clinical_pkg.get_referrals(' || l_p || '); close c; end;', 'OK');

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
