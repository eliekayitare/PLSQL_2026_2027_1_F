-- ============================================================================
-- INSY 8311: Database Development with PL/SQL - Final Project
-- Project: Rwanda Farm Rainfall Risk Advisor
-- Author: IRADUKUNDA Diane (20251SEN123) - Group F
-- File: 01_schema_ddl.sql
-- Purpose: Creates core tables, staging/rejection tables, audit trail,
--          sequences, constraints, and indexes.
-- ============================================================================

-- 1. ROLES TABLE
CREATE TABLE roles (
    role_id     NUMBER PRIMARY KEY,
    role_name   VARCHAR2(30) NOT NULL UNIQUE
                CHECK (role_name IN ('ADMIN', 'EXTENSION_OFFICER', 'FARMER')),
    description VARCHAR2(200)
);

CREATE SEQUENCE seq_role_id START WITH 1 INCREMENT BY 1;

-- 2. DISTRICTS TABLE (Maps to WFP/HDX PCODE RW11 - RW57)
CREATE TABLE districts (
    district_id     NUMBER PRIMARY KEY,
    district_pcode  VARCHAR2(10) NOT NULL UNIQUE,
    district_name   VARCHAR2(50) NOT NULL UNIQUE,
    province_pcode  VARCHAR2(10) NOT NULL,
    province_name   VARCHAR2(50) NOT NULL
);

CREATE SEQUENCE seq_district_id START WITH 101 INCREMENT BY 1;

-- 3. USERS TABLE (Supports Rule 1: Active status & Rule 2: Farmer district binding)
CREATE TABLE users (
    user_id       NUMBER PRIMARY KEY,
    full_name     VARCHAR2(100) NOT NULL,
    phone_number  VARCHAR2(20),
    email         VARCHAR2(100) UNIQUE,
    role_id       NUMBER NOT NULL REFERENCES roles(role_id),
    district_id   NUMBER REFERENCES districts(district_id),
    is_active     CHAR(1) DEFAULT 'Y' NOT NULL CHECK (is_active IN ('Y', 'N')),
    has_smartphone CHAR(1) DEFAULT 'N' NOT NULL CHECK (has_smartphone IN ('Y', 'N')),
    created_at    TIMESTAMP DEFAULT CURRENT_TIMESTAMP NOT NULL
);

CREATE SEQUENCE seq_user_id START WITH 1001 INCREMENT BY 1;

-- 4. OFFICER_DISTRICTS TABLE (Supports Rule 3 & Presentation Feedback #1/#2:
--    Maps Extension Officers to the specific districts they monitor and advise)
CREATE TABLE officer_districts (
    assignment_id NUMBER PRIMARY KEY,
    officer_id    NUMBER NOT NULL REFERENCES users(user_id),
    district_id   NUMBER NOT NULL REFERENCES districts(district_id),
    assigned_date DATE DEFAULT SYSDATE NOT NULL,
    is_primary    CHAR(1) DEFAULT 'Y' CHECK (is_primary IN ('Y', 'N')),
    CONSTRAINT uq_officer_district UNIQUE (officer_id, district_id)
);

CREATE SEQUENCE seq_assignment_id START WITH 1 INCREMENT BY 1;

-- 5. THRESHOLDS TABLE (Presentation Feedback #3: Admin-configured alert rules,
--    distinct from meteorological weather prediction)
CREATE TABLE thresholds (
    threshold_id          NUMBER PRIMARY KEY,
    parameter_name        VARCHAR2(50) NOT NULL UNIQUE,
    drought_anomaly_pct   NUMBER(6,2) DEFAULT 75.00 NOT NULL, -- e.g., rfq <= 75% of normal
    consecutive_periods_n NUMBER(2)   DEFAULT 3 NOT NULL,     -- e.g., N = 3 consecutive dekads
    heavy_rain_mm         NUMBER(7,2) DEFAULT 85.00 NOT NULL, -- e.g., rfh >= 85 mm in one dekad
    heavy_rain_anomaly_pct NUMBER(6,2) DEFAULT 175.00 NOT NULL,
    updated_by            NUMBER REFERENCES users(user_id),
    updated_at            TIMESTAMP DEFAULT CURRENT_TIMESTAMP NOT NULL
);

