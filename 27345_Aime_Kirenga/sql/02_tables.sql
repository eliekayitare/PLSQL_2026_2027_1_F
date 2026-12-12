-- =========================================================
-- 02_tables.sql : all project tables (run as AIRQ)
-- Order matters: a table is created after the tables it references.
-- =========================================================

-- ---------- Places ----------
CREATE TABLE provinces (
  province_id   NUMBER GENERATED ALWAYS AS IDENTITY,
  province_name VARCHAR2(30) NOT NULL,
  CONSTRAINT pk_provinces PRIMARY KEY (province_id),
  CONSTRAINT uq_provinces_name UNIQUE (province_name)
);

CREATE TABLE grid_areas (
  grid_area_id   NUMBER GENERATED ALWAYS AS IDENTITY,
  grid_code      VARCHAR2(10) NOT NULL,
  latitude       NUMBER(8,5)  NOT NULL,
  longitude      NUMBER(8,5)  NOT NULL,
  elevation_m    NUMBER(5),
  CONSTRAINT pk_grid_areas PRIMARY KEY (grid_area_id),
  CONSTRAINT uq_grid_areas_code UNIQUE (grid_code),
  CONSTRAINT ck_grid_lat CHECK (latitude  BETWEEN -2.9 AND -1.0),
  CONSTRAINT ck_grid_lon CHECK (longitude BETWEEN 28.8 AND 31.0)
);

CREATE TABLE districts (
  district_id    NUMBER GENERATED ALWAYS AS IDENTITY,
  district_name  VARCHAR2(30) NOT NULL,
  province_id    NUMBER       NOT NULL,
  grid_area_id   NUMBER,
  latitude       NUMBER(8,5)  NOT NULL,
  longitude      NUMBER(8,5)  NOT NULL,
  CONSTRAINT pk_districts PRIMARY KEY (district_id),
  CONSTRAINT uq_districts_name UNIQUE (district_name),
  CONSTRAINT fk_districts_province FOREIGN KEY (province_id)
    REFERENCES provinces (province_id),
  CONSTRAINT fk_districts_grid FOREIGN KEY (grid_area_id)
    REFERENCES grid_areas (grid_area_id),
  CONSTRAINT ck_dist_lat CHECK (latitude  BETWEEN -2.9 AND -1.0),
  CONSTRAINT ck_dist_lon CHECK (longitude BETWEEN 28.8 AND 31.0)
);

-- ---------- Air data ----------
CREATE TABLE aqi_categories (
  category_id     NUMBER GENERATED ALWAYS AS IDENTITY,
  category_name   VARCHAR2(40)  NOT NULL,
  min_aqi         NUMBER(3)     NOT NULL,
  max_aqi         NUMBER(3)     NOT NULL,
  health_message  VARCHAR2(300) NOT NULL,
  CONSTRAINT pk_aqi_categories PRIMARY KEY (category_id),
  CONSTRAINT uq_aqi_cat_name UNIQUE (category_name),
  CONSTRAINT ck_aqi_cat_range CHECK (min_aqi >= 0 AND max_aqi <= 500 AND min_aqi < max_aqi)
);

CREATE TABLE air_readings (
  reading_id     NUMBER GENERATED ALWAYS AS IDENTITY,
  grid_area_id   NUMBER      NOT NULL,
  reading_time   DATE        NOT NULL,
  pm10           NUMBER(7,2),
  pm2_5          NUMBER(7,2),
  co             NUMBER(8,2),
  no2            NUMBER(7,2),
  so2            NUMBER(7,2),
  o3             NUMBER(7,2),
  dust           NUMBER(7,2),
  uv_index       NUMBER(4,2),
  us_aqi         NUMBER(3),
  category_id    NUMBER,
  source         VARCHAR2(10) DEFAULT 'CAMS' NOT NULL,
  CONSTRAINT pk_air_readings PRIMARY KEY (reading_id),
  CONSTRAINT fk_readings_grid FOREIGN KEY (grid_area_id)
    REFERENCES grid_areas (grid_area_id),
  CONSTRAINT fk_readings_category FOREIGN KEY (category_id)
    REFERENCES aqi_categories (category_id),
  CONSTRAINT uq_readings_grid_time UNIQUE (grid_area_id, reading_time),
  CONSTRAINT ck_readings_not_negative CHECK (
    pm10 >= 0 AND pm2_5 >= 0 AND co >= 0 AND no2 >= 0
    AND so2 >= 0 AND o3 >= 0 AND dust >= 0 AND uv_index >= 0),
  CONSTRAINT ck_readings_pm CHECK (pm2_5 <= pm10),
  CONSTRAINT ck_readings_aqi CHECK (us_aqi BETWEEN 0 AND 500),
  CONSTRAINT ck_readings_source CHECK (source IN ('CAMS','MANUAL'))
);

