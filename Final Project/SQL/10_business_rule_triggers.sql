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
end;
/

create or replace package ncd_trg_support_pkg as

  g_auto_followup boolean := false;

  function config_number (p_key in varchar2, p_default in number) return number;

  function has_role (p_user_id in number, p_role_name in varchar2) return boolean;

  procedure audit (
    p_table_name in varchar2,
    p_record_id  in varchar2,
    p_action     in varchar2,
    p_old_value  in varchar2,
    p_new_value  in varchar2,
    p_reason     in varchar2
  );
end ncd_trg_support_pkg;
/

show errors

create or replace package body ncd_trg_support_pkg as

  function config_number (p_key in varchar2, p_default in number) return number is
    l_value number;
  begin
    select to_number(config_value) into l_value from system_config where config_key = p_key;
    return l_value;
  exception
    when no_data_found then
      return p_default;
  end config_number;

  function has_role (p_user_id in number, p_role_name in varchar2) return boolean is
    l_count number;
  begin
    select count(*)
      into l_count
      from user_roles ur
      join roles r      on r.role_id = ur.role_id
      join app_users u  on u.user_id = ur.user_id
     where ur.user_id = p_user_id
       and r.role_name = p_role_name
       and u.is_active = 'Y';
    return l_count > 0;
  end has_role;

  procedure audit (
    p_table_name in varchar2,
    p_record_id  in varchar2,
    p_action     in varchar2,
    p_old_value  in varchar2,
    p_new_value  in varchar2,
    p_reason     in varchar2
  ) is
    l_id   varchar2(64) := sys_context('userenv', 'client_identifier');
    l_user number;
  begin
    if l_id is not null then
      l_user := to_number(l_id);
    end if;
    insert into audit_log (user_id, table_name, record_id, action, old_value, new_value, reason)
    values (l_user, p_table_name, p_record_id, p_action, p_old_value, p_new_value, p_reason);
  end audit;

end ncd_trg_support_pkg;
/

show errors

create or replace trigger trg_patients_age_bi
  before insert or update of date_of_birth on patients
  for each row
declare
  l_min_age number := ncd_trg_support_pkg.config_number('min_patient_age', 18);
begin
  if :new.date_of_birth > add_months(trunc(sysdate), -12 * l_min_age) then
    raise_application_error(-20201, 'a patient must be at least ' || l_min_age || ' years old');
  end if;
end;
/

create or replace trigger trg_screenings_date_bi
  before insert or update of screening_date on screenings
  for each row
begin
  if trunc(:new.screening_date) > trunc(sysdate) then
    raise_application_error(-20202, 'a screening date cannot be in the future');
  end if;
end;
/

create or replace trigger trg_screenings_role_bi
  before insert or update of screened_by on screenings
  for each row
begin
  if not (ncd_trg_support_pkg.has_role(:new.screened_by, 'Nurse')
          or ncd_trg_support_pkg.has_role(:new.screened_by, 'Doctor')) then
    raise_application_error(-20209, 'a screening can only be recorded by an active Nurse or Doctor');
  end if;
end;
/

create or replace trigger trg_diagnoses_doctor_bi
  before insert or update of diagnosed_by on diagnoses
  for each row
begin
  if not ncd_trg_support_pkg.has_role(:new.diagnosed_by, 'Doctor') then
    raise_application_error(-20203, 'the diagnosing user must be an active Doctor');
  end if;
end;
/

create or replace trigger trg_careplans_doctor_bi
  before insert or update of created_by on care_plans
  for each row
begin
  if not ncd_trg_support_pkg.has_role(:new.created_by, 'Doctor') then
    raise_application_error(-20210, 'a care plan can only be created by an active Doctor');
  end if;
end;
/

create or replace trigger trg_referrals_doctor_biu
  before insert or update of referred_by on referrals
  for each row
begin
  if not ncd_trg_support_pkg.has_role(:new.referred_by, 'Doctor') then
    raise_application_error(-20211, 'a referral can only be made by an active Doctor');
  end if;
end;
/

create or replace trigger trg_diagnoses_delete_bd
  before delete on diagnoses
  for each row
begin
  if :old.status = 'Confirmed' then
    raise_application_error(-20204, 'a confirmed diagnosis cannot be deleted');
  end if;
end;
/

create or replace trigger trg_diagnoses_change_bu
  before update on diagnoses
  for each row
begin
  if (:new.patient_id <> :old.patient_id
      or :new.diagnosed_by <> :old.diagnosed_by
      or :new.condition <> :old.condition
      or :new.diagnosis_date <> :old.diagnosis_date
      or :new.status <> :old.status)
     and (trim(:new.change_reason) is null or :new.change_reason = :old.change_reason) then
    raise_application_error(-20205, 'changing a diagnosis needs a new change_reason');
  end if;
