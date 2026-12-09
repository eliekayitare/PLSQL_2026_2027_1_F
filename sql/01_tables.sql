-- 01_tables.sql  |  Rwanda Land Parcel Registration and Dispute Tracker
-- Student: Mbabazi Keza Fidelis, 20251SEN178, Group F
-- Codes of LAND_USE, ACQUISITION_TYPE, DISPUTE_TYPE are the same codes used in the survey (s2q5, s2q9, s2q32).

---------------------------------------------------------------
-- 0. UNITS OF AREA (survey: hectares and square meters)
---------------------------------------------------------------
CREATE TABLE unit (
  unit_id    NUMBER GENERATED ALWAYS AS IDENTITY,
  unit_name  VARCHAR2(30) NOT NULL,
  to_sqm     NUMBER NOT NULL,
  CONSTRAINT pk_unit PRIMARY KEY (unit_id),
  CONSTRAINT uq_unit_name UNIQUE (unit_name),
  CONSTRAINT ck_unit_to_sqm CHECK (to_sqm > 0)
);

---------------------------------------------------------------
-- 1. ROLES, PERMISSIONS, USERS
---------------------------------------------------------------
CREATE TABLE role (
  role_id    NUMBER GENERATED ALWAYS AS IDENTITY,
  role_name  VARCHAR2(30) NOT NULL,
  CONSTRAINT pk_role PRIMARY KEY (role_id),
  CONSTRAINT uq_role_name UNIQUE (role_name)
);

CREATE TABLE role_permission (
  role_id      NUMBER NOT NULL,
  action_name  VARCHAR2(30) NOT NULL,
  CONSTRAINT pk_role_permission PRIMARY KEY (role_id, action_name),
  CONSTRAINT fk_roleperm_role FOREIGN KEY (role_id) REFERENCES role (role_id)
);

CREATE TABLE app_user (
  user_id    NUMBER GENERATED ALWAYS AS IDENTITY,
  username   VARCHAR2(30) NOT NULL,
  full_name  VARCHAR2(80) NOT NULL,
  role_id    NUMBER NOT NULL,
  is_active  CHAR(1) DEFAULT 'Y' NOT NULL,
  CONSTRAINT pk_app_user PRIMARY KEY (user_id),
  CONSTRAINT uq_app_user_username UNIQUE (username),
  CONSTRAINT fk_app_user_role FOREIGN KEY (role_id) REFERENCES role (role_id),
  CONSTRAINT ck_app_user_active CHECK (is_active IN ('Y','N'))
);

---------------------------------------------------------------
-- 2. LOOKUP TABLES
---------------------------------------------------------------
-- survey codes: id0 province, id2 district, id3 sector, id4 cell, id5 village
CREATE TABLE location (
  location_id    NUMBER GENERATED ALWAYS AS IDENTITY,
  province_code  NUMBER NOT NULL,
  district_code  NUMBER NOT NULL,
  sector_code    NUMBER NOT NULL,
  cell_code      NUMBER NOT NULL,
  village_code   NUMBER NOT NULL,
  CONSTRAINT pk_location PRIMARY KEY (location_id),
  CONSTRAINT uq_location_codes UNIQUE (province_code, district_code, sector_code, cell_code, village_code)
);

CREATE TABLE land_use (
  land_use_id  NUMBER NOT NULL,
  land_use_name VARCHAR2(40) NOT NULL,
  CONSTRAINT pk_land_use PRIMARY KEY (land_use_id),
  CONSTRAINT uq_land_use_name UNIQUE (land_use_name)
);

CREATE TABLE acquisition_type (
  acquisition_type_id    NUMBER NOT NULL,
  acquisition_type_name  VARCHAR2(60) NOT NULL,
  CONSTRAINT pk_acquisition_type PRIMARY KEY (acquisition_type_id),
  CONSTRAINT uq_acquisition_type_name UNIQUE (acquisition_type_name)
);

CREATE TABLE dispute_type (
  dispute_type_id    NUMBER NOT NULL,
  dispute_type_name  VARCHAR2(40) NOT NULL,
  CONSTRAINT pk_dispute_type PRIMARY KEY (dispute_type_id),
  CONSTRAINT uq_dispute_type_name UNIQUE (dispute_type_name)
);

---------------------------------------------------------------
-- 3. CORE TABLES: HOUSEHOLD (the owner), PARCEL, DISPUTE
---------------------------------------------------------------
CREATE TABLE household (
  household_id      NUMBER GENERATED ALWAYS AS IDENTITY,
  location_id       NUMBER NOT NULL,
  household_serial  NUMBER NOT NULL,          -- survey id6
  CONSTRAINT pk_household PRIMARY KEY (household_id),
  CONSTRAINT uq_household UNIQUE (location_id, household_serial),
  CONSTRAINT fk_household_location FOREIGN KEY (location_id) REFERENCES location (location_id)
);

