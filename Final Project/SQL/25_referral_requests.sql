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
   where object_type = 'PACKAGE BODY' and status = 'VALID' and object_name in ('NCD_ALERT_PKG', 'NCD_CLINICAL_PKG', 'NCD_PATIENT_PKG');
  if l_count < 3 then
    raise_application_error(-20002, 'a package is missing - run scripts 12, 13 and 16 first');
  end if;
end;
/

create or replace package ncd_referral_request_pkg as

  function request_referral (p_patient_id in number, p_note in varchar2 default null) return number;

  function get_requests return sys_refcursor;

  function get_high_risk_patients return sys_refcursor;
end ncd_referral_request_pkg;
/

show errors

create or replace package body ncd_referral_request_pkg as

  function request_referral (p_patient_id in number, p_note in varchar2) return number is
    l_assessment number;
    l_level      risk_assessments.risk_level%type;
    l_name       patients.full_name%type;
    l_centre     number;
    l_open       number;
    l_alert      number;
    l_message    varchar2(300);
    l_nurse      app_users.full_name%type;
  begin
    ncd_security_pkg.require_permission(ncd_security_pkg.c_schedule_followup);
    ncd_patient_pkg.require_patient_access(p_patient_id);

    select p.full_name, p.registered_centre_id into l_name, l_centre from patients p where p.patient_id = p_patient_id;

    begin
      select assessment_id, risk_level
        into l_assessment, l_level
        from (select ra.assessment_id, ra.risk_level
                from risk_assessments ra
                join screenings s on s.screening_id = ra.screening_id
               where s.patient_id = p_patient_id
               order by s.screening_date desc, ra.assessed_at desc, ra.assessment_id desc)
       where rownum = 1;
    exception
      when no_data_found then
        raise_application_error(-20333, 'the patient has no risk assessment yet');
    end;
    if l_level <> 'High' then
      raise_application_error(-20331, 'a referral can only be requested for a patient whose latest risk assessment is High');
    end if;

    select count(*) into l_open from alerts
     where patient_id = p_patient_id and alert_type = 'REFERRAL_REQUEST' and resolved_at is null;
    if l_open > 0 then
      raise_application_error(-20332, 'a referral request is already open for this patient');
    end if;

    select full_name into l_nurse from app_users where user_id = ncd_security_pkg.current_user_id;
    l_message := substr('Referral requested by ' || l_nurse || ' for ' || l_name
                        || case when trim(p_note) is not null then ': ' || trim(p_note) end, 1, 300);

    insert into alerts (patient_id, alert_type, message, severity)
    values (p_patient_id, 'REFERRAL_REQUEST', l_message, 'High')
    returning alert_id into l_alert;

    -- only the active doctors of the health centre of the patient
    insert into notifications (user_id, alert_id, message)
    select distinct u.user_id, l_alert, l_message
      from app_users u
      join user_roles ur on ur.user_id = u.user_id
      join roles r       on r.role_id = ur.role_id
     where u.is_active = 'Y' and u.centre_id = l_centre and r.role_name = 'Doctor';

    return l_alert;
  end request_referral;

  function get_requests return sys_refcursor is
    l_cursor sys_refcursor;
    l_centre number;
  begin
    ncd_security_pkg.require_permission(ncd_security_pkg.c_view_centre_patients);
    l_centre := ncd_security_pkg.current_centre_id;
    open l_cursor for
      select a.alert_id, a.patient_id, p.full_name as patient_name, l.assessment_id, l.risk_level, l.risk_score,
             a.created_at as requested_at, a.message
        from alerts a
        join patients p on p.patient_id = a.patient_id
        left join (select assessment_id, patient_id, risk_level, risk_score
                     from (select ra.assessment_id, s.patient_id, ra.risk_level, ra.risk_score,
                                  row_number() over (partition by s.patient_id
                                                     order by s.screening_date desc, ra.assessed_at desc, ra.assessment_id desc) rn
                             from risk_assessments ra join screenings s on s.screening_id = ra.screening_id)
                    where rn = 1) l on l.patient_id = a.patient_id
       where a.alert_type = 'REFERRAL_REQUEST' and a.resolved_at is null and p.registered_centre_id = l_centre
       order by a.created_at, a.alert_id;
    return l_cursor;
  end get_requests;

  function get_high_risk_patients return sys_refcursor is
    l_cursor sys_refcursor;
    l_centre number;
  begin
    ncd_security_pkg.require_permission(ncd_security_pkg.c_view_centre_patients);
    l_centre := ncd_security_pkg.current_centre_id;
    open l_cursor for
      select x.patient_id, x.patient_name, x.risk_score, x.screening_date
        from (select p.patient_id, p.full_name as patient_name, ra.risk_score, s.screening_date, ra.risk_level,
                     row_number() over (partition by p.patient_id
                                        order by s.screening_date desc, ra.assessed_at desc, ra.assessment_id desc) rn
                from patients p
                join screenings s on s.patient_id = p.patient_id
                join risk_assessments ra on ra.screening_id = s.screening_id
               where p.registered_centre_id = l_centre
             ) x
       where x.rn = 1 and x.risk_level = 'High'
         and not exists (select 1 from alerts a
                          where a.patient_id = x.patient_id and a.alert_type = 'REFERRAL_REQUEST' and a.resolved_at is null)
         and not exists (select 1 from referrals r
                          where r.patient_id = x.patient_id and r.status in ('Pending', 'Approved'))
       order by x.screening_date desc, x.patient_name;
    return l_cursor;
  end get_high_risk_patients;

