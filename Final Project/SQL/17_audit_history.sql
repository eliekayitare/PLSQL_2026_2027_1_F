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

create or replace view v_audit_history as
select l.log_id, l.logged_at, l.user_id, u.full_name as user_name, u.email as user_email,
       l.table_name, l.record_id, l.action, l.old_value, l.new_value, l.reason
  from audit_log l
  left join app_users u on u.user_id = l.user_id;

create or replace trigger trg_patients_audit_aiud
  after insert or update or delete on patients
  for each row
declare
  l_changed varchar2(200);
begin
  if inserting then
    ncd_trg_support_pkg.audit('PATIENTS', to_char(:new.patient_id), 'INSERT', null,
                              'patient registered at health centre ' || :new.registered_centre_id, null);
  elsif updating then
    if :new.full_name <> :old.full_name then l_changed := l_changed || 'full_name, '; end if;
    if nvl(:new.phone, '~') <> nvl(:old.phone, '~') then l_changed := l_changed || 'phone, '; end if;
    if :new.sex <> :old.sex then l_changed := l_changed || 'sex, '; end if;
    if :new.date_of_birth <> :old.date_of_birth then l_changed := l_changed || 'date_of_birth, '; end if;
    if :new.district_id <> :old.district_id then l_changed := l_changed || 'district_id, '; end if;
    if :new.registered_centre_id <> :old.registered_centre_id then l_changed := l_changed || 'registered_centre_id, '; end if;
    if l_changed is not null then
      ncd_trg_support_pkg.audit('PATIENTS', to_char(:new.patient_id), 'UPDATE', null,
                                'fields changed: ' || rtrim(l_changed, ', '), null);
    end if;
  else
    ncd_trg_support_pkg.audit('PATIENTS', to_char(:old.patient_id), 'DELETE', 'patient record deleted', null, null);
  end if;
end;
/

create or replace trigger trg_screenings_audit_aiud
  after insert or update or delete on screenings
  for each row
begin
  if inserting then
    ncd_trg_support_pkg.audit('SCREENINGS', to_char(:new.screening_id), 'INSERT', null,
                              'patient=' || :new.patient_id || '; date=' || to_char(:new.screening_date, 'yyyy-mm-dd')
                              || '; bmi=' || :new.bmi || '; bp=' || :new.systolic_bp || '/' || :new.diastolic_bp, null);
  elsif updating then
    if nvl(:new.bmi, -1) <> nvl(:old.bmi, -1)
       or nvl(:new.systolic_bp, -1) <> nvl(:old.systolic_bp, -1)
       or nvl(:new.diastolic_bp, -1) <> nvl(:old.diastolic_bp, -1)
       or :new.screening_date <> :old.screening_date
       or nvl(:new.high_chol, -1) <> nvl(:old.high_chol, -1)
       or nvl(:new.smoker, -1) <> nvl(:old.smoker, -1)
       or nvl(:new.phys_activity, -1) <> nvl(:old.phys_activity, -1)
       or nvl(:new.gen_health, -1) <> nvl(:old.gen_health, -1) then
      ncd_trg_support_pkg.audit('SCREENINGS', to_char(:new.screening_id), 'UPDATE',
                                'date=' || to_char(:old.screening_date, 'yyyy-mm-dd') || '; bmi=' || :old.bmi
                                || '; bp=' || :old.systolic_bp || '/' || :old.diastolic_bp,
                                'date=' || to_char(:new.screening_date, 'yyyy-mm-dd') || '; bmi=' || :new.bmi
                                || '; bp=' || :new.systolic_bp || '/' || :new.diastolic_bp, null);
    end if;
  else
    ncd_trg_support_pkg.audit('SCREENINGS', to_char(:old.screening_id), 'DELETE',
                              'patient=' || :old.patient_id || '; date=' || to_char(:old.screening_date, 'yyyy-mm-dd'), null, null);
  end if;
end;
/

create or replace trigger trg_risk_audit_aiu
  after insert or update on risk_assessments
  for each row
begin
  if inserting then
    ncd_trg_support_pkg.audit('RISK_ASSESSMENTS', to_char(:new.assessment_id), 'INSERT', null,
                              'screening=' || :new.screening_id || '; level=' || :new.risk_level
                              || '; score=' || to_char(:new.risk_score, 'FM0.0000') || '; method=' || :new.method, null);
  elsif nvl(:new.risk_level, '~') <> nvl(:old.risk_level, '~') or nvl(:new.risk_score, -1) <> nvl(:old.risk_score, -1) then
    ncd_trg_support_pkg.audit('RISK_ASSESSMENTS', to_char(:new.assessment_id), 'UPDATE',
                              'level=' || :old.risk_level || '; score=' || to_char(:old.risk_score, 'FM0.0000'),
                              'level=' || :new.risk_level || '; score=' || to_char(:new.risk_score, 'FM0.0000'), null);
  end if;
