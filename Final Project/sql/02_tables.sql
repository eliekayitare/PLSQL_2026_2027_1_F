-- 02_tables.sql
-- run as owner. creates all the real (cleaned) tables for the system.
-- the staging tables that hold the raw files live separately in 04_staging.sql.

-- state and city give stations a simple location hierarchy (state has many cities).
create table state (
  state_id    number generated always as identity primary key,
  state_name  varchar2(100) not null unique
);

create table city (
  city_id    number generated always as identity primary key,
  city_name  varchar2(100) not null,
  state_id   number not null references state(state_id),
  constraint uq_city unique (city_name, state_id)
);

-- station: one monitoring station. status is kept in a short list of allowed values.
create table station (
  station_id         varchar2(20) primary key,
  station_name       varchar2(200) not null,
  city_id            number not null references city(city_id),
  status             varchar2(10) default 'UNKNOWN' not null,
  last_reading_date  date,
  constraint ck_station_status check (status in ('ACTIVE','INACTIVE','OFFLINE','UNKNOWN'))
);

-- app_role and app_user hold the three roles and the people who log in.
create table app_role (
  role_id    number primary key,
  role_name  varchar2(20) not null unique
);

create table app_user (
  user_id        number generated always as identity primary key,
  full_name      varchar2(100) not null,
  email          varchar2(150) not null unique,
  password_hash  varchar2(64) not null,
  role_id        number not null references app_role(role_id),
  is_active      char(1) default 'Y' not null,
  created_at     date default sysdate not null,
  constraint ck_user_active check (is_active in ('Y','N')),
  constraint ck_user_email check (regexp_like(email, '^[^@ ]+@[^@ ]+\.[^@ ]+$'))
);

-- reading: one daily set of pollutant values for a station.
-- the unique key stops the same station and date being loaded twice,
-- and the check constraint refuses negative pollutant values.
create table reading (
  reading_id    number generated always as identity primary key,
  station_id    varchar2(20) not null references station(station_id),
  reading_date  date not null,
  pm25 number(8,2), pm10 number(8,2), nitric_oxide number(8,2), no2 number(8,2),
  nox number(8,2), nh3 number(8,2), co number(8,2), so2 number(8,2), o3 number(8,2),
  benzene number(8,2), toluene number(8,2), xylene number(8,2),
  aqi number(5),
  aqi_bucket    varchar2(20),
  validated_by  number references app_user(user_id),
  validated_at  date,
  constraint uq_reading unique (station_id, reading_date),
  constraint ck_reading_nonneg check (
    nvl(pm25,0) >= 0 and nvl(pm10,0) >= 0 and nvl(nitric_oxide,0) >= 0 and nvl(no2,0) >= 0
    and nvl(nox,0) >= 0 and nvl(nh3,0) >= 0 and nvl(co,0) >= 0 and nvl(so2,0) >= 0
    and nvl(o3,0) >= 0 and nvl(benzene,0) >= 0 and nvl(toluene,0) >= 0 and nvl(xylene,0) >= 0)
);

-- speeds up the by-date queries used by the charts and forecast.
create index ix_reading_date on reading (reading_date);

-- rejected_row: every raw row that failed cleaning is kept here with its reason,
-- so nothing is ever thrown away silently.
create table rejected_row (
  reject_id       number generated always as identity primary key,
  source_file     varchar2(30) not null,
  station_id_raw  varchar2(50),
  raw_row         varchar2(1000),
  reason          varchar2(200) not null,
  rejected_at     date default sysdate not null
);

-- subscription: which stations a resident follows (unique stops following twice).
create table subscription (
  subscription_id  number generated always as identity primary key,
  user_id          number not null references app_user(user_id),
  station_id       varchar2(20) not null references station(station_id),
  created_at       date default sysdate not null,
  constraint uq_subscription unique (user_id, station_id)
);

-- threshold: the tunable rule values (the pm2.5 limit, follow limit, offline days).
create table threshold (
  threshold_code   varchar2(30) primary key,
  threshold_value  number not null,
  description      varchar2(200),
  constraint ck_threshold_positive check (threshold_value > 0)
);

-- alert: opened when a reading goes over the limit. a closed alert must carry a reason.
create table alert (
  alert_id      number generated always as identity primary key,
  station_id    varchar2(20) not null references station(station_id),
  reading_id    number not null references reading(reading_id),
  alert_date    date not null,
  pm25_value    number(8,2) not null,
  limit_value   number not null,
  status        varchar2(10) default 'OPEN' not null,
  closed_by     number references app_user(user_id),
  closed_at     date,
  close_reason  varchar2(200),
  constraint ck_alert_status check (status in ('OPEN','CLOSED')),
  constraint ck_alert_closed check (status = 'OPEN'
    or (closed_by is not null and closed_at is not null and close_reason is not null))
);

-- enforces the rule "only one open alert per station" at the database level:
-- the index only indexes open rows, so two open alerts for a station collide.
create unique index ux_alert_one_open on alert (case when status = 'OPEN' then station_id end);

-- notification: the simulated message sent to each follower when an alert opens.
create table notification (
  notification_id  number generated always as identity primary key,
  alert_id         number not null references alert(alert_id),
  user_id          number not null references app_user(user_id),
  email            varchar2(150) not null,
  message          varchar2(400) not null,
  status           varchar2(20) default 'SIMULATED' not null,
  created_at       date default sysdate not null
);

-- audit_log: the history trail. triggers write a row here on important changes,
-- recording both the application user and the database user.
create table audit_log (
  audit_id            number generated always as identity primary key,
  table_name          varchar2(30) not null,
  record_id           varchar2(50) not null,
  action              varchar2(10) not null,
  old_value           varchar2(500),
  new_value           varchar2(500),
  changed_by_user_id  number,
  db_user             varchar2(30) not null,
  changed_at          timestamp default systimestamp not null
);

-- forecast: the predicted pm2.5 per station and day produced by the forecast step.
create table forecast (
  forecast_id     number generated always as identity primary key,
  station_id      varchar2(20) not null references station(station_id),
  forecast_date   date not null,
  predicted_pm25  number(8,2) not null,
  method          varchar2(20) not null,
  created_at      date default sysdate not null,
  constraint uq_forecast unique (station_id, forecast_date)
);