CREATE TABLE parcel (
  parcel_id            NUMBER GENERATED ALWAYS AS IDENTITY,
  household_id         NUMBER NOT NULL,
  parcel_no            NUMBER NOT NULL,       -- survey snp / s2n
  land_use_id          NUMBER NOT NULL,
  acquisition_type_id  NUMBER,
  unit_id              NUMBER NOT NULL,
  area_value           NUMBER(14,2) NOT NULL, -- area as written in the survey
  area_sqm             NUMBER(14,2) NOT NULL, -- area converted to square meters
  is_registered        CHAR(1) DEFAULT 'N' NOT NULL,
  status               VARCHAR2(12) DEFAULT 'ACTIVE' NOT NULL,
  created_at           DATE DEFAULT SYSDATE NOT NULL,
  CONSTRAINT pk_parcel PRIMARY KEY (parcel_id),
  CONSTRAINT uq_parcel_household_no UNIQUE (household_id, parcel_no),
  CONSTRAINT fk_parcel_household FOREIGN KEY (household_id) REFERENCES household (household_id),
  CONSTRAINT fk_parcel_land_use FOREIGN KEY (land_use_id) REFERENCES land_use (land_use_id),
  CONSTRAINT fk_parcel_acquisition FOREIGN KEY (acquisition_type_id) REFERENCES acquisition_type (acquisition_type_id),
  CONSTRAINT fk_parcel_unit FOREIGN KEY (unit_id) REFERENCES unit (unit_id),
  CONSTRAINT ck_parcel_area_value CHECK (area_value > 0),
  CONSTRAINT ck_parcel_area_sqm CHECK (area_sqm > 0),
  CONSTRAINT ck_parcel_registered CHECK (is_registered IN ('Y','N')),
  CONSTRAINT ck_parcel_status CHECK (status IN ('ACTIVE','INACTIVE'))
);

CREATE TABLE dispute (
  dispute_id       NUMBER GENERATED ALWAYS AS IDENTITY,
  parcel_id        NUMBER NOT NULL,           -- a dispute must belong to an existing parcel
  dispute_type_id  NUMBER,
  opened_by        NUMBER,                    -- NULL for disputes imported from the survey
  source           VARCHAR2(10) DEFAULT 'SYSTEM' NOT NULL,
  status           VARCHAR2(10) DEFAULT 'OPEN' NOT NULL,
  opened_date      DATE,                      -- survey has no dispute dates
  resolution_date  DATE,
  notes            VARCHAR2(200),
  CONSTRAINT pk_dispute PRIMARY KEY (dispute_id),
  CONSTRAINT fk_dispute_parcel FOREIGN KEY (parcel_id) REFERENCES parcel (parcel_id),
  CONSTRAINT fk_dispute_type FOREIGN KEY (dispute_type_id) REFERENCES dispute_type (dispute_type_id),
  CONSTRAINT fk_dispute_user FOREIGN KEY (opened_by) REFERENCES app_user (user_id),
  CONSTRAINT ck_dispute_source CHECK (source IN ('SURVEY','SYSTEM')),
  CONSTRAINT ck_dispute_status CHECK (status IN ('OPEN','CLOSED')),
  -- rule 6: a closed dispute created in the system needs a resolution date
  CONSTRAINT ck_dispute_closed_date CHECK (NOT (source = 'SYSTEM' AND status = 'CLOSED' AND resolution_date IS NULL))
);

---------------------------------------------------------------
-- 4. LOAD CONTROL AND AUDIT
---------------------------------------------------------------
CREATE TABLE load_run (
  load_run_id    NUMBER GENERATED ALWAYS AS IDENTITY,
  source_file    VARCHAR2(60) NOT NULL,
  started_at     DATE DEFAULT SYSDATE NOT NULL,
  rows_read      NUMBER DEFAULT 0 NOT NULL,
  rows_loaded    NUMBER DEFAULT 0 NOT NULL,
  rows_rejected  NUMBER DEFAULT 0 NOT NULL,
  CONSTRAINT pk_load_run PRIMARY KEY (load_run_id)
);

CREATE TABLE load_reject (
  reject_id    NUMBER GENERATED ALWAYS AS IDENTITY,
  load_run_id  NUMBER NOT NULL,
  source_row   NUMBER,
  reason       VARCHAR2(200) NOT NULL,
  raw_data     VARCHAR2(1000),
  CONSTRAINT pk_load_reject PRIMARY KEY (reject_id),
  CONSTRAINT fk_reject_run FOREIGN KEY (load_run_id) REFERENCES load_run (load_run_id)
);

