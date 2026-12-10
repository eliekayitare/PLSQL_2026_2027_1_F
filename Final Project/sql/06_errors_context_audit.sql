-- 06_errors_context_audit.sql
-- run as owner. three small support packages the rest of the logic builds on,
-- plus one helper function. these have no business rules of their own; they give
-- the other packages a shared way to raise errors, remember the current user, and
-- write history rows.

-- pkg_err: one place that defines every custom error. each named exception is tied
-- to an ora-200xx number so the website and sql developer show the same message.
create or replace package pkg_err as
  e_inactive_account    exception;
  e_not_allowed         exception;
  e_wrong_login         exception;
  e_email_exists        exception;
  e_max_subscriptions   exception;
  e_already_following   exception;
  e_station_not_found   exception;
  e_alert_not_found     exception;
  e_reason_required     exception;
  e_alert_closed        exception;
  e_negative_value      exception;
  e_reading_exists      exception;
  e_threshold_not_found exception;
  e_threshold_not_pos   exception;
  e_reading_not_found   exception;
  e_bad_status          exception;
  e_role_not_found      exception;
  e_user_not_found      exception;
  e_not_following       exception;

  pragma exception_init(e_inactive_account, -20001);
  pragma exception_init(e_not_allowed, -20002);
  pragma exception_init(e_wrong_login, -20003);
  pragma exception_init(e_email_exists, -20004);
  pragma exception_init(e_max_subscriptions, -20005);
  pragma exception_init(e_already_following, -20006);
  pragma exception_init(e_station_not_found, -20007);
  pragma exception_init(e_alert_not_found, -20008);
  pragma exception_init(e_reason_required, -20009);
  pragma exception_init(e_alert_closed, -20010);
  pragma exception_init(e_negative_value, -20011);
  pragma exception_init(e_reading_exists, -20012);
  pragma exception_init(e_threshold_not_found, -20013);
  pragma exception_init(e_threshold_not_pos, -20014);
  pragma exception_init(e_reading_not_found, -20015);
  pragma exception_init(e_bad_status, -20016);
  pragma exception_init(e_role_not_found, -20017);
  pragma exception_init(e_user_not_found, -20018);
  pragma exception_init(e_not_following, -20019);

  procedure raise_error(p_code number, p_message varchar2);
end pkg_err;
/

create or replace package body pkg_err as
  procedure raise_error(p_code number, p_message varchar2) is
  begin
    raise_application_error(p_code, p_message);
  end raise_error;
end pkg_err;
/

-- pkg_ctx: remembers which application user is currently acting, so the audit
-- triggers can record who made a change even though the database user is always owner.
create or replace package pkg_ctx as
  procedure set_user(p_user_id number);
  function get_user return number;
end pkg_ctx;
/

create or replace package body pkg_ctx as
  g_user_id number;

  procedure set_user(p_user_id number) is
  begin
    g_user_id := p_user_id;
  end set_user;

  function get_user return number is
  begin
    return g_user_id;
  end get_user;
end pkg_ctx;
/

-- pkg_audit: one helper that writes a row into audit_log, stamping it with both the
-- application user (from pkg_ctx) and the database user. the triggers call this.
create or replace package pkg_audit as
  procedure log_change(p_table varchar2, p_record_id varchar2, p_action varchar2,
                       p_old varchar2, p_new varchar2);
end pkg_audit;
/

create or replace package body pkg_audit as
  procedure log_change(p_table varchar2, p_record_id varchar2, p_action varchar2,
                       p_old varchar2, p_new varchar2) is
  begin
    insert into audit_log (table_name, record_id, action, old_value, new_value,
                           changed_by_user_id, db_user)
    values (p_table, p_record_id, p_action, p_old, p_new, pkg_ctx.get_user, user);
  end log_change;
end pkg_audit;
/

-- fn_aqi_bucket: turns a numeric aqi into its indian category band (good, poor, etc).
create or replace function fn_aqi_bucket(p_aqi number) return varchar2 is
begin
  if p_aqi is null then
    return null;
  elsif p_aqi <= 50 then
    return 'Good';
  elsif p_aqi <= 100 then
    return 'Satisfactory';
  elsif p_aqi <= 200 then
    return 'Moderate';
  elsif p_aqi <= 300 then
    return 'Poor';
  elsif p_aqi <= 400 then
    return 'Very Poor';
  else
    return 'Severe';
  end if;
end fn_aqi_bucket;
/