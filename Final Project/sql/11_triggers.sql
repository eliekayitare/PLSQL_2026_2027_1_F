-- 11_triggers.sql
-- run as owner. nine triggers that fire automatically. the first four do real work
-- (raise alerts, notify, keep stations fresh, fill the aqi band); the last five write
-- the audit history whenever an important value changes. all of them just call the
-- packages, so the logic stays in one place.

-- when a reading is inserted, check it against the limit and open an alert if needed.
create or replace trigger trg_reading_alert
after insert on reading
for each row
begin
  pkg_alert.raise_if_over_limit(:new.reading_id, :new.station_id, :new.reading_date, :new.pm25);
end;
/

-- when an alert is opened, message everyone who follows that station.
create or replace trigger trg_alert_notify
after insert on alert
for each row
begin
  pkg_alert.notify_subscribers(:new.alert_id, :new.station_id,
    :new.pm25_value, :new.alert_date, :new.limit_value);
end;
/

-- a new reading updates the station's last_reading_date and brings it back from offline.
create or replace trigger trg_reading_station
after insert on reading
for each row
begin
  update station
  set last_reading_date = greatest(nvl(last_reading_date, :new.reading_date), :new.reading_date),
      status = case when status = 'OFFLINE' then 'ACTIVE' else status end
  where station_id = :new.station_id;
end;
/

-- fills the aqi category band from the aqi number if it was not supplied.
create or replace trigger trg_reading_bucket
before insert or update of aqi on reading
for each row
begin
  if :new.aqi is not null and :new.aqi_bucket is null then
    :new.aqi_bucket := fn_aqi_bucket(:new.aqi);
  end if;
end;
/

-- history: record every change to a threshold value (old -> new).
create or replace trigger trg_audit_threshold
after update on threshold
for each row
when (old.threshold_value != new.threshold_value)
begin
  pkg_audit.log_change('THRESHOLD', :old.threshold_code, 'UPDATE',
    to_char(:old.threshold_value), to_char(:new.threshold_value));
end;
/

-- history: record every change to a station's status.
create or replace trigger trg_audit_station
after update of status on station
for each row
when (old.status != new.status)
begin
  pkg_audit.log_change('STATION', :old.station_id, 'UPDATE', :old.status, :new.status);
end;
/

-- history: record when a user's role or active flag changes.
create or replace trigger trg_audit_user
after update of role_id, is_active on app_user
for each row
when (old.role_id != new.role_id or old.is_active != new.is_active)
begin
  pkg_audit.log_change('APP_USER', to_char(:old.user_id), 'UPDATE',
    'role=' || :old.role_id || ',active=' || :old.is_active,
    'role=' || :new.role_id || ',active=' || :new.is_active);
end;
/

-- history: record when an alert is opened or closed.
create or replace trigger trg_audit_alert
after update of status on alert
for each row
when (old.status != new.status)
begin
  pkg_audit.log_change('ALERT', to_char(:old.alert_id), 'UPDATE', :old.status, :new.status);
end;
/

-- history: record when a reading's pm2.5 is corrected or it gets validated.
create or replace trigger trg_audit_reading
after update of pm25, validated_by on reading
for each row
when (nvl(old.pm25, -1) != nvl(new.pm25, -1)
      or nvl(old.validated_by, -1) != nvl(new.validated_by, -1))
begin
  pkg_audit.log_change('READING', to_char(:old.reading_id), 'UPDATE',
    'pm25=' || :old.pm25 || ',validated_by=' || :old.validated_by,
    'pm25=' || :new.pm25 || ',validated_by=' || :new.validated_by);
end;
/