end;
/

create or replace trigger trg_diagnoses_audit_aiu
  after insert or update on diagnoses
  for each row
begin
  if inserting then
    ncd_trg_support_pkg.audit('DIAGNOSES', to_char(:new.diagnosis_id), 'INSERT', null,
                              'status=' || :new.status || '; condition=' || :new.condition, null);
  elsif :new.patient_id <> :old.patient_id
     or :new.diagnosed_by <> :old.diagnosed_by
     or :new.condition <> :old.condition
     or :new.diagnosis_date <> :old.diagnosis_date
     or :new.status <> :old.status then
    ncd_trg_support_pkg.audit('DIAGNOSES', to_char(:new.diagnosis_id), 'UPDATE',
                              'status=' || :old.status || '; condition=' || :old.condition
                                || '; doctor=' || :old.diagnosed_by || '; date=' || to_char(:old.diagnosis_date, 'yyyy-mm-dd'),
                              'status=' || :new.status || '; condition=' || :new.condition
                                || '; doctor=' || :new.diagnosed_by || '; date=' || to_char(:new.diagnosis_date, 'yyyy-mm-dd'),
                              :new.change_reason);
  end if;
end;
/

create or replace trigger trg_followups_date_bi
  before insert on follow_ups
  for each row
begin
  if :new.scheduled_date < trunc(sysdate) then
    raise_application_error(-20206, 'a follow-up cannot be scheduled in the past');
  end if;
end;
/

create or replace trigger trg_followups_window_biu
  before insert or update of scheduled_date, assessment_id on follow_ups
  for each row
  when (new.assessment_id is not null)
declare
  l_window number := ncd_trg_support_pkg.config_number('followup_window_days', 30);
  l_level  risk_assessments.risk_level%type;
  l_date   screenings.screening_date%type;
begin

  if ncd_trg_support_pkg.g_auto_followup then
    return;
  end if;

  select ra.risk_level, s.screening_date
    into l_level, l_date
    from risk_assessments ra
    join screenings s on s.screening_id = ra.screening_id
   where ra.assessment_id = :new.assessment_id;

  if l_level = 'High' and trunc(:new.scheduled_date) > trunc(l_date) + l_window then
    raise_application_error(-20212,
      'a follow-up of a High risk assessment must be within ' || l_window || ' days of the screening');
  end if;
exception
  when no_data_found then
    null;   
end;
/

create or replace trigger trg_risk_high_followup_aiu
  after insert or update of risk_level on risk_assessments
  for each row
  when (new.risk_level = 'High')
declare
  l_window    number := ncd_trg_support_pkg.config_number('followup_window_days', 30);
  l_existing  number;
  l_patient   screenings.patient_id%type;
  l_centre    screenings.centre_id%type;
  l_date      screenings.screening_date%type;
begin
  select count(*) into l_existing from follow_ups where assessment_id = :new.assessment_id;

  if l_existing = 0 then
    select patient_id, centre_id, screening_date
      into l_patient, l_centre, l_date
      from screenings
     where screening_id = :new.screening_id;

    ncd_trg_support_pkg.g_auto_followup := true;
    begin
      insert into follow_ups (patient_id, assessment_id, centre_id, scheduled_date)
      values (l_patient, :new.assessment_id, l_centre, trunc(l_date) + l_window);
    exception
      when others then
        ncd_trg_support_pkg.g_auto_followup := false;
        raise;
    end;
    ncd_trg_support_pkg.g_auto_followup := false;
  end if;
end;
/

create or replace trigger trg_referrals_basis_biu
  before insert or update of assessment_id, diagnosis_id on referrals
  for each row
declare
  l_count number;
  l_ok    boolean := false;
begin
  if :new.assessment_id is not null then
    select count(*) into l_count
      from risk_assessments
     where assessment_id = :new.assessment_id
       and risk_level = 'High';
    l_ok := l_count > 0;
  end if;

  if not l_ok and :new.diagnosis_id is not null then
    select count(*) into l_count
      from diagnoses
     where diagnosis_id = :new.diagnosis_id
       and status = 'Confirmed';
    l_ok := l_count > 0;
  end if;

  if not l_ok then
    raise_application_error(-20207, 'a referral needs a High risk assessment or a Confirmed diagnosis');
  end if;
end;
/

create or replace trigger trg_audit_log_immutable_bud
  before update or delete on audit_log
  for each row
