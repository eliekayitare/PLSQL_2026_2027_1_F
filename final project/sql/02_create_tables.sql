---------------------------------------------------------------
-- USERS AND ROLES
---------------------------------------------------------------
CREATE TABLE roles (
  role_id      NUMBER(2)     CONSTRAINT pk_roles PRIMARY KEY,
  role_name    VARCHAR2(30)  NOT NULL CONSTRAINT uq_roles_name UNIQUE,
  description  VARCHAR2(200)
);

CREATE TABLE app_users (
  user_id     NUMBER GENERATED ALWAYS AS IDENTITY CONSTRAINT pk_app_users PRIMARY KEY,
  username    VARCHAR2(50)  NOT NULL CONSTRAINT uq_app_users_username UNIQUE,
  full_name   VARCHAR2(100) NOT NULL,
  role_id     NUMBER(2)     NOT NULL CONSTRAINT fk_users_role REFERENCES roles(role_id),
  is_active   CHAR(1)       DEFAULT 'Y' NOT NULL,
  created_at  TIMESTAMP     DEFAULT SYSTIMESTAMP NOT NULL,
  CONSTRAINT ck_users_active   CHECK (is_active IN ('Y','N')),
  CONSTRAINT ck_users_username CHECK (username = UPPER(username))
);

---------------------------------------------------------------
-- WILDLIFE REFERENCE DATA
---------------------------------------------------------------
CREATE TABLE species (
  species_id        NUMBER GENERATED ALWAYS AS IDENTITY CONSTRAINT pk_species PRIMARY KEY,
  gbif_species_key  VARCHAR2(30)     CONSTRAINT uq_species_gbifkey UNIQUE,
  scientific_name   VARCHAR2(400)  NOT NULL,
  name_normalized   VARCHAR2(400)  NOT NULL CONSTRAINT uq_species_normname UNIQUE,
  kingdom           VARCHAR2(100),
  phylum            VARCHAR2(100),
  class_name        VARCHAR2(100),
  order_name        VARCHAR2(100),
  family            VARCHAR2(100),
  genus             VARCHAR2(100),
  taxon_rank        VARCHAR2(30)
);

CREATE TABLE iucn_categories (
  category_code  VARCHAR2(2)   CONSTRAINT pk_iucn_cat PRIMARY KEY,
  category_name  VARCHAR2(60)  NOT NULL,
  is_protected   CHAR(1)       DEFAULT 'N' NOT NULL,
  CONSTRAINT ck_iucn_protected CHECK (is_protected IN ('Y','N'))
);

CREATE TABLE protected_species (
  protected_id     NUMBER GENERATED ALWAYS AS IDENTITY CONSTRAINT pk_protected PRIMARY KEY,
  species_id       NUMBER      NOT NULL CONSTRAINT uq_protected_species UNIQUE
                               CONSTRAINT fk_prot_species REFERENCES species(species_id),
  category_code    VARCHAR2(2) NOT NULL CONSTRAINT fk_prot_category REFERENCES iucn_categories(category_code),
  assessment_year  NUMBER(4),
  source_note      VARCHAR2(200) DEFAULT 'IUCN Red List' NOT NULL,
  is_active        CHAR(1)     DEFAULT 'Y' NOT NULL,
  CONSTRAINT ck_prot_active CHECK (is_active IN ('Y','N'))
);

CREATE TABLE datasets (
  dataset_id    NUMBER GENERATED ALWAYS AS IDENTITY CONSTRAINT pk_datasets PRIMARY KEY,
  dataset_key   VARCHAR2(36)  NOT NULL CONSTRAINT uq_datasets_key UNIQUE,
  dataset_name  VARCHAR2(300)
);

CREATE TABLE observers (
  observer_id    NUMBER GENERATED ALWAYS AS IDENTITY CONSTRAINT pk_observers PRIMARY KEY,
  observer_name  VARCHAR2(500) NOT NULL CONSTRAINT uq_observers_name UNIQUE
);

CREATE TABLE areas (
  area_id       NUMBER GENERATED ALWAYS AS IDENTITY CONSTRAINT pk_areas PRIMARY KEY,
  area_name     VARCHAR2(200) NOT NULL CONSTRAINT uq_areas_name UNIQUE,
  country_code  CHAR(2)       DEFAULT 'RW' NOT NULL
);

