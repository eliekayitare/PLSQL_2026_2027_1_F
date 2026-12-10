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
  select count(*) into l_count from user_tables where table_name = 'FOLLOW_UPS';
  if l_count = 0 then
    raise_application_error(-20002, 'follow_ups not found - run 03_create_tables.sql first');
  end if;
end;
/

create or replace package ncd_followup_job_pkg as

  procedure mark_defaulted (p_marked out number);

  procedure mark_defaulted;
end ncd_followup_job_pkg;
/

show errors

create or replace package body ncd_followup_job_pkg as

  procedure mark_defaulted (p_marked out number) is
    l_days number := ncd_trg_support_pkg.config_number('missed_followup_days', 7);
  begin
    update follow_ups
       set status = 'Defaulted'
     where status = 'Pending'
       and scheduled_date < trunc(sysdate) - l_days;
    p_marked := sql%rowcount;
    commit;
  end mark_defaulted;

  procedure mark_defaulted is
    l_marked number;
  begin
    mark_defaulted(l_marked);
  end mark_defaulted;

end ncd_followup_job_pkg;
/

show errors

begin
  begin
    dbms_scheduler.drop_job(job_name => 'NCD_DEFAULTED_FOLLOWUP_JOB', force => true);
  exception
    when others then
      null;
  end;

  dbms_scheduler.create_job(
    job_name        => 'NCD_DEFAULTED_FOLLOWUP_JOB',
    job_type        => 'PLSQL_BLOCK',
    job_action      => 'begin ncd_followup_job_pkg.mark_defaulted; end;',
    start_date      => systimestamp,
    repeat_interval => 'FREQ=DAILY;BYHOUR=1;BYMINUTE=0;BYSECOND=0',
    enabled         => true,
    comments        => 'marks follow-ups missed by more than missed_followup_days as Defaulted');
end;
/

column object_name format a24
column object_type format a14
column status      format a8
select object_name, object_type, status
  from user_objects
 where object_name = 'NCD_FOLLOWUP_JOB_PKG'
 order by object_type;

column job_name        format a28
column enabled         format a8
column repeat_interval format a42
select job_name, enabled, repeat_interval, to_char(next_run_date, 'yyyy-mm-dd hh24:mi') as next_run
  from user_scheduler_jobs
 where job_name = 'NCD_DEFAULTED_FOLLOWUP_JOB';

declare
  c_pwd  constant varchar2(20) := 'Ncd@2026';
  l_pass number := 0;
  l_fail number := 0;
  l_centre    number;
  l_district  number;
  l_p         number;
  l_a         number;
  l_b         number;
  l_c         number;
  l_d         number;
  l_e         number;
  l_f         number;
  l_marked    number;
  l_again     number;
  l_days      number := ncd_trg_support_pkg.config_number('missed_followup_days', 7);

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
                         where patient_id in (select patient_id from patients where full_name like 'Job Test%'));
    delete from alerts where patient_id in (select patient_id from patients where full_name like 'Job Test%');
    delete from follow_ups where patient_id in (select patient_id from patients where full_name like 'Job Test%');
    delete from patients where full_name like 'Job Test%';
    commit;
  end cleanup;

  function new_followup (p_days_ago in number) return number is
    l_id number;
  begin
    insert into follow_ups (patient_id, centre_id, scheduled_date)
    values (l_p, l_centre, trunc(sysdate) + 1)
    returning followup_id into l_id;
    update follow_ups set scheduled_date = trunc(sysdate) - p_days_ago where followup_id = l_id;
    return l_id;
  end new_followup;

  function status_of (p_id in number) return varchar2 is
    l_status follow_ups.status%type;
  begin
    select status into l_status from follow_ups where followup_id = p_id;
    return l_status;
  end status_of;
begin
  cleanup;
  select centre_id into l_centre from health_centres where centre_name = 'Gasabo Health Centre';
  select district_id into l_district from districts where district_name = 'Gasabo';

  insert into patients (full_name, sex, date_of_birth, district_id, registered_centre_id)
  values ('Job Test Patient', 'F', add_months(trunc(sysdate), -420), l_district, l_centre)
  returning patient_id into l_p;

  l_a := new_followup(l_days + 3);    
  l_b := new_followup(l_days + 1);    
  l_c := new_followup(l_days);        
  l_d := new_followup(3);             
  l_e := new_followup(20);            
  update follow_ups set status = 'Done', completed_date = trunc(sysdate) - 20 where followup_id = l_e;
  l_f := new_followup(15);            
  update follow_ups set status = 'Defaulted' where followup_id = l_f;

  ncd_followup_job_pkg.mark_defaulted(l_marked);

  heading('BUSINESS RULE 7: A FOLLOW-UP MISSED BY MORE THAN ' || l_days || ' DAYS BECOMES DEFAULTED');
  result_row('overdue by ' || (l_days + 3) || ' days (Pending) becomes', 'Defaulted', status_of(l_a));
  result_row('overdue by ' || (l_days + 1) || ' days (Pending) becomes', 'Defaulted', status_of(l_b));
  result_row('overdue by exactly ' || l_days || ' days (Pending) stays', 'Pending', status_of(l_c));
  result_row('overdue by 3 days (Pending) stays', 'Pending', status_of(l_d));
  result_row('an old follow-up that is Done stays', 'Done', status_of(l_e));
  result_row('an old follow-up that is Defaulted stays', 'Defaulted', status_of(l_f));
  result_row('the procedure reported the two new ones or more', 'yes', case when l_marked >= 2 then 'yes' else 'no' end);

  ncd_followup_job_pkg.mark_defaulted(l_again);
  result_row('a second run marks nothing new', '0', to_char(l_again));
  try_sql('the version without a result parameter (used by the job) also runs',
    'begin ncd_followup_job_pkg.mark_defaulted; end;', 'OK');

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