begin
  raise_application_error(-20208, 'audit_log rows cannot be updated or deleted');
end;
/

column trigger_name format a30
column table_name   format a16
column event        format a22
column status       format a8
select trigger_name, table_name, triggering_event as event, status
  from user_triggers
 where trigger_name like 'TRG\_%' escape '\'
 order by table_name, trigger_name;

column name format a30
column text format a100
select name, type, line, text
  from user_errors
 where name = 'NCD_TRG_SUPPORT_PKG' or name like 'TRG\_%' escape '\'
 order by name, sequence;

declare
  c_pwd        constant varchar2(20) := 'Ncd@2026';
  l_pass       number := 0;
  l_fail       number := 0;
  l_admin      number;
  l_nurse      number;
  l_doctor     number;
  l_centre     number;
  l_district   number;
  l_login      number;
  l_patient    number;
  l_screening  number;
  l_high       number;
  l_low        number;
  l_diag       number;
  l_audit      number;
  l_count      number;
  l_date       date;

  procedure report (p_name in varchar2, p_ok in boolean) is
  begin
    if p_ok then
      l_pass := l_pass + 1;
      dbms_output.put_line('PASS  ' || p_name);
    else
      l_fail := l_fail + 1;
      dbms_output.put_line('FAIL  ' || p_name);
    end if;
  end report;

  procedure expect_error (p_name in varchar2, p_sql in varchar2, p_code in number) is
    l_hit boolean := false;
  begin
    begin
      execute immediate p_sql;
    exception
      when others then
        l_hit := (sqlcode = p_code);
    end;
    report(p_name, l_hit);
  end expect_error;

  procedure expect_ok (p_name in varchar2, p_sql in varchar2) is
    l_good boolean := true;
  begin
    begin
      execute immediate p_sql;
    exception
      when others then
        l_good := false;
        dbms_output.put_line('      ' || sqlerrm);
    end;
    report(p_name, l_good);
  end expect_ok;

  procedure cleanup is
  begin
    delete from notifications
     where alert_id in (select alert_id from alerts
                         where patient_id in (select patient_id from patients where full_name like 'Trigger Test%'));
    delete from alerts where patient_id in (select patient_id from patients where full_name like 'Trigger Test%');
    delete from referrals
     where patient_id in (select patient_id from patients where full_name like 'Trigger Test%');
    delete from follow_ups
     where patient_id in (select patient_id from patients where full_name like 'Trigger Test%');
    delete from care_plans
     where diagnosis_id in (select diagnosis_id from diagnoses
                             where patient_id in (select patient_id from patients where full_name like 'Trigger Test%'));
    update diagnoses
       set status = 'Ruled out', change_reason = 'test cleanup ' || diagnosis_id
     where patient_id in (select patient_id from patients where full_name like 'Trigger Test%')
       and status = 'Confirmed';
    delete from diagnoses
     where patient_id in (select patient_id from patients where full_name like 'Trigger Test%');
    delete from risk_assessments
     where screening_id in (select screening_id from screenings
                             where patient_id in (select patient_id from patients where full_name like 'Trigger Test%'));
    delete from screenings
     where patient_id in (select patient_id from patients where full_name like 'Trigger Test%');
    delete from patients where full_name like 'Trigger Test%';
    commit;
  end cleanup;
