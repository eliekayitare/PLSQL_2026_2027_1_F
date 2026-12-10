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

create or replace package ncd_followup_pkg as

  function schedule_followup (p_patient_id in number, p_scheduled_date in date, p_assessment_id in number default null) return number;

  procedure reschedule_followup (p_followup_id in number, p_new_date in date);

  procedure complete_followup (p_followup_id in number, p_completed_date in date default null);

  function get_patient_followups (p_patient_id in number) return sys_refcursor;

  function get_due_followups (p_days_ahead in number default 7) return sys_refcursor;
end ncd_followup_pkg;
/

show errors

create or replace package body ncd_followup_pkg as

  procedure load_followup (p_followup_id in number, p_patient out number, p_status out varchar2) is
  begin
    select patient_id, status into p_patient, p_status from follow_ups where followup_id = p_followup_id;
  exception
    when no_data_found then
      raise_application_error(-20314, 'follow-up not found');
  end load_followup;

  function schedule_followup (p_patient_id in number, p_scheduled_date in date, p_assessment_id in number) return number is
    l_centre number;
    l_count  number;
    l_id     number;
  begin
    ncd_security_pkg.require_permission(ncd_security_pkg.c_schedule_followup);
    ncd_patient_pkg.require_patient_access(p_patient_id);
    l_centre := ncd_security_pkg.current_centre_id;
    if l_centre is null then
      raise_application_error(-20301, 'the logged-in user has no health centre');
    end if;
    if p_scheduled_date is null then
      raise_application_error(-20317, 'the follow-up date is required');
    end if;
    if trunc(p_scheduled_date) < trunc(sysdate) then
      raise_application_error(-20306, 'a follow-up cannot be scheduled in the past');
    end if;

    if p_assessment_id is not null then
      select count(*) into l_count
        from risk_assessments ra
        join screenings s on s.screening_id = ra.screening_id
       where ra.assessment_id = p_assessment_id
         and s.patient_id = p_patient_id;
      if l_count = 0 then
        raise_application_error(-20320, 'the assessment does not belong to this patient');
      end if;
    end if;

    insert into follow_ups (patient_id, assessment_id, centre_id, scheduled_date)
    values (p_patient_id, p_assessment_id, l_centre, trunc(p_scheduled_date))
    returning followup_id into l_id;
    return l_id;
  end schedule_followup;

  procedure reschedule_followup (p_followup_id in number, p_new_date in date) is
    l_patient number;
    l_status  follow_ups.status%type;
  begin
    ncd_security_pkg.require_permission(ncd_security_pkg.c_schedule_followup);
    load_followup(p_followup_id, l_patient, l_status);
    ncd_patient_pkg.require_patient_access(l_patient);
    if l_status <> 'Pending' then
      raise_application_error(-20307, 'only a pending follow-up can be rescheduled');
    end if;
    if p_new_date is null then
      raise_application_error(-20317, 'the new date is required');
    end if;
    if trunc(p_new_date) < trunc(sysdate) then
      raise_application_error(-20306, 'a follow-up cannot be scheduled in the past');
    end if;

    update follow_ups set scheduled_date = trunc(p_new_date) where followup_id = p_followup_id;
  end reschedule_followup;

  procedure complete_followup (p_followup_id in number, p_completed_date in date) is
    l_patient number;
    l_status  follow_ups.status%type;
    l_date    date := nvl(trunc(p_completed_date), trunc(sysdate));
  begin
    ncd_security_pkg.require_permission(ncd_security_pkg.c_close_followup);
    load_followup(p_followup_id, l_patient, l_status);
    ncd_patient_pkg.require_patient_access(l_patient);
    if l_status not in ('Pending', 'Defaulted') then
      raise_application_error(-20307, 'the follow-up is already done');
    end if;
    if l_date > trunc(sysdate) then
      raise_application_error(-20319, 'the completed date cannot be in the future');
    end if;

    update follow_ups set status = 'Done', completed_date = l_date where followup_id = p_followup_id;
  end complete_followup;

  function get_patient_followups (p_patient_id in number) return sys_refcursor is
    l_cursor sys_refcursor;
  begin
    ncd_patient_pkg.require_patient_access(p_patient_id);
    open l_cursor for
      select f.followup_id, f.scheduled_date, f.completed_date, f.status, f.assessment_id, h.centre_name
        from follow_ups f
        join health_centres h on h.centre_id = f.centre_id
       where f.patient_id = p_patient_id
       order by f.scheduled_date desc, f.followup_id desc;
    return l_cursor;
  end get_patient_followups;

  function get_due_followups (p_days_ahead in number) return sys_refcursor is
    l_centre number;
    l_cursor sys_refcursor;
  begin
    ncd_security_pkg.require_permission(ncd_security_pkg.c_view_centre_patients);
    l_centre := ncd_security_pkg.current_centre_id;
    open l_cursor for
      select f.followup_id, f.patient_id, p.full_name, f.scheduled_date, f.status,
             greatest(0, trunc(sysdate) - f.scheduled_date) as days_overdue
        from follow_ups f
        join patients p on p.patient_id = f.patient_id
       where f.centre_id = l_centre
         and f.status = 'Pending'
         and f.scheduled_date <= trunc(sysdate) + nvl(p_days_ahead, 7)
       order by f.scheduled_date, f.followup_id;
    return l_cursor;
  end get_due_followups;

