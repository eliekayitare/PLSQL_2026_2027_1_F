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

create or replace package ncd_alert_pkg as

  function create_alert (p_patient_id in number, p_alert_type in varchar2, p_message in varchar2, p_severity in varchar2) return number;

  procedure resolve_alert (p_alert_id in number);

  function get_open_alerts return sys_refcursor;

  function get_my_notifications (p_unread_only in varchar2 default 'Y') return sys_refcursor;

  procedure mark_notification_read (p_notification_id in number);
  procedure mark_all_read;

  function unread_count return number;
end ncd_alert_pkg;
/

show errors

create or replace package body ncd_alert_pkg as

  function create_alert (p_patient_id in number, p_alert_type in varchar2, p_message in varchar2, p_severity in varchar2) return number is
    l_alert_id    number;
    l_centre      number;
    l_centre_name health_centres.centre_name%type;
  begin
    select p.registered_centre_id, h.centre_name
      into l_centre, l_centre_name
      from patients p
      join health_centres h on h.centre_id = p.registered_centre_id
     where p.patient_id = p_patient_id;

    insert into alerts (patient_id, alert_type, message, severity)
    values (p_patient_id, p_alert_type, p_message, p_severity)
    returning alert_id into l_alert_id;

    insert into notifications (user_id, alert_id, message)
    select distinct u.user_id, l_alert_id, p_message
      from app_users u
      join user_roles ur on ur.user_id = u.user_id
      join roles r       on r.role_id = ur.role_id
     where u.is_active = 'Y'
       and u.centre_id = l_centre
       and r.role_name in ('Nurse', 'Doctor');

    if p_severity = 'High' then
      insert into notifications (user_id, alert_id, message)
      select distinct u.user_id, l_alert_id,
             'A High severity ' || lower(replace(p_alert_type, '_', ' ')) || ' alert was raised at ' || l_centre_name
        from app_users u
        join user_roles ur on ur.user_id = u.user_id
        join roles r       on r.role_id = ur.role_id
       where u.is_active = 'Y'
         and r.role_name = 'District Health Manager';
    end if;

    return l_alert_id;
  end create_alert;

  procedure resolve_alert (p_alert_id in number) is
    l_patient number;
  begin
    ncd_security_pkg.require_permission(ncd_security_pkg.c_view_centre_patients);
    begin
      select patient_id into l_patient from alerts where alert_id = p_alert_id;
    exception
      when no_data_found then
        raise_application_error(-20309, 'alert not found');
    end;
    ncd_patient_pkg.require_patient_access(l_patient);

    update alerts set resolved_at = nvl(resolved_at, systimestamp) where alert_id = p_alert_id;
  end resolve_alert;

  function get_open_alerts return sys_refcursor is
    l_centre number;
    l_cursor sys_refcursor;
  begin
    ncd_security_pkg.require_permission(ncd_security_pkg.c_view_centre_patients);
    l_centre := ncd_security_pkg.current_centre_id;
    open l_cursor for
      select a.alert_id, a.patient_id, p.full_name as patient_name, a.alert_type, a.message, a.severity, a.created_at
        from alerts a
        join patients p on p.patient_id = a.patient_id
       where p.registered_centre_id = l_centre
         and a.resolved_at is null
       order by a.created_at desc, a.alert_id desc;
    return l_cursor;
  end get_open_alerts;

  function get_my_notifications (p_unread_only in varchar2) return sys_refcursor is
    l_user   number := ncd_security_pkg.current_user_id;
    l_cursor sys_refcursor;
  begin
    open l_cursor for
      select n.notification_id, n.alert_id, n.message, n.is_read, n.sent_at
        from notifications n
       where n.user_id = l_user
         and (nvl(p_unread_only, 'Y') = 'N' or n.is_read = 'N')
       order by n.sent_at desc, n.notification_id desc;
    return l_cursor;
  end get_my_notifications;

  procedure mark_notification_read (p_notification_id in number) is
    l_user number := ncd_security_pkg.current_user_id;
  begin
    update notifications
       set is_read = 'Y'
     where notification_id = p_notification_id
       and user_id = l_user;
    if sql%rowcount = 0 then
      raise_application_error(-20310, 'notification not found');
    end if;
  end mark_notification_read;

  procedure mark_all_read is
    l_user number := ncd_security_pkg.current_user_id;
  begin
    update notifications set is_read = 'Y' where user_id = l_user and is_read = 'N';
  end mark_all_read;

  function unread_count return number is
    l_user  number := ncd_security_pkg.current_user_id;
    l_count number;
  begin
    select count(*) into l_count from notifications where user_id = l_user and is_read = 'N';
    return l_count;
  end unread_count;