begin
  cleanup;
  select user_id into l_admin  from app_users where email = 'admin@ncdcare.test';
  select user_id into l_nurse  from app_users where email = 'nurse@ncdcare.test';
  select user_id into l_doctor from app_users where email = 'doctor@ncdcare.test';
  select centre_id into l_centre from health_centres where centre_name = 'Gasabo Health Centre';
  select district_id into l_district from districts where district_name = 'Gasabo';

  ncd_security_pkg.logout;
  l_login := ncd_security_pkg.login('doctor@ncdcare.test', c_pwd);

  expect_error('rule 4: a patient aged 17 is refused (-20201)',
    'insert into patients (full_name, sex, date_of_birth, district_id, registered_centre_id) values '
    || '(''Trigger Test Minor'', ''F'', add_months(trunc(sysdate), -204), ' || l_district || ', ' || l_centre || ')',
    -20201);

  insert into patients (full_name, sex, date_of_birth, district_id, registered_centre_id)
  values ('Trigger Test Adult', 'F', add_months(trunc(sysdate), -216), l_district, l_centre)
  returning patient_id into l_patient;
  report('rule 4: a patient aged exactly 18 is accepted', l_patient is not null);

  expect_error('rule 3: a screening dated tomorrow is refused (-20202)',
    'insert into screenings (patient_id, centre_id, screened_by, screening_date, bmi, systolic_bp, diastolic_bp) values ('
    || l_patient || ', ' || l_centre || ', ' || l_nurse || ', trunc(sysdate) + 1, 25, 120, 80)',
    -20202);
  expect_error('rule 3: a bmi of 80 is refused by the check constraint (ORA-02290)',
    'insert into screenings (patient_id, centre_id, screened_by, screening_date, bmi, systolic_bp, diastolic_bp) values ('
    || l_patient || ', ' || l_centre || ', ' || l_nurse || ', trunc(sysdate), 80, 120, 80)',
    -2290);
  expect_error('rule 3: a bmi of 10 is refused by the check constraint (ORA-02290)',
    'insert into screenings (patient_id, centre_id, screened_by, screening_date, bmi, systolic_bp, diastolic_bp) values ('
    || l_patient || ', ' || l_centre || ', ' || l_nurse || ', trunc(sysdate), 10, 120, 80)',
    -2290);
  expect_error('rule 3: a systolic pressure of 300 is refused by the check constraint (ORA-02290)',
    'insert into screenings (patient_id, centre_id, screened_by, screening_date, bmi, systolic_bp, diastolic_bp) values ('
    || l_patient || ', ' || l_centre || ', ' || l_nurse || ', trunc(sysdate), 25, 300, 80)',
    -2290);
  expect_error('rule 3: systolic below diastolic is refused by the check constraint (ORA-02290)',
    'insert into screenings (patient_id, centre_id, screened_by, screening_date, bmi, systolic_bp, diastolic_bp) values ('
    || l_patient || ', ' || l_centre || ', ' || l_nurse || ', trunc(sysdate), 25, 80, 90)',
    -2290);

  expect_error('rule 2: a screening recorded by an admin is refused (-20209)',
    'insert into screenings (patient_id, centre_id, screened_by, screening_date, bmi, systolic_bp, diastolic_bp) values ('
    || l_patient || ', ' || l_centre || ', ' || l_admin || ', trunc(sysdate) - 1, 25, 120, 80)',
    -20209);
  expect_ok('rule 2: a screening recorded by a doctor is accepted',
    'insert into screenings (patient_id, centre_id, screened_by, screening_date, bmi, systolic_bp, diastolic_bp) values ('
    || l_patient || ', ' || l_centre || ', ' || l_doctor || ', trunc(sysdate) - 1, 27, 125, 82)');

  insert into screenings (patient_id, centre_id, screened_by, screening_date, bmi, systolic_bp, diastolic_bp)
  values (l_patient, l_centre, l_nurse, trunc(sysdate), 28, 130, 85)
  returning screening_id into l_screening;
  report('rule 2: a screening recorded by a nurse is accepted', l_screening is not null);

  expect_error('rule 4: a second screening of the same patient on the same day is refused (ORA-00001)',
    'insert into screenings (patient_id, centre_id, screened_by, screening_date, bmi, systolic_bp, diastolic_bp) values ('
    || l_patient || ', ' || l_centre || ', ' || l_nurse || ', trunc(sysdate), 26, 118, 78)',
    -1);

  insert into risk_assessments (screening_id, risk_score, risk_level, method)
  values (l_screening, 0.1, 'Low', 'trigger test low') returning assessment_id into l_low;
  select count(*) into l_count from follow_ups where assessment_id = l_low;
  report('rule 5: a Low risk assessment creates no follow-up', l_count = 0);

  insert into risk_assessments (screening_id, risk_score, risk_level, method)
  values (l_screening, 0.9, 'High', 'trigger test high') returning assessment_id into l_high;
  select count(*), max(scheduled_date) into l_count, l_date from follow_ups where assessment_id = l_high;
  report('rule 5: a High risk assessment creates one follow-up', l_count = 1);
  report('rule 5: that follow-up is within 30 days of the screening', l_date = trunc(sysdate) + 30);

  expect_error('rule 5: a later follow-up of the High risk assessment 31 days after the screening is refused (-20212)',
    'insert into follow_ups (patient_id, assessment_id, centre_id, scheduled_date) values ('
    || l_patient || ', ' || l_high || ', ' || l_centre || ', trunc(sysdate) + 31)',
    -20212);
  expect_ok('rule 5: a follow-up of the High risk assessment 20 days after the screening is accepted',
    'insert into follow_ups (patient_id, assessment_id, centre_id, scheduled_date) values ('
    || l_patient || ', ' || l_high || ', ' || l_centre || ', trunc(sysdate) + 20)');

  expect_error('rule 7: a follow-up scheduled yesterday is refused (-20206)',
    'insert into follow_ups (patient_id, centre_id, scheduled_date) values ('
    || l_patient || ', ' || l_centre || ', trunc(sysdate) - 1)',
    -20206);
  expect_ok('rule 7: a follow-up scheduled in 7 days is accepted',
    'insert into follow_ups (patient_id, centre_id, scheduled_date) values ('
    || l_patient || ', ' || l_centre || ', trunc(sysdate) + 7)');

  expect_error('rule 2: a diagnosis made by a nurse is refused (-20203)',
    'insert into diagnoses (patient_id, diagnosed_by, condition) values ('
    || l_patient || ', ' || l_nurse || ', ''Type 2 diabetes'')',
    -20203);

  insert into diagnoses (patient_id, diagnosed_by, condition)
  values (l_patient, l_doctor, 'Type 2 diabetes') returning diagnosis_id into l_diag;
  report('rule 2: a diagnosis made by a doctor is accepted', l_diag is not null);

  expect_error('rule 8: changing the status without a reason is refused (-20205)',
    'update diagnoses set status = ''Confirmed'' where diagnosis_id = ' || l_diag,
    -20205);
  expect_ok('rule 8: changing the status with a reason is accepted',
    'update diagnoses set status = ''Confirmed'', change_reason = ''lab result confirmed'' where diagnosis_id = ' || l_diag);
  expect_error('rule 8: changing the diagnosis date without a new reason is refused (-20205)',
    'update diagnoses set diagnosis_date = diagnosis_date - 1 where diagnosis_id = ' || l_diag,
    -20205);
  expect_error('rule 8: reusing the previous reason for a new change is refused (-20205)',
    'update diagnoses set status = ''Suspected'', change_reason = ''lab result confirmed'' where diagnosis_id = ' || l_diag,
    -20205);
  expect_error('rule 8: a confirmed diagnosis cannot be deleted (-20204)',
    'delete from diagnoses where diagnosis_id = ' || l_diag,
    -20204);

  expect_error('rule 2: a care plan created by a nurse is refused (-20210)',
    'insert into care_plans (diagnosis_id, created_by, plan_details) values ('
    || l_diag || ', ' || l_nurse || ', ''diet and exercise'')',
    -20210);
  expect_ok('rule 2: a care plan created by a doctor is accepted',
    'insert into care_plans (diagnosis_id, created_by, plan_details) values ('
    || l_diag || ', ' || l_doctor || ', ''diet and exercise'')');

  expect_error('rule 6: a referral based on a Low risk assessment is refused (-20207)',
    'insert into referrals (patient_id, referred_by, assessment_id, destination_facility) values ('
    || l_patient || ', ' || l_doctor || ', ' || l_low || ', ''Test Referral Hospital'')',
    -20207);
  expect_error('rule 2: a referral made by a nurse is refused (-20211)',
    'insert into referrals (patient_id, referred_by, assessment_id, destination_facility) values ('
    || l_patient || ', ' || l_nurse || ', ' || l_high || ', ''Test Referral Hospital'')',
    -20211);
  expect_ok('rule 6: a referral based on a High risk assessment is accepted',
    'insert into referrals (patient_id, referred_by, assessment_id, destination_facility) values ('
    || l_patient || ', ' || l_doctor || ', ' || l_high || ', ''Test Referral Hospital'')');
  expect_ok('rule 6: a referral based on a Confirmed diagnosis is accepted',
    'insert into referrals (patient_id, referred_by, diagnosis_id, destination_facility) values ('
    || l_patient || ', ' || l_doctor || ', ' || l_diag || ', ''Test Referral Hospital'')');

  select count(*) into l_audit
    from audit_log
   where table_name = 'DIAGNOSES' and record_id = to_char(l_diag);
  report('rule 8: the diagnosis insert and status change are in the history (2 lines or more)', l_audit >= 2);

  expect_error('rule 8: a history line cannot be updated (-20208)',
    'update audit_log set reason = ''changed'' where log_id = (select min(log_id) from audit_log)',
    -20208);
  expect_error('rule 8: a history line cannot be deleted (-20208)',
    'delete from audit_log where log_id = (select min(log_id) from audit_log)',
    -20208);

  cleanup;
  ncd_security_pkg.logout;
  dbms_output.put_line('----');
  dbms_output.put_line(l_pass || ' passed, ' || l_fail || ' failed');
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
column reason     format a24
column new_value  format a60
select log_id, user_id, table_name, record_id, action, new_value, reason
  from audit_log
 where table_name = 'DIAGNOSES'
 order by log_id;