end ncd_followup_pkg;
/

show errors

column object_name format a20
column object_type format a14
column status      format a8
select object_name, object_type, status
  from user_objects
 where object_name = 'NCD_FOLLOWUP_PKG'
 order by object_type;

declare
  c_pwd  constant varchar2(20) := 'Ncd@2026';
  l_pass number := 0;
  l_fail number := 0;
  l_nurse     number;
  l_centre    number;
  l_district  number;
  l_p         number;
  l_scr       number;
  l_high      number;
  l_auto      number;
  l_f1        number;
  l_f2        number;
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
    delete from notifications
     where alert_id in (select alert_id from alerts
                         where patient_id in (select patient_id from patients where full_name like 'Fu Test%'));
    delete from alerts where patient_id in (select patient_id from patients where full_name like 'Fu Test%');
    delete from follow_ups where patient_id in (select patient_id from patients where full_name like 'Fu Test%');
    delete from risk_assessments
     where screening_id in (select screening_id from screenings
                             where patient_id in (select patient_id from patients where full_name like 'Fu Test%'));
    delete from screenings where patient_id in (select patient_id from patients where full_name like 'Fu Test%');
    delete from patients where full_name like 'Fu Test%';
    commit;
  end cleanup;
begin
  cleanup;
  select user_id into l_nurse from app_users where email = 'nurse@ncdcare.test';
  select centre_id into l_centre from health_centres where centre_name = 'Gasabo Health Centre';
  select district_id into l_district from districts where district_name = 'Gasabo';

  login_as('doctor@ncdcare.test');
  insert into patients (full_name, sex, date_of_birth, district_id, registered_centre_id)
  values ('Fu Test Patient', 'M', add_months(trunc(sysdate), -540), l_district, l_centre)
  returning patient_id into l_p;
  insert into screenings (patient_id, centre_id, screened_by, screening_date, bmi, systolic_bp, diastolic_bp)
  values (l_p, l_centre, l_nurse, trunc(sysdate), 33, 160, 100) returning screening_id into l_scr;
  insert into risk_assessments (screening_id, risk_score, risk_level, method)
  values (l_scr, 0.9, 'High', 'fu test high') returning assessment_id into l_high;
  select followup_id into l_auto from follow_ups where assessment_id = l_high;

  heading('SCHEDULING');
  login_as('nurse@ncdcare.test');
  try_func('nurse schedules a follow-up in 5 days',
    'begin :1 := ncd_followup_pkg.schedule_followup(' || l_p || ', trunc(sysdate) + 5); end;', 'OK', l_f1);
  try_func('nurse schedules a follow-up yesterday',
    'begin :1 := ncd_followup_pkg.schedule_followup(' || l_p || ', trunc(sysdate) - 1); end;', '-20306', l_x);
  try_func('nurse schedules a follow-up without a date',
    'begin :1 := ncd_followup_pkg.schedule_followup(' || l_p || ', null); end;', '-20317', l_x);
  try_func('nurse links a follow-up to an assessment of another patient (id 0)',
    'begin :1 := ncd_followup_pkg.schedule_followup(' || l_p || ', trunc(sysdate) + 5, 0); end;', '-20320', l_x);
  try_func('nurse schedules a High risk follow-up 31 days after the screening',
    'begin :1 := ncd_followup_pkg.schedule_followup(' || l_p || ', trunc(sysdate) + 31, ' || l_high || '); end;',
    '-20212', l_x);
  try_func('nurse schedules a High risk follow-up 10 days after the screening',
    'begin :1 := ncd_followup_pkg.schedule_followup(' || l_p || ', trunc(sysdate) + 10, ' || l_high || '); end;',
    'OK', l_f2);
  login_as('doctor@ncdcare.test');
  try_func('doctor schedules a follow-up',
    'begin :1 := ncd_followup_pkg.schedule_followup(' || l_p || ', trunc(sysdate) + 5); end;', '-20104', l_x);
  login_as('doctor2@ncdcare.test');
  try_func('doctor of another health centre schedules a follow-up',
    'begin :1 := ncd_followup_pkg.schedule_followup(' || l_p || ', trunc(sysdate) + 5); end;', '-20104', l_x);
  login_as('manager@ncdcare.test');
  try_func('district manager schedules a follow-up',
    'begin :1 := ncd_followup_pkg.schedule_followup(' || l_p || ', trunc(sysdate) + 5); end;', '-20104', l_x);

  heading('RESCHEDULING');
  login_as('nurse@ncdcare.test');
  try_sql('nurse moves a follow-up to yesterday',
    'begin ncd_followup_pkg.reschedule_followup(' || l_f1 || ', trunc(sysdate) - 1); end;', '-20306');
  try_sql('nurse moves a follow-up to 8 days from now',
    'begin ncd_followup_pkg.reschedule_followup(' || l_f1 || ', trunc(sysdate) + 8); end;', 'OK');
  try_sql('nurse moves the High risk follow-up to 31 days after the screening',
    'begin ncd_followup_pkg.reschedule_followup(' || l_auto || ', trunc(sysdate) + 31); end;', '-20212');
  try_sql('nurse moves the High risk follow-up to 20 days after the screening',
    'begin ncd_followup_pkg.reschedule_followup(' || l_auto || ', trunc(sysdate) + 20); end;', 'OK');
  try_sql('nurse reschedules a follow-up that does not exist',
    'begin ncd_followup_pkg.reschedule_followup(0, trunc(sysdate) + 5); end;', '-20314');
  login_as('doctor@ncdcare.test');
  try_sql('doctor reschedules a follow-up',
    'begin ncd_followup_pkg.reschedule_followup(' || l_f1 || ', trunc(sysdate) + 9); end;', '-20104');

  heading('CLOSING');
  login_as('nurse@ncdcare.test');
  try_sql('nurse closes a follow-up', 'begin ncd_followup_pkg.complete_followup(' || l_f1 || '); end;', '-20104');
  login_as('doctor2@ncdcare.test');
  try_sql('doctor of another health centre closes a follow-up',
    'begin ncd_followup_pkg.complete_followup(' || l_f1 || '); end;', '-20303');
  login_as('doctor@ncdcare.test');
  try_sql('doctor closes a follow-up with a date in the future',
    'begin ncd_followup_pkg.complete_followup(' || l_f2 || ', trunc(sysdate) + 1); end;', '-20319');
  try_sql('doctor closes the follow-up', 'begin ncd_followup_pkg.complete_followup(' || l_f1 || '); end;', 'OK');
  try_sql('doctor closes it a second time', 'begin ncd_followup_pkg.complete_followup(' || l_f1 || '); end;', '-20307');
  login_as('nurse@ncdcare.test');
  try_sql('nurse reschedules a follow-up that is done',
    'begin ncd_followup_pkg.reschedule_followup(' || l_f1 || ', trunc(sysdate) + 5); end;', '-20307');

  heading('READING');
  login_as('nurse@ncdcare.test');
  try_sql('nurse reads the follow-ups of the patient',
    'declare c sys_refcursor; begin c := ncd_followup_pkg.get_patient_followups(' || l_p || '); close c; end;', 'OK');
  try_func('nurse reads the follow-ups due within 60 days (rows found)',
    'declare c sys_refcursor; a number; b number; n varchar2(100); d date; s varchar2(10); o number; k number := 0; '
    || 'begin c := ncd_followup_pkg.get_due_followups(60); loop fetch c into a, b, n, d, s, o; exit when c%notfound; '
    || 'k := k + 1; end loop; close c; :1 := k; end;', 'OK', l_c);
  result_row('  the two pending follow-ups of the test patient are in the list', 'yes',
             case when l_c >= 2 then 'yes' else 'no' end);
  login_as('doctor2@ncdcare.test');
  try_sql('doctor of another health centre reads the follow-ups of the patient',
    'declare c sys_refcursor; begin c := ncd_followup_pkg.get_patient_followups(' || l_p || '); close c; end;', '-20303');
  login_as('manager@ncdcare.test');
  try_sql('district manager reads the due follow-ups',
    'declare c sys_refcursor; begin c := ncd_followup_pkg.get_due_followups; close c; end;', '-20104');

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
