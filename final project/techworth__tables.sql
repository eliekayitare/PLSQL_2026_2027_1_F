-- =====================================================================
-- TechWorth | Combined Setup Script: Core Survey & System Tables (13 tables)

-- =====================================================================
-- =====================================================================
-- PART 1: CORE SURVEY TABLES (1 to 6)
-- =====================================================================

-- 1) COUNTRY ------------------------------------------------------------
-- One row per country. "region" lets us group countries (for example
-- 'East Africa') because Rwanda alone has too few respondents.
CREATE TABLE country (
    country_id    NUMBER GENERATED ALWAYS AS IDENTITY,
    country_name  VARCHAR2(100) NOT NULL,
    region        VARCHAR2(50),
    CONSTRAINT pk_country      PRIMARY KEY (country_id),
    CONSTRAINT uq_country_name UNIQUE (country_name)
);

-- 2) JOB_ROLE -----------------------------------------------------------
CREATE TABLE job_role (
    role_id    NUMBER GENERATED ALWAYS AS IDENTITY,
    role_name  VARCHAR2(150) NOT NULL,
    CONSTRAINT pk_job_role      PRIMARY KEY (role_id),
    CONSTRAINT uq_job_role_name UNIQUE (role_name)
);

-- 3) EDUCATION_LEVEL ----------------------------------------------------
CREATE TABLE education_level (
    education_id    NUMBER GENERATED ALWAYS AS IDENTITY,
    education_name  VARCHAR2(150) NOT NULL,
    CONSTRAINT pk_education_level PRIMARY KEY (education_id),
    CONSTRAINT uq_education_name  UNIQUE (education_name)
);

-- 4) SKILL --------------------------------------------------------------
-- One row per skill. The same name may exist in two categories, so the
-- unique rule is on (name + category) together.
CREATE TABLE skill (
    skill_id    NUMBER GENERATED ALWAYS AS IDENTITY,
    skill_name  VARCHAR2(150) NOT NULL,
    category    VARCHAR2(20)  NOT NULL,
    CONSTRAINT pk_skill          PRIMARY KEY (skill_id),
    CONSTRAINT uq_skill_name_cat UNIQUE (skill_name, category),
    CONSTRAINT ck_skill_category CHECK (category IN
        ('LANGUAGE','DATABASE','PLATFORM','WEBFRAMEWORK','AI_MODEL'))
);

-- 5) RESPONDENT ---------------------------------------------------------
-- One CLEAN survey answer. Only rows that pass the cleaning rules get here.
-- source_response_id is the ResponseId from the survey file. We also keep
-- survey_year because each year's file restarts its ids at 1.
-- exp_band and pay_band are empty for now: a trigger will fill them later.
CREATE TABLE respondent (
    respondent_id       NUMBER GENERATED ALWAYS AS IDENTITY,
    source_response_id  NUMBER        NOT NULL,
    survey_year         NUMBER(4)     NOT NULL,
    country_id          NUMBER        NOT NULL,
    role_id             NUMBER        NOT NULL,
    education_id        NUMBER,
    years_experience    NUMBER(4,1),
    years_coding        NUMBER(4,1),
    employment_status   VARCHAR2(200),
    yearly_pay_usd      NUMBER(12,2)  NOT NULL,
    exp_band            VARCHAR2(20),
    pay_band            VARCHAR2(20),
    CONSTRAINT pk_respondent        PRIMARY KEY (respondent_id),
    CONSTRAINT uq_respondent_source UNIQUE (survey_year, source_response_id),
    CONSTRAINT fk_resp_country      FOREIGN KEY (country_id)   REFERENCES country (country_id),
    CONSTRAINT fk_resp_role         FOREIGN KEY (role_id)      REFERENCES job_role (role_id),
    CONSTRAINT fk_resp_education    FOREIGN KEY (education_id) REFERENCES education_level (education_id),
    CONSTRAINT ck_resp_year         CHECK (survey_year BETWEEN 2020 AND 2030),
    CONSTRAINT ck_resp_pay_positive CHECK (yearly_pay_usd > 0),
    CONSTRAINT ck_resp_exp          CHECK (years_experience >= 0),
    CONSTRAINT ck_resp_coding       CHECK (years_coding >= 0)
);