end;
/

create or replace trigger trg_followups_audit_aiud
  after insert or update or delete on follow_ups
  for each row
begin
  if inserting then
    ncd_trg_support_pkg.audit('FOLLOW_UPS', to_char(:new.followup_id), 'INSERT', null,
                              'patient=' || :new.patient_id || '; due=' || to_char(:new.scheduled_date, 'yyyy-mm-dd')
                              || '; status=' || :new.status, null);
  elsif updating then
    if :new.status <> :old.status
       or :new.scheduled_date <> :old.scheduled_date
       or nvl(:new.completed_date, date '1900-01-01') <> nvl(:old.completed_date, date '1900-01-01') then
      ncd_trg_support_pkg.audit('FOLLOW_UPS', to_char(:new.followup_id), 'UPDATE',
                                'status=' || :old.status || '; due=' || to_char(:old.scheduled_date, 'yyyy-mm-dd'),
                                'status=' || :new.status || '; due=' || to_char(:new.scheduled_date, 'yyyy-mm-dd')
                                || '; done=' || to_char(:new.completed_date, 'yyyy-mm-dd'), null);
    end if;
  else
    ncd_trg_support_pkg.audit('FOLLOW_UPS', to_char(:old.followup_id), 'DELETE',
                              'patient=' || :old.patient_id || '; due=' || to_char(:old.scheduled_date, 'yyyy-mm-dd')
                              || '; status=' || :old.status, null, null);
  end if;
end;
/

create or replace trigger trg_referrals_audit_aiu
  after insert or update on referrals
  for each row
begin
  if inserting then
    ncd_trg_support_pkg.audit('REFERRALS', to_char(:new.referral_id), 'INSERT', null,
                              'patient=' || :new.patient_id || '; destination=' || :new.destination_facility
                              || '; status=' || :new.status, null);
  elsif :new.status <> :old.status then
    ncd_trg_support_pkg.audit('REFERRALS', to_char(:new.referral_id), 'UPDATE',
                              'status=' || :old.status, 'status=' || :new.status, null);
  end if;
end;
/

create or replace trigger trg_careplans_audit_aiu
  after insert or update on care_plans
  for each row
begin
  if inserting then
    ncd_trg_support_pkg.audit('CARE_PLANS', to_char(:new.plan_id), 'INSERT', null,
                              'diagnosis=' || :new.diagnosis_id || '; status=' || :new.status, null);
  elsif :new.status <> :old.status then
    ncd_trg_support_pkg.audit('CARE_PLANS', to_char(:new.plan_id), 'UPDATE',
                              'status=' || :old.status, 'status=' || :new.status, null);
  end if;
end;
/

create or replace package ncd_audit_pkg as

  function get_audit_history (p_table_name in varchar2 default null, p_days in number default 30) return sys_refcursor;

  function get_record_history (p_table_name in varchar2, p_record_id in varchar2) return sys_refcursor;

  function get_user_activity (p_user_id in number, p_days in number default 30) return sys_refcursor;

  function get_patient_history (p_patient_id in number) return sys_refcursor;
end ncd_audit_pkg;
/

show errors