CREATE SEQUENCE seq_threshold_id START WITH 1 INCREMENT BY 1;

-- 6. RAINFALL_RECORDS TABLE (Core historical dekadal dataset from HDX/WFP CSV)
CREATE TABLE rainfall_records (
    record_id        NUMBER PRIMARY KEY,
    district_id      NUMBER NOT NULL REFERENCES districts(district_id),
    adm_id           NUMBER,
    period_date      DATE NOT NULL,
    record_year      NUMBER(4) NOT NULL,
    record_month     NUMBER(2) NOT NULL CHECK (record_month BETWEEN 1 AND 12),
    dekad_in_month   NUMBER(1) NOT NULL CHECK (dekad_in_month IN (1, 2, 3)),
    dekad_of_year    NUMBER(2) NOT NULL CHECK (dekad_of_year BETWEEN 1 AND 36),
    rainfall_mm      NUMBER(8,3) NOT NULL CHECK (rainfall_mm >= 0),
    long_term_avg_mm NUMBER(8,3) NOT NULL CHECK (long_term_avg_mm >= 0),
    anomaly_pct      NUMBER(8,3) NOT NULL,
    r1h_mm           NUMBER(8,3),
    r3h_mm           NUMBER(8,3),
    data_version     VARCHAR2(15) DEFAULT 'final',
    loaded_at        TIMESTAMP DEFAULT CURRENT_TIMESTAMP NOT NULL,
    CONSTRAINT uq_district_period UNIQUE (district_id, period_date)
);

CREATE SEQUENCE seq_rainfall_id START WITH 1 INCREMENT BY 1;
CREATE INDEX idx_rainfall_dist_date ON rainfall_records(district_id, period_date);
CREATE INDEX idx_rainfall_year_dekad ON rainfall_records(record_year, dekad_of_year);

-- 7. VEGETATION_READINGS TABLE (NDVI dekadal vegetation health per district)
CREATE TABLE vegetation_readings (
    veg_id        NUMBER PRIMARY KEY,
    district_id   NUMBER NOT NULL REFERENCES districts(district_id),
    period_date   DATE NOT NULL,
    ndvi_value    NUMBER(5,4) CHECK (ndvi_value BETWEEN -1 AND 1),
    ndvi_avg      NUMBER(5,4),
    ndvi_anomaly  NUMBER(6,2),
    CONSTRAINT uq_veg_dist_period UNIQUE (district_id, period_date)
);

CREATE SEQUENCE seq_veg_id START WITH 1 INCREMENT BY 1;

-- 8. ALERTS TABLE (Generated automatically via PL/SQL trigger on RAINFALL_RECORDS)
CREATE TABLE alerts (
    alert_id          NUMBER PRIMARY KEY,
    district_id       NUMBER NOT NULL REFERENCES districts(district_id),
    record_id         NUMBER REFERENCES rainfall_records(record_id),
    period_date       DATE NOT NULL,
    alert_type        VARCHAR2(20) NOT NULL
                      CHECK (alert_type IN ('DROUGHT', 'FLOOD_RISK')),
    severity          VARCHAR2(15) DEFAULT 'HIGH'
                      CHECK (severity IN ('MODERATE', 'HIGH', 'CRITICAL')),
    trigger_metric    NUMBER(8,3) NOT NULL,
    threshold_used    NUMBER(8,3) NOT NULL,
    consecutive_count NUMBER(2) DEFAULT 1,
    alert_message     VARCHAR2(400) NOT NULL,
    status            VARCHAR2(20) DEFAULT 'OPEN'
                      CHECK (status IN ('OPEN', 'ACKNOWLEDGED', 'ADVISORY_ISSUED', 'CLOSED')),
    created_at        TIMESTAMP DEFAULT CURRENT_TIMESTAMP NOT NULL
);

CREATE SEQUENCE seq_alert_id START WITH 1 INCREMENT BY 1;
CREATE INDEX idx_alerts_district_status ON alerts(district_id, status);