-- 6) RESPONDENT_SKILL ---------------------------------------------------
-- The "split" of the semicolon list: one row per respondent per skill.
-- Primary key = both columns, so the same skill cannot be linked twice.
CREATE TABLE respondent_skill (
    respondent_id  NUMBER NOT NULL,
    skill_id       NUMBER NOT NULL,
    CONSTRAINT pk_respondent_skill PRIMARY KEY (respondent_id, skill_id),
    CONSTRAINT fk_rs_respondent    FOREIGN KEY (respondent_id)
        REFERENCES respondent (respondent_id) ON DELETE CASCADE,
    CONSTRAINT fk_rs_skill         FOREIGN KEY (skill_id)
        REFERENCES skill (skill_id)
);

-- =====================================================================
-- PART 2: SYSTEM & AUDIT TABLES (7 to 13)
-- =====================================================================

-- 7) ROLES --------------------------------------------------------------
-- The four system roles from the proposal.
CREATE TABLE roles (
    role_id     NUMBER GENERATED ALWAYS AS IDENTITY,
    role_name   VARCHAR2(30)  NOT NULL,
    description VARCHAR2(200),
    CONSTRAINT pk_roles      PRIMARY KEY (role_id),
    CONSTRAINT uq_roles_name UNIQUE (role_name)
);

-- 8) ROLE_PERMISSIONS ---------------------------------------------------
-- Which action each role may do (for example ADVISOR + SAVE_REPORT).
-- The access check reads this table, so a refusal can say:
-- "Role JOB_SEEKER cannot RUN_LOAD".
CREATE TABLE role_permissions (
    role_id      NUMBER       NOT NULL,
    action_name  VARCHAR2(50) NOT NULL,
    CONSTRAINT pk_role_permissions PRIMARY KEY (role_id, action_name),
    CONSTRAINT fk_rp_role          FOREIGN KEY (role_id) REFERENCES roles (role_id)
);

-- 9) APP_USERS ----------------------------------------------------------
-- People who use TechWorth. status ACTIVE / INACTIVE: an INACTIVE user
-- cannot do any action (checked in PL/SQL).
CREATE TABLE app_users (
    user_id     NUMBER GENERATED ALWAYS AS IDENTITY,
    username    VARCHAR2(50)  NOT NULL,
    full_name   VARCHAR2(100) NOT NULL,
    role_id     NUMBER        NOT NULL,
    status      VARCHAR2(10)  DEFAULT 'ACTIVE' NOT NULL,
    created_at  TIMESTAMP     DEFAULT SYSTIMESTAMP NOT NULL,
    CONSTRAINT pk_app_users      PRIMARY KEY (user_id),
    CONSTRAINT uq_app_username   UNIQUE (username),
    CONSTRAINT fk_user_role      FOREIGN KEY (role_id) REFERENCES roles (role_id),
    CONSTRAINT ck_user_status    CHECK (status IN ('ACTIVE','INACTIVE'))
);

-- 10) LOAD_RUNS ---------------------------------------------------------
-- One row each time the data load runs ("Load run 14 started...").
-- Holds the totals shown in the load report.
CREATE TABLE load_runs (
    load_run_id    NUMBER GENERATED ALWAYS AS IDENTITY,
    survey_year    NUMBER(4)    NOT NULL,
    started_by     NUMBER       NOT NULL,
    started_at     TIMESTAMP    DEFAULT SYSTIMESTAMP NOT NULL,
    finished_at    TIMESTAMP,
    rows_read      NUMBER,
    rows_loaded    NUMBER,
    rows_rejected  NUMBER,
    CONSTRAINT pk_load_runs  PRIMARY KEY (load_run_id),
    CONSTRAINT fk_lr_user    FOREIGN KEY (started_by) REFERENCES app_users (user_id)
);