end ncd_alert_pkg;
/

show errors

create or replace trigger trg_risk_high_alert_aiu
  after insert or update of risk_level on risk_assessments
  for each row
  when (new.risk_level = 'High' and (old.risk_level is null or old.risk_level <> 'High'))
declare
  l_patient screenings.patient_id%type;
  l_name    patients.full_name%type;
  l_alert   number;
begin
  select s.patient_id, p.full_name
    into l_patient, l_name
    from screenings s
    join patients p on p.patient_id = s.patient_id
   where s.screening_id = :new.screening_id;

  l_alert := ncd_alert_pkg.create_alert(l_patient, 'HIGH_RISK',
               'High risk assessment (score ' || to_char(:new.risk_score, 'FM0.00') || ') for ' || l_name, 'High');
end;
/

create or replace trigger trg_fu_defaulted_alert_au
  after update of status on follow_ups
  for each row
  when (new.status = 'Defaulted' and old.status <> 'Defaulted')
declare
  l_name  patients.full_name%type;
  l_alert number;
begin
  select full_name into l_name from patients where patient_id = :new.patient_id;

  l_alert := ncd_alert_pkg.create_alert(:new.patient_id, 'FOLLOW_UP_DEFAULTED',
               'Follow-up of ' || to_char(:new.scheduled_date, 'yyyy-mm-dd') || ' was missed by ' || l_name, 'High');
end;
/

column object_name format a24
column object_type format a14
column status      format a8
select object_name, object_type, status
  from user_objects
 where object_name = 'NCD_ALERT_PKG'
 order by object_type;

column trigger_name format a30
column table_name   format a16
select trigger_name, table_name, status
  from user_triggers
 where trigger_name in ('TRG_RISK_HIGH_ALERT_AIU', 'TRG_FU_DEFAULTED_ALERT_AU')
 order by trigger_name;

column name format a30
column text format a100
select name, type, line, text
  from user_errors
 where name in ('NCD_ALERT_PKG', 'TRG_RISK_HIGH_ALERT_AIU', 'TRG_FU_DEFAULTED_ALERT_AU')
 order by name, sequence;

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
  l_low       number;
  l_alert     number;
  l_fid       number;
  l_n         number;
  l_x         number;
  l_c         number;
  l_u1        number;
  l_u2        number;
  l_nurse_nid number;
  l_doc_nid   number;
  l_sev       alerts.severity%type;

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
                         where patient_id in (select patient_id from patients where full_name like 'Alert Test%'));
    delete from alerts where patient_id in (select patient_id from patients where full_name like 'Alert Test%');
    delete from follow_ups where patient_id in (select patient_id from patients where full_name like 'Alert Test%');
    delete from risk_assessments
     where screening_id in (select screening_id from screenings
                             where patient_id in (select patient_id from patients where full_name like 'Alert Test%'));
    delete from screenings where patient_id in (select patient_id from patients where full_name like 'Alert Test%');
    delete from patients where full_name like 'Alert Test%';
    commit;
  end cleanup;

  function notes_for (p_alert in number, p_email in varchar2) return number is
    l_count number;
  begin
    select count(*) into l_count
      from notifications n
      join app_users u on u.user_id = n.user_id
     where n.alert_id = p_alert and u.email = p_email;
    return l_count;
  end notes_for;

  function alerts_of_type (p_type in varchar2) return number is
    l_count number;
  begin
    select count(*) into l_count from alerts where patient_id = l_p and alert_type = p_type;
    return l_count;
  end alerts_of_type;