-- ---------- People and access ----------
CREATE TABLE roles (
  role_id     NUMBER GENERATED ALWAYS AS IDENTITY,
  role_name   VARCHAR2(30) NOT NULL,
  CONSTRAINT pk_roles PRIMARY KEY (role_id),
  CONSTRAINT uq_roles_name UNIQUE (role_name),
  CONSTRAINT ck_roles_name CHECK (role_name IN ('CITIZEN','HEALTH_OFFICER','ANALYST','ADMIN'))
);

CREATE TABLE app_users (
  user_id       NUMBER GENERATED ALWAYS AS IDENTITY,
  full_name     VARCHAR2(100) NOT NULL,
  email         VARCHAR2(100) NOT NULL,
  role_id       NUMBER        NOT NULL,
  is_active     CHAR(1)       DEFAULT 'Y' NOT NULL,
  is_sensitive  CHAR(1)       DEFAULT 'N' NOT NULL,
  created_at    DATE          DEFAULT SYSDATE NOT NULL,
  CONSTRAINT pk_app_users PRIMARY KEY (user_id),
  CONSTRAINT uq_app_users_email UNIQUE (email),
  CONSTRAINT fk_app_users_role FOREIGN KEY (role_id)
    REFERENCES roles (role_id),
  CONSTRAINT ck_app_users_active CHECK (is_active IN ('Y','N')),
  CONSTRAINT ck_app_users_sensitive CHECK (is_sensitive IN ('Y','N')),
  CONSTRAINT ck_app_users_email CHECK (email LIKE '%_@_%._%')
);

CREATE TABLE officer_districts (
  user_id      NUMBER NOT NULL,
  district_id  NUMBER NOT NULL,
  assigned_at  DATE   DEFAULT SYSDATE NOT NULL,
  CONSTRAINT pk_officer_districts PRIMARY KEY (user_id, district_id),
  CONSTRAINT fk_offdist_user FOREIGN KEY (user_id)
    REFERENCES app_users (user_id),
  CONSTRAINT fk_offdist_district FOREIGN KEY (district_id)
    REFERENCES districts (district_id)
);

CREATE TABLE subscriptions (
  subscription_id  NUMBER GENERATED ALWAYS AS IDENTITY,
  user_id          NUMBER NOT NULL,
  district_id      NUMBER NOT NULL,
  subscribed_at    DATE   DEFAULT SYSDATE NOT NULL,
  CONSTRAINT pk_subscriptions PRIMARY KEY (subscription_id),
  CONSTRAINT uq_subscriptions UNIQUE (user_id, district_id),
  CONSTRAINT fk_subs_user FOREIGN KEY (user_id)
    REFERENCES app_users (user_id),
  CONSTRAINT fk_subs_district FOREIGN KEY (district_id)
    REFERENCES districts (district_id)
);

-- ---------- Alerts and advice ----------
CREATE TABLE thresholds (
  threshold_id   NUMBER GENERATED ALWAYS AS IDENTITY,
  applies_to     VARCHAR2(10) NOT NULL,
  aqi_limit      NUMBER(3)    NOT NULL,
  updated_by     NUMBER,
  updated_at     DATE DEFAULT SYSDATE NOT NULL,
  CONSTRAINT pk_thresholds PRIMARY KEY (threshold_id),
  CONSTRAINT uq_thresholds_applies UNIQUE (applies_to),
  CONSTRAINT ck_thresholds_applies CHECK (applies_to IN ('GENERAL','SENSITIVE')),
  CONSTRAINT ck_thresholds_limit CHECK (aqi_limit BETWEEN 0 AND 500),
  CONSTRAINT fk_thresholds_user FOREIGN KEY (updated_by)
    REFERENCES app_users (user_id)
);