end ncd_referral_request_pkg;
/

show errors

create or replace trigger trg_referrals_request_ai
  after insert on referrals
  for each row
begin
  update alerts
     set resolved_at = systimestamp
   where patient_id = :new.patient_id and alert_type = 'REFERRAL_REQUEST' and resolved_at is null;
end;
/

show errors

column object_name format a30
column object_type format a14
column status      format a8
select object_name, object_type, status
  from user_objects
 where object_name in ('NCD_REFERRAL_REQUEST_PKG', 'TRG_REFERRALS_REQUEST_AI')
 order by object_name, object_type;

declare
  c_pwd  constant varchar2(20) := 'Ncd@2026';
  l_pass number := 0;
  l_fail number := 0;
  l_district number;
  l_ph number; l_sh number; l_ah number;
  l_pl number; l_sl number; l_al number;
  l_alert number; l_ref number; l_x number;
  l_assessment number;

  procedure line (p_text in varchar2) is begin dbms_output.put_line(p_text); end line;

  procedure heading (p_title in varchar2) is
  begin
    line(chr(10) || p_title);
    line(rpad('test', 70) || rpad('expected', 10) || rpad('actual', 10) || 'result');
    line(rpad('-', 98, '-'));
  end heading;

  procedure result_row (p_label in varchar2, p_expected in varchar2, p_actual in varchar2) is
    l_result varchar2(4);
  begin
    if p_expected = p_actual then l_pass := l_pass + 1; l_result := 'PASS';
    else l_fail := l_fail + 1; l_result := 'FAIL'; end if;
    line(rpad(p_label, 70) || rpad(p_expected, 10) || rpad(p_actual, 10) || l_result);
  end result_row;

  procedure try_sql (p_label in varchar2, p_sql in varchar2, p_expected in varchar2) is
    l_actual varchar2(20);
  begin
    begin execute immediate p_sql; l_actual := 'OK';
    exception when others then l_actual := to_char(sqlcode); end;
    result_row(p_label, p_expected, l_actual);
  end try_sql;

  function login_code (p_email in varchar2, p_pwd in varchar2) return varchar2 is
    l_dummy number;
  begin
    ncd_security_pkg.logout;
    l_dummy := ncd_security_pkg.login(p_email, p_pwd);
    return 'OK';
  exception when others then return to_char(sqlcode);
  end login_code;

  procedure login_as (p_email in varchar2) is
  begin
    if login_code(p_email, c_pwd) <> 'OK' then
      raise_application_error(-20999, 'test login failed for ' || p_email);
    end if;
  end login_as;

  function open_requests return number is
    l_cur sys_refcursor; l_n number := 0;
    l_a number; l_p number; l_name varchar2(200); l_as number; l_lv varchar2(10); l_sc number; l_at timestamp; l_msg varchar2(400);
  begin
    l_cur := ncd_referral_request_pkg.get_requests;
    loop
      fetch l_cur into l_a, l_p, l_name, l_as, l_lv, l_sc, l_at, l_msg;
      exit when l_cur%notfound;
      if l_name like 'Request Test%' then l_n := l_n + 1; end if;
    end loop;
    close l_cur;
    return l_n;
  end open_requests;

  function high_list return number is
    l_cur sys_refcursor; l_n number := 0; l_p number; l_name varchar2(200); l_sc number; l_d date;
  begin
    l_cur := ncd_referral_request_pkg.get_high_risk_patients;
    loop
      fetch l_cur into l_p, l_name, l_sc, l_d;
      exit when l_cur%notfound;
      if l_name like 'Request Test%' then l_n := l_n + 1; end if;
    end loop;
    close l_cur;
    return l_n;
  end high_list;

  procedure cleanup is
  begin
    delete from notifications where alert_id in (select alert_id from alerts where patient_id in (select patient_id from patients where full_name like 'Request Test%'));
    delete from alerts where patient_id in (select patient_id from patients where full_name like 'Request Test%');
    delete from referrals where patient_id in (select patient_id from patients where full_name like 'Request Test%');
    delete from follow_ups where patient_id in (select patient_id from patients where full_name like 'Request Test%');
    delete from risk_assessments where screening_id in (select screening_id from screenings where patient_id in (select patient_id from patients where full_name like 'Request Test%'));
    delete from screenings where patient_id in (select patient_id from patients where full_name like 'Request Test%');
    delete from patients where full_name like 'Request Test%';
    commit;
  end cleanup;