---------------------------------------------------------------
-- RULES CONFIGURATION
---------------------------------------------------------------
CREATE TABLE rule_parameters (
  param_name   VARCHAR2(40)  CONSTRAINT pk_rule_params PRIMARY KEY,
  param_value  VARCHAR2(100) NOT NULL,
  description  VARCHAR2(200)
);

CREATE TABLE rejection_rules (
  rule_code         VARCHAR2(30)  CONSTRAINT pk_rejection_rules PRIMARY KEY,
  rule_description  VARCHAR2(200) NOT NULL
);

---------------------------------------------------------------
-- CORE DATA
---------------------------------------------------------------
CREATE TABLE load_batches (
  batch_id       NUMBER GENERATED ALWAYS AS IDENTITY CONSTRAINT pk_load_batches PRIMARY KEY,
  started_at     TIMESTAMP DEFAULT SYSTIMESTAMP NOT NULL,
  finished_at    TIMESTAMP,
  rows_read      NUMBER DEFAULT 0 NOT NULL,
  rows_loaded    NUMBER DEFAULT 0 NOT NULL,
  rows_rejected  NUMBER DEFAULT 0 NOT NULL,
  run_by         VARCHAR2(50)
);

CREATE TABLE sightings (
  sighting_id      NUMBER GENERATED ALWAYS AS IDENTITY CONSTRAINT pk_sightings PRIMARY KEY,
  gbif_id          NUMBER(15)   NOT NULL CONSTRAINT uq_sightings_gbifid UNIQUE,
  species_id       NUMBER       NOT NULL CONSTRAINT fk_sight_species  REFERENCES species(species_id),
  observer_id      NUMBER       NOT NULL CONSTRAINT fk_sight_observer REFERENCES observers(observer_id),
  dataset_id       NUMBER       NOT NULL CONSTRAINT fk_sight_dataset  REFERENCES datasets(dataset_id),
  area_id          NUMBER                CONSTRAINT fk_sight_area     REFERENCES areas(area_id),
  batch_id         NUMBER                CONSTRAINT fk_sight_batch    REFERENCES load_batches(batch_id),
  event_date       DATE         NOT NULL,
  latitude         NUMBER(9,6)  NOT NULL,
  longitude        NUMBER(9,6)  NOT NULL,
  coord_uncertainty_m  NUMBER,
  individual_count     NUMBER(8),
  basis_of_record  VARCHAR2(50),
  created_at       TIMESTAMP DEFAULT SYSTIMESTAMP NOT NULL,
  CONSTRAINT ck_sight_lat   CHECK (latitude  BETWEEN -90  AND 90),
  CONSTRAINT ck_sight_lon   CHECK (longitude BETWEEN -180 AND 180),
  CONSTRAINT ck_sight_count CHECK (individual_count IS NULL OR individual_count > 0),
  -- Business rule 3: same species + location + date + observer is a duplicate
  CONSTRAINT uq_sighting_dup UNIQUE (species_id, latitude, longitude, event_date, observer_id)
);

CREATE TABLE rejection_log (
  reject_id        NUMBER GENERATED ALWAYS AS IDENTITY CONSTRAINT pk_rejection_log PRIMARY KEY,
  batch_id         NUMBER        CONSTRAINT fk_rej_batch REFERENCES load_batches(batch_id),
  rule_code        VARCHAR2(30)  NOT NULL CONSTRAINT fk_rej_rule REFERENCES rejection_rules(rule_code),
  gbif_id          VARCHAR2(30),
  raw_species      VARCHAR2(400),
  raw_event_date   VARCHAR2(50),
  raw_latitude     VARCHAR2(50),
  raw_longitude    VARCHAR2(50),
  reject_reason    VARCHAR2(500) NOT NULL,
  rejected_at      TIMESTAMP DEFAULT SYSTIMESTAMP NOT NULL
);