begin
  cleanup;
  select user_id into l_nurse from app_users where email = 'nurse@ncdcare.test';
  select centre_id into l_centre from health_centres where centre_name = 'Gasabo Health Centre';
  select district_id into l_district from districts where district_name = 'Gasabo';

  login_as('doctor@ncdcare.test');
  insert into patients (full_name, sex, date_of_birth, district_id, registered_centre_id)
  values ('Alert Test Patient', 'F', add_months(trunc(sysdate), -600), l_district, l_centre)
  returning patient_id into l_p;
  insert into screenings (patient_id, centre_id, screened_by, screening_date, bmi, systolic_bp, diastolic_bp)
  values (l_p, l_centre, l_nurse, trunc(sysdate), 34, 165, 105) returning screening_id into l_scr;
  insert into risk_assessments (screening_id, risk_score, risk_level, method)
  values (l_scr, 0.9, 'High', 'alert test high') returning assessment_id into l_high;
  select alert_id into l_alert from alerts where patient_id = l_p and alert_type = 'HIGH_RISK';

  heading('A HIGH RISK ASSESSMENT RAISES AN ALERT AND NOTIFICATIONS');
  result_row('one HIGH_RISK alert exists for the patient', '1', to_char(alerts_of_type('HIGH_RISK')));
  select severity into l_sev from alerts where alert_id = l_alert;
  result_row('the alert has the severity', 'High', l_sev);
  result_row('the nurse of the health centre is notified', '1', to_char(notes_for(l_alert, 'nurse@ncdcare.test')));
  result_row('the doctor of the health centre is notified', '1', to_char(notes_for(l_alert, 'doctor@ncdcare.test')));
  result_row('the doctor of another health centre is not notified', '0', to_char(notes_for(l_alert, 'doctor2@ncdcare.test')));
  result_row('the admin is not notified', '0', to_char(notes_for(l_alert, 'admin@ncdcare.test')));
  result_row('the district manager is notified', '1', to_char(notes_for(l_alert, 'manager@ncdcare.test')));
  select count(*) into l_n
    from notifications n join app_users u on u.user_id = n.user_id
   where n.alert_id = l_alert and u.email = 'nurse@ncdcare.test' and n.message like '%Alert Test Patient%';
  result_row('the message to the nurse names the patient', '1', to_char(l_n));
  select count(*) into l_n
    from notifications n join app_users u on u.user_id = n.user_id
   where n.alert_id = l_alert and u.email = 'manager@ncdcare.test' and n.message like '%Alert Test%';
  result_row('the message to the district manager names no patient', '0', to_char(l_n));

  update risk_assessments set risk_score = 0.95 where assessment_id = l_high;
  result_row('re-scoring a High assessment raises no second alert', '1', to_char(alerts_of_type('HIGH_RISK')));
  insert into risk_assessments (screening_id, risk_score, risk_level, method)
  values (l_scr, 0.1, 'Low', 'alert test low') returning assessment_id into l_low;
  result_row('a Low risk assessment raises no alert', '1', to_char(alerts_of_type('HIGH_RISK')));
  update risk_assessments set risk_level = 'High', risk_score = 0.7 where assessment_id = l_low;
  result_row('a Low assessment changed to High raises an alert', '2', to_char(alerts_of_type('HIGH_RISK')));

  heading('DEFAULTED FOLLOW-UP ALERT');
  insert into follow_ups (patient_id, centre_id, scheduled_date)
  values (l_p, l_centre, trunc(sysdate) + 1) returning followup_id into l_fid;
  result_row('a pending follow-up raises no alert', '0', to_char(alerts_of_type('FOLLOW_UP_DEFAULTED')));
  update follow_ups set status = 'Defaulted' where followup_id = l_fid;
  result_row('a follow-up that becomes Defaulted raises an alert', '1', to_char(alerts_of_type('FOLLOW_UP_DEFAULTED')));
  update follow_ups set status = 'Defaulted' where followup_id = l_fid;
  result_row('saving it as Defaulted again raises no second alert', '1', to_char(alerts_of_type('FOLLOW_UP_DEFAULTED')));

  heading('WORKING WITH ALERTS');
  login_as('nurse@ncdcare.test');
  try_func('nurse reads the open alerts (the High risk alert is in the list)',
    'declare c sys_refcursor; a number; b number; n varchar2(100); t varchar2(40); m varchar2(300); s varchar2(10); '
    || 'd timestamp; k number := 0; begin c := ncd_alert_pkg.get_open_alerts; loop fetch c into a, b, n, t, m, s, d; '
    || 'exit when c%notfound; if a = ' || l_alert || ' then k := k + 1; end if; end loop; close c; :1 := k; end;',
    'OK', l_c);
  result_row('  the alert is found once', '1', to_char(l_c));
  login_as('doctor2@ncdcare.test');
  try_func('doctor of another health centre reads the open alerts',
    'declare c sys_refcursor; a number; b number; n varchar2(100); t varchar2(40); m varchar2(300); s varchar2(10); '
    || 'd timestamp; k number := 0; begin c := ncd_alert_pkg.get_open_alerts; loop fetch c into a, b, n, t, m, s, d; '
    || 'exit when c%notfound; if a = ' || l_alert || ' then k := k + 1; end if; end loop; close c; :1 := k; end;',
    'OK', l_c);
  result_row('  the alert of the other centre is not in the list', '0', to_char(l_c));
  try_sql('doctor of another health centre resolves the alert',
    'begin ncd_alert_pkg.resolve_alert(' || l_alert || '); end;', '-20303');
  login_as('manager@ncdcare.test');
  try_sql('district manager reads the open alerts',
    'declare c sys_refcursor; begin c := ncd_alert_pkg.get_open_alerts; close c; end;', '-20104');
  try_sql('district manager resolves the alert',
    'begin ncd_alert_pkg.resolve_alert(' || l_alert || '); end;', '-20104');
  login_as('nurse@ncdcare.test');
  try_sql('nurse resolves an alert that does not exist', 'begin ncd_alert_pkg.resolve_alert(0); end;', '-20309');
  try_sql('nurse resolves the alert', 'begin ncd_alert_pkg.resolve_alert(' || l_alert || '); end;', 'OK');
  select count(*) into l_n from alerts where alert_id = l_alert and resolved_at is not null;
  result_row('  the alert now has a resolved time', '1', to_char(l_n));

  heading('NOTIFICATIONS');
  select min(n.notification_id) into l_nurse_nid
    from notifications n join app_users u on u.user_id = n.user_id
   where n.alert_id = l_alert and u.email = 'nurse@ncdcare.test';
  select min(n.notification_id) into l_doc_nid
    from notifications n join app_users u on u.user_id = n.user_id
   where n.alert_id = l_alert and u.email = 'doctor@ncdcare.test';
  login_as('nurse@ncdcare.test');
  try_func('nurse counts the unread notifications', 'begin :1 := ncd_alert_pkg.unread_count; end;', 'OK', l_u1);
  result_row('  three or more are unread (two High risk alerts and a defaulted follow-up)', 'yes',
             case when l_u1 >= 3 then 'yes' else 'no' end);
  try_sql('nurse marks one notification as read',
    'begin ncd_alert_pkg.mark_notification_read(' || l_nurse_nid || '); end;', 'OK');
  try_func('nurse counts the unread notifications again', 'begin :1 := ncd_alert_pkg.unread_count; end;', 'OK', l_u2);
  result_row('  the unread count dropped by one', '1', to_char(l_u1 - l_u2));
  try_sql('nurse marks a notification of the doctor as read',
    'begin ncd_alert_pkg.mark_notification_read(' || l_doc_nid || '); end;', '-20310');
  try_sql('nurse reads the own notifications',
    'declare c sys_refcursor; begin c := ncd_alert_pkg.get_my_notifications(''N''); close c; end;', 'OK');
  try_sql('nurse marks all notifications as read', 'begin ncd_alert_pkg.mark_all_read; end;', 'OK');
  try_func('nurse counts the unread notifications at the end', 'begin :1 := ncd_alert_pkg.unread_count; end;', 'OK', l_u2);
  result_row('  none is unread', '0', to_char(l_u2));
  login_as('manager@ncdcare.test');
  try_func('district manager counts the unread notifications', 'begin :1 := ncd_alert_pkg.unread_count; end;', 'OK', l_u1);
  result_row('  at least one is unread', 'yes', case when l_u1 >= 1 then 'yes' else 'no' end);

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