begin
  cleanup;
  select district_id into l_district from districts where district_name = 'Gasabo';

  login_as('nurse@ncdcare.test');
  l_ph := ncd_patient_pkg.register_patient('Request Test High', 'F', add_months(trunc(sysdate), -660), '0788000771', l_district);
  l_sh := ncd_patient_pkg.record_screening(l_ph, 34, 165, 105, 1, 1, 0, 4, 'request test');
  l_ah := ncd_risk_pkg.store_prediction(l_sh, 0.9, 'request_test');
  l_pl := ncd_patient_pkg.register_patient('Request Test Low', 'M', add_months(trunc(sysdate), -480), '0788000772', l_district);
  l_sl := ncd_patient_pkg.record_screening(l_pl, 24, 118, 76, 0, 0, 1, 2);
  l_al := ncd_risk_pkg.store_prediction(l_sl, 0.01, 'request_test');

  heading('THE NURSE REQUESTS A REFERRAL');
  result_row('the High risk patient is listed for a request', '1', to_char(high_list));
  try_sql('request for a Low risk patient is refused',
    'declare x number; begin x := ncd_referral_request_pkg.request_referral(' || l_pl || ', ''test''); end;', '-20331');
  try_sql('request for a High risk patient is accepted',
    'declare x number; begin x := ncd_referral_request_pkg.request_referral(' || l_ph || ', ''blood pressure 165/105''); end;', 'OK');
  try_sql('a second open request for the same patient is refused',
    'declare x number; begin x := ncd_referral_request_pkg.request_referral(' || l_ph || '); end;', '-20332');
  result_row('the nurse sees the open request', '1', to_char(open_requests));
  result_row('the High risk patient is not listed again for a request', '0', to_char(high_list));

  heading('THE DOCTOR RECEIVES AND DECIDES');
  login_as('doctor@ncdcare.test');
  result_row('the doctor of the centre sees the request', '1', to_char(open_requests));
  select count(*) into l_x from notifications n join alerts a on a.alert_id = n.alert_id
   where a.patient_id = l_ph and a.alert_type = 'REFERRAL_REQUEST' and n.user_id = ncd_security_pkg.current_user_id;
  result_row('the doctor has a notification for it', '1', to_char(l_x));
  login_as('doctor2@ncdcare.test');
  result_row('a doctor of another centre does not see it', '0', to_char(open_requests));
  login_as('manager@ncdcare.test');
  try_sql('the district manager cannot read the requests', 'declare c sys_refcursor; begin c := ncd_referral_request_pkg.get_requests; end;', '-20104');
  login_as('admin@ncdcare.test');
  try_sql('the admin cannot send a request',
    'declare x number; begin x := ncd_referral_request_pkg.request_referral(' || l_ph || '); end;', '-20104');

  login_as('doctor@ncdcare.test');
  select assessment_id into l_assessment from risk_assessments where screening_id = l_sh;
  try_sql('the doctor creates the referral from the request',
    'declare x number; begin x := ncd_clinical_pkg.create_referral(' || l_ph || ', ' || l_assessment || ', null, ''Kigali University Hospital'', ''High risk, hypertension''); end;', 'OK');
  result_row('the request is closed by the referral', '0', to_char(open_requests));

  ncd_security_pkg.logout;
  cleanup;
  line(chr(10) || rpad('=', 98, '='));
  line(l_pass || ' passed, ' || l_fail || ' failed');
exception
  when others then
    rollback; ncd_security_pkg.logout; cleanup; raise;
end;
/