CREATE TABLE audit_log (
  audit_id    NUMBER GENERATED ALWAYS AS IDENTITY,
  changed_by  VARCHAR2(60),
  action      VARCHAR2(10) NOT NULL,
  table_name  VARCHAR2(30) NOT NULL,
  record_id   NUMBER,
  old_value   VARCHAR2(500),
  new_value   VARCHAR2(500),
  changed_at  TIMESTAMP DEFAULT SYSTIMESTAMP NOT NULL,
  CONSTRAINT pk_land_audit_log PRIMARY KEY (audit_id),
  CONSTRAINT ck_land_audit_action CHECK (action IN ('INSERT','UPDATE','DELETE'))
);

---------------------------------------------------------------
-- 5. PHASE B TABLES: REGISTRATION, TRANSFER, ALERT, PARCEL_RISK
---------------------------------------------------------------
CREATE TABLE registration (
  registration_id    NUMBER GENERATED ALWAYS AS IDENTITY,
  parcel_id          NUMBER NOT NULL,
  household_id       NUMBER NOT NULL,
  registered_by      NUMBER NOT NULL,
  registered_date    DATE DEFAULT SYSDATE NOT NULL,
  status             VARCHAR2(10) DEFAULT 'ACTIVE' NOT NULL,
  CONSTRAINT pk_registration PRIMARY KEY (registration_id),
  CONSTRAINT fk_reg_parcel FOREIGN KEY (parcel_id) REFERENCES parcel (parcel_id),
  CONSTRAINT fk_reg_household FOREIGN KEY (household_id) REFERENCES household (household_id),
  CONSTRAINT fk_reg_user FOREIGN KEY (registered_by) REFERENCES app_user (user_id),
  CONSTRAINT ck_reg_status CHECK (status IN ('ACTIVE','CANCELLED'))
);
-- rule 3: only one ACTIVE registration per parcel
CREATE UNIQUE INDEX uq_one_active_registration
  ON registration (CASE WHEN status = 'ACTIVE' THEN parcel_id END);

CREATE TABLE transfer (
  transfer_id     NUMBER GENERATED ALWAYS AS IDENTITY,
  parcel_id       NUMBER NOT NULL,
  from_household  NUMBER NOT NULL,
  to_household    NUMBER NOT NULL,
  transferred_by  NUMBER NOT NULL,
  transfer_date   DATE DEFAULT SYSDATE NOT NULL,
  CONSTRAINT pk_transfer PRIMARY KEY (transfer_id),
  CONSTRAINT fk_transfer_parcel FOREIGN KEY (parcel_id) REFERENCES parcel (parcel_id),
  CONSTRAINT fk_transfer_from FOREIGN KEY (from_household) REFERENCES household (household_id),
  CONSTRAINT fk_transfer_to FOREIGN KEY (to_household) REFERENCES household (household_id),
  CONSTRAINT fk_transfer_user FOREIGN KEY (transferred_by) REFERENCES app_user (user_id),
  CONSTRAINT ck_transfer_diff CHECK (from_household <> to_household)
);

CREATE TABLE alert (
  alert_id     NUMBER GENERATED ALWAYS AS IDENTITY,
  parcel_id    NUMBER,
  location_id  NUMBER,
  alert_type   VARCHAR2(30) NOT NULL,
  message      VARCHAR2(300) NOT NULL,
  created_at   DATE DEFAULT SYSDATE NOT NULL,
  CONSTRAINT pk_alert PRIMARY KEY (alert_id),
  CONSTRAINT fk_alert_parcel FOREIGN KEY (parcel_id) REFERENCES parcel (parcel_id),
  CONSTRAINT fk_alert_location FOREIGN KEY (location_id) REFERENCES location (location_id)
);

CREATE TABLE parcel_risk (
  parcel_id   NUMBER NOT NULL,
  method      VARCHAR2(30) NOT NULL,
  risk_score  NUMBER(5,4) NOT NULL,
  scored_at   DATE DEFAULT SYSDATE NOT NULL,
  CONSTRAINT pk_parcel_risk PRIMARY KEY (parcel_id, method),
  CONSTRAINT fk_risk_parcel FOREIGN KEY (parcel_id) REFERENCES parcel (parcel_id),
  CONSTRAINT ck_risk_score CHECK (risk_score BETWEEN 0 AND 1)
);

---------------------------------------------------------------
-- 6. REFERENCE DATA (codes copied from the survey labels)
---------------------------------------------------------------
INSERT INTO unit (unit_name, to_sqm) VALUES ('Hectare', 10000);
INSERT INTO unit (unit_name, to_sqm) VALUES ('Square meter', 1);