CREATE TABLE alerts (
  alert_id         NUMBER GENERATED ALWAYS AS IDENTITY,
  district_id      NUMBER   NOT NULL,
  reading_id       NUMBER   NOT NULL,
  threshold_id     NUMBER   NOT NULL,
  aqi_value        NUMBER(3) NOT NULL,
  created_at       DATE DEFAULT SYSDATE NOT NULL,
  status           VARCHAR2(15) DEFAULT 'OPEN' NOT NULL,
  acknowledged_by  NUMBER,
  acknowledged_at  DATE,
  closed_by        NUMBER,
  closed_at        DATE,
  action_note      VARCHAR2(500),
  CONSTRAINT pk_alerts PRIMARY KEY (alert_id),
  CONSTRAINT uq_alerts UNIQUE (district_id, reading_id, threshold_id),
  CONSTRAINT fk_alerts_district FOREIGN KEY (district_id) REFERENCES districts (district_id),
  CONSTRAINT fk_alerts_reading FOREIGN KEY (reading_id) REFERENCES air_readings (reading_id),
  CONSTRAINT fk_alerts_threshold FOREIGN KEY (threshold_id) REFERENCES thresholds (threshold_id),
  CONSTRAINT fk_alerts_ack_by FOREIGN KEY (acknowledged_by) REFERENCES app_users (user_id),
  CONSTRAINT fk_alerts_closed_by FOREIGN KEY (closed_by) REFERENCES app_users (user_id),
  CONSTRAINT ck_alerts_status CHECK (status IN ('OPEN','ACKNOWLEDGED','CLOSED')),
  CONSTRAINT ck_alerts_close CHECK (
    status <> 'CLOSED'
    OR (closed_by IS NOT NULL AND closed_at IS NOT NULL AND action_note IS NOT NULL))
);

CREATE TABLE health_advisories (
  advisory_id   NUMBER GENERATED ALWAYS AS IDENTITY,
  district_id   NUMBER        NOT NULL,
  category_id   NUMBER        NOT NULL,
  issued_by     NUMBER        NOT NULL,
  message       VARCHAR2(500) NOT NULL,
  starts_at     DATE          NOT NULL,
  expires_at    DATE          NOT NULL,
  status        VARCHAR2(10)  DEFAULT 'ACTIVE' NOT NULL,
  created_at    DATE DEFAULT SYSDATE NOT NULL,
  CONSTRAINT pk_health_advisories PRIMARY KEY (advisory_id),
  CONSTRAINT fk_adv_district FOREIGN KEY (district_id) REFERENCES districts (district_id),
  CONSTRAINT fk_adv_category FOREIGN KEY (category_id) REFERENCES aqi_categories (category_id),
  CONSTRAINT fk_adv_issued_by FOREIGN KEY (issued_by) REFERENCES app_users (user_id),
  CONSTRAINT ck_adv_status CHECK (status IN ('ACTIVE','EXPIRED','CANCELLED')),
  CONSTRAINT ck_adv_period CHECK (
    expires_at >= starts_at + 1/24 AND expires_at <= starts_at + 3)
);

-- ---------- Loading, prediction and history ----------
CREATE TABLE load_batches (
  batch_id       NUMBER GENERATED ALWAYS AS IDENTITY,
  file_name      VARCHAR2(200) NOT NULL,
  started_at     DATE DEFAULT SYSDATE NOT NULL,
  finished_at    DATE,
  rows_read      NUMBER DEFAULT 0 NOT NULL,
  rows_loaded    NUMBER DEFAULT 0 NOT NULL,
  rows_rejected  NUMBER DEFAULT 0 NOT NULL,
  loaded_by      NUMBER,
  status         VARCHAR2(10) DEFAULT 'RUNNING' NOT NULL,
  CONSTRAINT pk_load_batches PRIMARY KEY (batch_id),
  CONSTRAINT fk_batches_user FOREIGN KEY (loaded_by) REFERENCES app_users (user_id),
  CONSTRAINT ck_batches_status CHECK (status IN ('RUNNING','DONE','FAILED')),
  CONSTRAINT ck_batches_counts CHECK (rows_loaded + rows_rejected <= rows_read),
  CONSTRAINT ck_batches_finish CHECK (finished_at IS NULL OR finished_at >= started_at)
);