---------------------------------------------------------------
-- ALERTS
---------------------------------------------------------------
CREATE TABLE alerts (
  alert_id       NUMBER GENERATED ALWAYS AS IDENTITY CONSTRAINT pk_alerts PRIMARY KEY,
  sighting_id    NUMBER NOT NULL CONSTRAINT uq_alert_sighting UNIQUE
                        CONSTRAINT fk_alert_sighting REFERENCES sightings(sighting_id),
  protected_id   NUMBER NOT NULL CONSTRAINT fk_alert_protected REFERENCES protected_species(protected_id),
  area_id        NUMBER          CONSTRAINT fk_alert_area REFERENCES areas(area_id),
  alert_status   VARCHAR2(10) DEFAULT 'OPEN' NOT NULL,
  created_at     TIMESTAMP DEFAULT SYSTIMESTAMP NOT NULL,
  resolved_by    NUMBER CONSTRAINT fk_alert_resolver REFERENCES app_users(user_id),
  resolved_at    TIMESTAMP,
  CONSTRAINT ck_alert_status CHECK (alert_status IN ('OPEN','CONFIRMED','DISMISSED')),
  CONSTRAINT ck_alert_resolved CHECK (
    (alert_status = 'OPEN' AND resolved_by IS NULL AND resolved_at IS NULL)
 OR (alert_status <> 'OPEN' AND resolved_by IS NOT NULL AND resolved_at IS NOT NULL))
);

CREATE TABLE alert_actions (
  action_id    NUMBER GENERATED ALWAYS AS IDENTITY CONSTRAINT pk_alert_actions PRIMARY KEY,
  alert_id     NUMBER NOT NULL CONSTRAINT fk_act_alert REFERENCES alerts(alert_id),
  action_by    NUMBER NOT NULL CONSTRAINT fk_act_user  REFERENCES app_users(user_id),
  action_text  VARCHAR2(1000) NOT NULL,
  action_at    TIMESTAMP DEFAULT SYSTIMESTAMP NOT NULL
);

CREATE TABLE notifications (
  notification_id  NUMBER GENERATED ALWAYS AS IDENTITY CONSTRAINT pk_notifications PRIMARY KEY,
  alert_id         NUMBER NOT NULL CONSTRAINT fk_notif_alert REFERENCES alerts(alert_id),
  user_id          NUMBER NOT NULL CONSTRAINT fk_notif_user  REFERENCES app_users(user_id),
  message          VARCHAR2(500) NOT NULL,
  is_read          CHAR(1) DEFAULT 'N' NOT NULL,
  created_at       TIMESTAMP DEFAULT SYSTIMESTAMP NOT NULL,
  CONSTRAINT ck_notif_read CHECK (is_read IN ('Y','N'))
);

---------------------------------------------------------------
-- HISTORY / AUDIT TRAIL
---------------------------------------------------------------
CREATE TABLE audit_log (
  audit_id    NUMBER GENERATED ALWAYS AS IDENTITY CONSTRAINT pk_audit_log PRIMARY KEY,
  table_name  VARCHAR2(50)  NOT NULL,
  record_id   VARCHAR2(50),
  action      VARCHAR2(10)  NOT NULL,
  old_value   VARCHAR2(4000),
  new_value   VARCHAR2(4000),
  changed_by  VARCHAR2(100) DEFAULT SYS_CONTEXT('USERENV','SESSION_USER') NOT NULL,
  changed_at  TIMESTAMP     DEFAULT SYSTIMESTAMP NOT NULL,
  CONSTRAINT ck_audit_action CHECK (action IN ('INSERT','UPDATE','DELETE'))
);

---------------------------------------------------------------
-- INDEXES on foreign keys and filter columns (speed up charts and joins)
---------------------------------------------------------------
CREATE INDEX ix_sight_species ON sightings(species_id);
CREATE INDEX ix_sight_area    ON sightings(area_id);
CREATE INDEX ix_sight_date    ON sightings(event_date);
CREATE INDEX ix_sight_batch   ON sightings(batch_id);
CREATE INDEX ix_alert_status  ON alerts(alert_status);
CREATE INDEX ix_alert_area    ON alerts(area_id);
CREATE INDEX ix_rej_rule      ON rejection_log(rule_code);
CREATE INDEX ix_audit_table   ON audit_log(table_name, changed_at);