create or replace package body ncd_audit_pkg as

  function get_audit_history (p_table_name in varchar2, p_days in number) return sys_refcursor is
    l_cursor sys_refcursor;
  begin
    ncd_security_pkg.require_permission(ncd_security_pkg.c_read_audit);
    open l_cursor for
      select *
        from v_audit_history
       where (p_table_name is null or table_name = upper(p_table_name))
         and logged_at >= sysdate - nvl(p_days, 30)
       order by log_id desc;
    return l_cursor;
  end get_audit_history;

  function get_record_history (p_table_name in varchar2, p_record_id in varchar2) return sys_refcursor is
    l_cursor sys_refcursor;
  begin
    ncd_security_pkg.require_permission(ncd_security_pkg.c_read_audit);
    open l_cursor for
      select *
        from v_audit_history
       where table_name = upper(p_table_name)
         and record_id = p_record_id
       order by log_id;
    return l_cursor;
  end get_record_history;

  function get_user_activity (p_user_id in number, p_days in number) return sys_refcursor is
    l_cursor sys_refcursor;
  begin
    ncd_security_pkg.require_permission(ncd_security_pkg.c_read_audit);
    open l_cursor for
      select *
        from v_audit_history
       where user_id = p_user_id
         and logged_at >= sysdate - nvl(p_days, 30)
       order by log_id desc;
    return l_cursor;
  end get_user_activity;

  function get_patient_history (p_patient_id in number) return sys_refcursor is
    l_cursor sys_refcursor;
  begin
    ncd_patient_pkg.require_patient_access(p_patient_id);
    open l_cursor for
      select *
        from v_audit_history
       where (table_name = 'PATIENTS' and record_id = to_char(p_patient_id))
          or (table_name = 'SCREENINGS' and record_id in
                (select to_char(screening_id) from screenings where patient_id = p_patient_id))
          or (table_name = 'RISK_ASSESSMENTS' and record_id in
                (select to_char(ra.assessment_id) from risk_assessments ra
                   join screenings s on s.screening_id = ra.screening_id where s.patient_id = p_patient_id))
          or (table_name = 'FOLLOW_UPS' and record_id in
                (select to_char(followup_id) from follow_ups where patient_id = p_patient_id))
          or (table_name = 'REFERRALS' and record_id in
                (select to_char(referral_id) from referrals where patient_id = p_patient_id))
          or (table_name = 'DIAGNOSES' and record_id in
                (select to_char(diagnosis_id) from diagnoses where patient_id = p_patient_id))
          or (table_name = 'CARE_PLANS' and record_id in
                (select to_char(c.plan_id) from care_plans c
                   join diagnoses d on d.diagnosis_id = c.diagnosis_id where d.patient_id = p_patient_id))
       order by log_id;
    return l_cursor;
  end get_patient_history;

end ncd_audit_pkg;
/

show errors

column object_name format a28
column object_type format a14
column status      format a8
select object_name, object_type, status
  from user_objects
 where object_name in ('NCD_AUDIT_PKG', 'V_AUDIT_HISTORY')
 order by object_name, object_type;

column trigger_name format a30
column table_name   format a18
select trigger_name, table_name, status
  from user_triggers
 where trigger_name in ('TRG_PATIENTS_AUDIT_AIUD', 'TRG_SCREENINGS_AUDIT_AIUD', 'TRG_RISK_AUDIT_AIU',
                        'TRG_FOLLOWUPS_AUDIT_AIUD', 'TRG_REFERRALS_AUDIT_AIU', 'TRG_CAREPLANS_AUDIT_AIU')
 order by trigger_name;

declare
  c_pwd  constant varchar2(20) := 'Ncd@2026';
  l_pass number := 0;
  l_fail number := 0;
  l_district  number;
  l_p         number;
  l_x         number;
  l_c         number;
  l_nurse     number;
  l_n         number;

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
  function lines_block (p_call in varchar2) return varchar2 is
  begin
    return 'declare c sys_refcursor; a number; b timestamp; d number; e varchar2(100); f varchar2(120); g varchar2(30); '
        || 'h varchar2(50); i varchar2(10); j varchar2(4000); k varchar2(4000); m varchar2(300); n number := 0; '
        || 'begin c := ' || p_call || '; loop fetch c into a, b, d, e, f, g, h, i, j, k, m; exit when c%notfound; '
        || 'n := n + 1; end loop; close c; :1 := n; end;';
  end lines_block;

  function audit_lines (p_table in varchar2, p_record in varchar2, p_action in varchar2) return number is
    l_count number;
  begin
    select count(*) into l_count
      from audit_log
     where table_name = p_table and record_id = p_record and action = p_action;
    return l_count;
  end audit_lines;

  procedure cleanup is
  begin
    delete from follow_ups where patient_id in (select patient_id from patients where full_name like 'Hist Test%');
    delete from screenings where patient_id in (select patient_id from patients where full_name like 'Hist Test%');
    delete from patients where full_name like 'Hist Test%';
    commit;
  end cleanup;