INSERT INTO role (role_name) VALUES ('Land Officer');
INSERT INTO role (role_name) VALUES ('Landowner');
INSERT INTO role (role_name) VALUES ('Administrator');

INSERT INTO role_permission SELECT role_id, 'REGISTER_PARCEL' FROM role WHERE role_name = 'Land Officer';
INSERT INTO role_permission SELECT role_id, 'TRANSFER_PARCEL' FROM role WHERE role_name = 'Land Officer';
INSERT INTO role_permission SELECT role_id, 'OPEN_DISPUTE'    FROM role WHERE role_name = 'Land Officer';
INSERT INTO role_permission SELECT role_id, 'CLOSE_DISPUTE'   FROM role WHERE role_name = 'Land Officer';
INSERT INTO role_permission SELECT role_id, 'VIEW_PARCEL'     FROM role WHERE role_name = 'Land Officer';
INSERT INTO role_permission SELECT role_id, 'VIEW_PARCEL'     FROM role WHERE role_name = 'Landowner';
INSERT INTO role_permission SELECT role_id, 'VIEW_PARCEL'     FROM role WHERE role_name = 'Administrator';
INSERT INTO role_permission SELECT role_id, 'MANAGE_USERS'    FROM role WHERE role_name = 'Administrator';

INSERT INTO app_user (username, full_name, role_id, is_active)
  SELECT 'officer1', 'Land Officer One', role_id, 'Y' FROM role WHERE role_name = 'Land Officer';
INSERT INTO app_user (username, full_name, role_id, is_active)
  SELECT 'officer_off', 'Inactive Land Officer', role_id, 'N' FROM role WHERE role_name = 'Land Officer';
INSERT INTO app_user (username, full_name, role_id, is_active)
  SELECT 'owner1', 'Landowner One', role_id, 'Y' FROM role WHERE role_name = 'Landowner';
INSERT INTO app_user (username, full_name, role_id, is_active)
  SELECT 'admin1', 'Administrator One', role_id, 'Y' FROM role WHERE role_name = 'Administrator';

INSERT INTO land_use VALUES (1, 'Residential plot');
INSERT INTO land_use VALUES (2, 'Annual crop');
INSERT INTO land_use VALUES (3, 'Permanent crop');
INSERT INTO land_use VALUES (4, 'Non agricultural land');
INSERT INTO land_use VALUES (5, 'Fallow (uncultivated)');
INSERT INTO land_use VALUES (6, 'Other');

INSERT INTO acquisition_type VALUES (1, 'Purchased');
INSERT INTO acquisition_type VALUES (2, 'Inheritance');
INSERT INTO acquisition_type VALUES (3, 'Government allocation');
INSERT INTO acquisition_type VALUES (4, 'Land sharing');
INSERT INTO acquisition_type VALUES (5, 'Land exchange');
INSERT INTO acquisition_type VALUES (6, 'Gift');
INSERT INTO acquisition_type VALUES (7, 'Adjudication of the LTR program');
INSERT INTO acquisition_type VALUES (8, 'Rented in');
INSERT INTO acquisition_type VALUES (9, 'Other');

INSERT INTO dispute_type VALUES (1, 'Boundary');
INSERT INTO dispute_type VALUES (2, 'Ownership - inheritance');
INSERT INTO dispute_type VALUES (3, 'Ownership - land sharing');
INSERT INTO dispute_type VALUES (4, 'Ownership - sales related');
INSERT INTO dispute_type VALUES (5, 'Ownership - other');
INSERT INTO dispute_type VALUES (6, 'Land taking');
INSERT INTO dispute_type VALUES (7, 'Rental related');
INSERT INTO dispute_type VALUES (8, 'Other');

COMMIT;

---------------------------------------------------------------
-- 7. CHECK: should list the 18 project tables and these counts: 3, 8, 4, 6, 9, 8, 2
---------------------------------------------------------------
SELECT table_name FROM user_tables ORDER BY table_name;
SELECT 'ROLE' t, COUNT(*) n FROM role UNION ALL
SELECT 'ROLE_PERMISSION', COUNT(*) FROM role_permission UNION ALL
SELECT 'APP_USER', COUNT(*) FROM app_user UNION ALL
SELECT 'LAND_USE', COUNT(*) FROM land_use UNION ALL
SELECT 'ACQUISITION_TYPE', COUNT(*) FROM acquisition_type UNION ALL
SELECT 'DISPUTE_TYPE', COUNT(*) FROM dispute_type UNION ALL
SELECT 'UNIT', COUNT(*) FROM unit;