-- 11) REJECTED_RECORDS --------------------------------------------------
-- Bad rows are NEVER deleted: we keep the raw values and the reason.
-- The reason list is decided after we profile the data, so no CHECK yet.
CREATE TABLE rejected_records (
    reject_id           NUMBER GENERATED ALWAYS AS IDENTITY,
    load_run_id         NUMBER        NOT NULL,
    source_response_id  VARCHAR2(30),
    reason_code         VARCHAR2(40)  NOT NULL,
    raw_country         VARCHAR2(200),
    raw_role            VARCHAR2(500),
    raw_experience      VARCHAR2(50),
    raw_pay             VARCHAR2(50),
    rejected_at         TIMESTAMP     DEFAULT SYSTIMESTAMP NOT NULL,
    CONSTRAINT pk_rejected_records PRIMARY KEY (reject_id),
    CONSTRAINT fk_rej_load_run     FOREIGN KEY (load_run_id) REFERENCES load_runs (load_run_id)
);

-- 12) AUDIT_LOG ---------------------------------------------------------
-- History: who changed what and when. changed_by is the APPLICATION user
-- (not only the database user). No foreign keys on purpose: history must
-- stay even if the user or record is later deleted.
CREATE TABLE audit_log (
    audit_id    NUMBER GENERATED ALWAYS AS IDENTITY,
    changed_at  TIMESTAMP      DEFAULT SYSTIMESTAMP NOT NULL,
    changed_by  VARCHAR2(100)  NOT NULL,
    db_user     VARCHAR2(100)  DEFAULT USER NOT NULL,
    action      VARCHAR2(30)   NOT NULL,
    table_name  VARCHAR2(50)   NOT NULL,
    record_id   VARCHAR2(50),
    old_value   VARCHAR2(4000),
    new_value   VARCHAR2(4000),
    CONSTRAINT pk_audit_log PRIMARY KEY (audit_id)
);

-- 13) ERROR_LOG ---------------------------------------------------------
-- Every error our procedures raise, with who and when.
-- user_id has no foreign key so that logging an error can never fail.
CREATE TABLE error_log (
    error_id        NUMBER GENERATED ALWAYS AS IDENTITY,
    logged_at       TIMESTAMP      DEFAULT SYSTIMESTAMP NOT NULL,
    user_id         NUMBER,
    procedure_name  VARCHAR2(100),
    error_code      NUMBER,
    error_message   VARCHAR2(4000),
    CONSTRAINT pk_error_log PRIMARY KEY (error_id)
);

-- =====================================================================
-- INDEXES
-- =====================================================================
CREATE INDEX ix_resp_country ON respondent (country_id);
CREATE INDEX ix_resp_role    ON respondent (role_id);
CREATE INDEX ix_rs_skill     ON respondent_skill (skill_id);
CREATE INDEX ix_user_role    ON app_users (role_id);
CREATE INDEX ix_rej_run      ON rejected_records (load_run_id);
CREATE INDEX ix_audit_table  ON audit_log (table_name, changed_at);

-- =====================================================================
-- INITIAL SEED DATA
-- =====================================================================
-- Starting data: the four roles and one admin so the first load can run.
INSERT INTO roles (role_name, description) VALUES ('JOB_SEEKER', 'Student or job seeker: read-only');
INSERT INTO roles (role_name, description) VALUES ('ADVISOR',    'Career advisor or university: reads and saves reports');
INSERT INTO roles (role_name, description) VALUES ('EMPLOYER',   'Employer or recruiter: checks offers');
INSERT INTO roles (role_name, description) VALUES ('ADMIN',      'Database owner: loads data, changes data, reviews logs');

INSERT INTO app_users (username, full_name, role_id)
VALUES ('admin_user', 'TechWorth Admin', (SELECT role_id FROM roles WHERE role_name = 'ADMIN'));

COMMIT;

-- ---------------------------------------------------------------------
-- Verification query:
-- SELECT u.username, u.status, r.role_name
--   FROM app_users u JOIN roles r ON r.role_id = u.role_id;
--
-- To start over (children first, then parents):
-- DROP TABLE error_log;
-- DROP TABLE audit_log;
-- DROP TABLE rejected_records;
-- DROP TABLE load_runs;
-- DROP TABLE app_users;
-- DROP TABLE role_permissions;
-- DROP TABLE roles;
-- DROP TABLE respondent_skill;
-- DROP TABLE respondent;
-- DROP TABLE skill;
-- DROP TABLE education_level;
-- DROP TABLE job_role;
-- DROP TABLE country;
-- ---------------------------------------------------------------------