begin
  cleanup;
  select district_id into l_district from districts where district_name = 'Gasabo';
  select user_id into l_nurse from app_users where email = 'nurse@ncdcare.test';

  heading('HISTORY TRIGGERS');
  login_as('nurse@ncdcare.test');
  try_func('nurse registers a patient',
    'begin :1 := ncd_patient_pkg.register_patient(''Hist Test Patient'', ''F'', add_months(trunc(sysdate), -360), ''0781234567'', '
    || l_district || '); end;', 'OK', l_p);
  result_row('the registration is in the history', '1', to_char(audit_lines('PATIENTS', to_char(l_p), 'INSERT')));
  try_sql('nurse changes the phone number',
    'begin ncd_patient_pkg.update_patient(' || l_p || ', null, ''0787654321'', null); end;', 'OK');
  result_row('the change of the phone is in the history', '1', to_char(audit_lines('PATIENTS', to_char(l_p), 'UPDATE')));
  select count(*) into l_n
    from audit_log
   where table_name = 'PATIENTS' and record_id = to_char(l_p) and action = 'UPDATE'
     and (new_value like '%0787654321%' or new_value like '%0781234567%');
  result_row('the history does not contain the phone number itself', '0', to_char(l_n));
  select count(*) into l_n
    from audit_log
   where table_name = 'PATIENTS' and record_id = to_char(l_p) and action = 'UPDATE' and new_value like '%phone%';
  result_row('the history says that the phone field changed', '1', to_char(l_n));
  try_func('nurse records a screening',
    'begin :1 := ncd_patient_pkg.record_screening(' || l_p || ', 28, 130, 85); end;', 'OK', l_x);
  result_row('the screening is in the history', '1', to_char(audit_lines('SCREENINGS', to_char(l_x), 'INSERT')));
  update screenings set bmi = 29 where screening_id = l_x;
  result_row('the change of the bmi is in the history', '1', to_char(audit_lines('SCREENINGS', to_char(l_x), 'UPDATE')));
  select count(*) into l_n
    from audit_log
   where table_name = 'SCREENINGS' and record_id = to_char(l_x) and action = 'UPDATE'
     and old_value like '%bmi=28%' and new_value like '%bmi=29%';
  result_row('the history keeps the old and the new bmi', '1', to_char(l_n));
  update screenings set notes = 'a note only' where screening_id = l_x;
  result_row('a change of the notes only adds no line', '1', to_char(audit_lines('SCREENINGS', to_char(l_x), 'UPDATE')));

  heading('READING THE HISTORY');
  login_as('admin@ncdcare.test');
  try_func('admin reads the history of the patient (lines found)',
    lines_block('ncd_audit_pkg.get_record_history(''PATIENTS'', ''' || l_p || ''')'), 'OK', l_c);
  result_row('  the registration and the change are there (2 lines)', '2', to_char(l_c));
  try_func('admin reads the history of the last 30 days (lines found)',
    lines_block('ncd_audit_pkg.get_audit_history'), 'OK', l_c);
  result_row('  the list is not empty', 'yes', case when l_c >= 1 then 'yes' else 'no' end);
  try_func('admin reads what the nurse did (lines found)',
    lines_block('ncd_audit_pkg.get_user_activity(' || l_nurse || ')'), 'OK', l_c);
  result_row('  the nurse has lines', 'yes', case when l_c >= 1 then 'yes' else 'no' end);
  try_func('admin reads the history of one table (lines found)',
    lines_block('ncd_audit_pkg.get_audit_history(''screenings'', 30)'), 'OK', l_c);
  result_row('  the screenings have lines', 'yes', case when l_c >= 1 then 'yes' else 'no' end);
  login_as('nurse@ncdcare.test');
  try_sql('nurse reads the whole history',
    'declare c sys_refcursor; begin c := ncd_audit_pkg.get_audit_history; close c; end;', '-20104');
  try_func('nurse reads the history of a patient of the own centre (lines found)',
    lines_block('ncd_audit_pkg.get_patient_history(' || l_p || ')'), 'OK', l_c);
  result_row('  the patient, the registration, the phone change and the screening lines (4 or more)', 'yes',
             case when l_c >= 4 then 'yes' else 'no' end);
  login_as('doctor2@ncdcare.test');
  try_sql('doctor of another health centre reads the history of the patient',
    'declare c sys_refcursor; begin c := ncd_audit_pkg.get_patient_history(' || l_p || '); close c; end;', '-20303');
  login_as('manager@ncdcare.test');
  try_sql('district manager reads the history of the patient',
    'declare c sys_refcursor; begin c := ncd_audit_pkg.get_patient_history(' || l_p || '); close c; end;', '-20104');
  try_sql('district manager reads the whole history',
    'declare c sys_refcursor; begin c := ncd_audit_pkg.get_audit_history; close c; end;', '-20104');

  heading('DELETING IS ALSO RECORDED');
  ncd_security_pkg.logout;
  cleanup;
  result_row('the deletion of the screening is in the history', '1', to_char(audit_lines('SCREENINGS', to_char(l_x), 'DELETE')));
  result_row('the deletion of the patient is in the history', '1', to_char(audit_lines('PATIENTS', to_char(l_p), 'DELETE')));
  try_sql('a history line cannot be deleted',
    'delete from audit_log where log_id = (select min(log_id) from audit_log)', '-20208');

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