CREATE TABLE rejected_readings (
  reject_id       NUMBER GENERATED ALWAYS AS IDENTITY,
  batch_id        NUMBER NOT NULL,
  raw_location_id VARCHAR2(20),
  raw_time        VARCHAR2(30),
  raw_pm10        VARCHAR2(30),
  raw_pm2_5       VARCHAR2(30),
  raw_co          VARCHAR2(30),
  raw_no2         VARCHAR2(30),
  raw_so2         VARCHAR2(30),
  raw_o3          VARCHAR2(30),
  raw_dust        VARCHAR2(30),
  raw_uv_index    VARCHAR2(30),
  raw_us_aqi      VARCHAR2(30),
  reject_reason   VARCHAR2(300) NOT NULL,
  rejected_at     DATE DEFAULT SYSDATE NOT NULL,
  CONSTRAINT pk_rejected_readings PRIMARY KEY (reject_id),
  CONSTRAINT fk_rejected_batch FOREIGN KEY (batch_id) REFERENCES load_batches (batch_id)
);

CREATE TABLE predictions (
  prediction_id   NUMBER GENERATED ALWAYS AS IDENTITY,
  grid_area_id    NUMBER       NOT NULL,
  predicted_for   DATE         NOT NULL,
  method_name     VARCHAR2(30) NOT NULL,
  predicted_pm2_5 NUMBER(7,2)  NOT NULL,
  actual_pm2_5    NUMBER(7,2),
  created_at      DATE DEFAULT SYSDATE NOT NULL,
  CONSTRAINT pk_predictions PRIMARY KEY (prediction_id),
  CONSTRAINT uq_predictions UNIQUE (grid_area_id, predicted_for, method_name),
  CONSTRAINT fk_predictions_grid FOREIGN KEY (grid_area_id) REFERENCES grid_areas (grid_area_id),
  CONSTRAINT ck_predictions_value CHECK (predicted_pm2_5 >= 0)
);

CREATE TABLE audit_log (
  audit_id     NUMBER GENERATED ALWAYS AS IDENTITY,
  table_name   VARCHAR2(30)  NOT NULL,
  record_id    NUMBER,
  action       VARCHAR2(10)  NOT NULL,
  details      VARCHAR2(1000),
  old_value    VARCHAR2(1000),
  new_value    VARCHAR2(1000),
  app_user_id  NUMBER,
  db_user      VARCHAR2(30)  DEFAULT USER NOT NULL,
  changed_at   TIMESTAMP     DEFAULT SYSTIMESTAMP NOT NULL,
  CONSTRAINT pk_audit_log PRIMARY KEY (audit_id),
  CONSTRAINT ck_audit_action CHECK (action IN ('INSERT','UPDATE','DELETE'))
);

CREATE TABLE notifications (
  notification_id  NUMBER GENERATED ALWAYS AS IDENTITY,
  user_id          NUMBER        NOT NULL,
  alert_id         NUMBER        NOT NULL,
  message          VARCHAR2(400) NOT NULL,
  created_at       DATE DEFAULT SYSDATE NOT NULL,
  is_read          CHAR(1) DEFAULT 'N' NOT NULL,
  CONSTRAINT pk_notifications PRIMARY KEY (notification_id),
  CONSTRAINT uq_notifications UNIQUE (user_id, alert_id),
  CONSTRAINT fk_notif_user  FOREIGN KEY (user_id)  REFERENCES app_users (user_id),
  CONSTRAINT fk_notif_alert FOREIGN KEY (alert_id) REFERENCES alerts (alert_id),
  CONSTRAINT ck_notif_read CHECK (is_read IN ('Y','N'))
);