-- 9. ADVISORIES TABLE (Presentation Feedback #1/#2 & Rule 3: Extension officers
--    translate technical alerts into farmer advice and outreach channels)
CREATE TABLE advisories (
    advisory_id               NUMBER PRIMARY KEY,
    alert_id                  NUMBER REFERENCES alerts(alert_id),
    district_id               NUMBER NOT NULL REFERENCES districts(district_id),
    officer_id                NUMBER NOT NULL REFERENCES users(user_id),
    advisory_title            VARCHAR2(150) NOT NULL,
    recommended_action        VARCHAR2(1000) NOT NULL,
    dissemination_channel     VARCHAR2(30) DEFAULT 'COOPERATIVE_MEETING' NOT NULL
                              CHECK (dissemination_channel IN (
                                  'IN_APP',
                                  'COOPERATIVE_MEETING',
                                  'COMMUNITY_MEETING',
                                  'RADIO_ANNOUNCEMENT',
                                  'SMS_BROADCAST_QUEUE'
                              )),
    estimated_farmers_reached NUMBER(6) DEFAULT 0 CHECK (estimated_farmers_reached >= 0),
    published_at              TIMESTAMP DEFAULT CURRENT_TIMESTAMP NOT NULL
);

CREATE SEQUENCE seq_advisory_id START WITH 1 INCREMENT BY 1;

-- 10. FARMER_QUESTIONS TABLE (Supports "Ask Your System" plain-language Q&A)
CREATE TABLE farmer_questions (
    question_id    NUMBER PRIMARY KEY,
    user_id        NUMBER NOT NULL REFERENCES users(user_id),
    district_id    NUMBER NOT NULL REFERENCES districts(district_id),
    question_text  VARCHAR2(500) NOT NULL,
    system_answer  VARCHAR2(1500),
    asked_at       TIMESTAMP DEFAULT CURRENT_TIMESTAMP NOT NULL
);

CREATE SEQUENCE seq_question_id START WITH 1 INCREMENT BY 1;

-- 11. STG_RAINFALL_IMPORT & REJECTED_RAINFALL_ROWS (Supports Rule 6:
--     Stages raw CSV rows and logs invalid/duplicate records with reason)
CREATE TABLE stg_rainfall_import (
    stg_id       NUMBER PRIMARY KEY,
    date_str     VARCHAR2(20),
    adm_level    NUMBER,
    adm_id       NUMBER,
    pcode        VARCHAR2(20),
    n_pixels     NUMBER,
    rfh          NUMBER,
    rfh_avg      NUMBER,
    r1h          NUMBER,
    r1h_avg      NUMBER,
    r3h          NUMBER,
    r3h_avg      NUMBER,
    rfq          NUMBER,
    r1q          NUMBER,
    r3q          NUMBER,
    version_str  VARCHAR2(20)
);

CREATE SEQUENCE seq_stg_id START WITH 1 INCREMENT BY 1;

CREATE TABLE rejected_rainfall_rows (
    reject_id        NUMBER PRIMARY KEY,
    stg_id           NUMBER,
    raw_pcode        VARCHAR2(20),
    raw_date         VARCHAR2(20),
    raw_adm_level    NUMBER,
    raw_rainfall_mm  NUMBER,
    rejection_reason VARCHAR2(300) NOT NULL,
    rejected_at      TIMESTAMP DEFAULT CURRENT_TIMESTAMP NOT NULL
);

CREATE SEQUENCE seq_reject_id START WITH 1 INCREMENT BY 1;

-- 12. AUDIT_LOG TABLE (Supports Rule 7: Immutable history of changes to
--     thresholds, advisories, and user status)
CREATE TABLE audit_log (
    audit_id      NUMBER PRIMARY KEY,
    table_name    VARCHAR2(50) NOT NULL,
    record_pk     VARCHAR2(50) NOT NULL,
    action_type   VARCHAR2(15) NOT NULL CHECK (action_type IN ('INSERT', 'UPDATE', 'DELETE')),
    column_changed VARCHAR2(50),
    old_value     VARCHAR2(500),
    new_value     VARCHAR2(500),
    changed_by    VARCHAR2(100) DEFAULT USER NOT NULL,
    changed_at    TIMESTAMP DEFAULT CURRENT_TIMESTAMP NOT NULL
);

CREATE SEQUENCE seq_audit_id START WITH 1 INCREMENT BY 1;