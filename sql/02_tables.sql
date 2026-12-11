-- =====================================================================
-- 02_tables.sql : core tables (10) + extra tables (5), with all constraints
-- =====================================================================


-- Reset: drop the project tables only (children first), ignoring "table does not exist"


begin
  for t in (select column_value as n from table(sys.odcivarchar2list(
      'ALERTS','WITHDRAWAL_FORECAST','RISK_FLAGS','AUDIT_LOG','APP_USERS','ROLES','SCORES',
      'ENROLLMENTS','STUDENTS','ASSESSMENTS','COURSE_PRESENTATIONS','COURSES',
      'REJECTED_ROWS','LOAD_REPORT','RISK_SETTINGS','NAME_POOL'))) loop
    begin
      execute immediate 'drop table ' || t.n || ' cascade constraints purge';
    exception when others then
      if sqlcode != -942 then raise; end if;
    end;
  end loop;
end;
/


-- core tables

-- 1. courses

create table courses (
    course_code varchar2(3) not null,
    constraint pk_courses primary key (course_code)
);

-- 2. course presentations: one run of a course

create table COURSE_PRESENTATIONS (
    course_pres_id number generated always as identity,
    course_code varchar2(3) not null,
    presentation_code varchar2(5) not null,
    length_days number(4) not null,
    constraint pk_course_presentations primary key (course_pres_id),
    constraint fk_cp_course foreign key (course_code) references courses (course_code),
    constraint uq_cp_code unique (course_code, presentation_code),
    constraint ck_cp_length check (length_days > 0) 
);

create table assessments (
    assessment_id number(10) not null,
    course_pres_id number not null,
    assessment_type varchar2(4) not null,
    due_day number(4),
    weight number(5, 2) not null,
    constraint pk_assessments primary key (assessment_id),
    constraint fk_asm_cp foreign key (course_pres_id) references course_presentations (course_pres_id),
    constraint ck_asm_type   check (assessment_type in ('TMA','CMA','Exam')),
    constraint ck_asm_weight check (weight between 0 and 100)
);


create table students (
    student_id number (10) not null,
    gender char(1) not null,
    region varchar2(50) not null,
    highest_education varchar2(50) not null,
    imd_band varchar2(10), 
    disability char(1) not null,
    full_name varchar2(80),
    CONSTRAINT pk_students PRIMARY KEY (student_id),
    CONSTRAINT ck_stu_gender     CHECK (gender IN ('M','F')),
    CONSTRAINT ck_stu_disability CHECK (disability IN ('Y','N'))
);


CREATE TABLE enrollments (
  enrolment_id      NUMBER GENERATED ALWAYS AS IDENTITY,
  student_id        NUMBER(10) NOT NULL,
  course_pres_id    NUMBER     NOT NULL,
  age_band          VARCHAR2(10) NOT NULL,  
  age_estimate      NUMBER(3),  
  num_prev_attempts NUMBER(2)  DEFAULT 0 NOT NULL,
  studied_credits   NUMBER(4)  NOT NULL,
  final_result      VARCHAR2(12) NOT NULL,
  reg_day           NUMBER(4),
  unreg_day         NUMBER(4), 
  result_mismatch   CHAR(1) DEFAULT 'N' NOT NULL, 
  CONSTRAINT pk_enrollments PRIMARY KEY (enrolment_id),
  CONSTRAINT fk_enr_student FOREIGN KEY (student_id)     REFERENCES students (student_id),
  CONSTRAINT fk_enr_cp      FOREIGN KEY (course_pres_id) REFERENCES course_presentations (course_pres_id),
  CONSTRAINT uq_enr_student_cp UNIQUE (student_id, course_pres_id),
  CONSTRAINT ck_enr_age_band  CHECK (age_band IN ('0-35','35-55','55<=')),
  CONSTRAINT ck_enr_attempts  CHECK (num_prev_attempts >= 0),
  CONSTRAINT ck_enr_credits   CHECK (studied_credits > 0),
  CONSTRAINT ck_enr_result    CHECK (final_result IN ('Pass','Fail','Withdrawn','Distinction')),
  CONSTRAINT ck_enr_mismatch  CHECK (result_mismatch IN ('Y','N')),
  CONSTRAINT ck_enr_days      CHECK (unreg_day IS NULL OR reg_day IS NULL OR unreg_day >= reg_day)
);

-- 6.scores: a student score on an assessment
-- (the rule "student is enrolled in the assessment's presentation") is enforced in PLSQL
CREATE TABLE scores (
  score_id       NUMBER GENERATED ALWAYS AS IDENTITY,
  assessment_id  NUMBER(10) NOT NULL,
  student_id     NUMBER(10) NOT NULL,
  submitted_day  NUMBER(4)  NOT NULL,
  is_banked      NUMBER(1)  DEFAULT 0 NOT NULL,
  score          NUMBER(5,2) NOT NULL,
  CONSTRAINT pk_scores PRIMARY KEY (score_id),
  CONSTRAINT fk_sco_assessment FOREIGN KEY (assessment_id) REFERENCES assessments (assessment_id),
  CONSTRAINT fk_sco_student    FOREIGN KEY (student_id)    REFERENCES students (student_id),
  CONSTRAINT uq_sco_asm_student UNIQUE (assessment_id, student_id),
  CONSTRAINT ck_sco_score  CHECK (score BETWEEN 0 AND 100),
  CONSTRAINT ck_sco_banked CHECK (is_banked IN (0,1))
);

-- 7. roles: Admin, Teacher, Student
CREATE TABLE roles (
  role_id   NUMBER GENERATED ALWAYS AS IDENTITY,
  role_name VARCHAR2(30) NOT NULL,
  CONSTRAINT pk_roles PRIMARY KEY (role_id),
  CONSTRAINT uq_roles_name UNIQUE (role_name)
);

-- 8. APP_USERS

CREATE TABLE app_users (
  user_id       NUMBER GENERATED ALWAYS AS IDENTITY,
  username      VARCHAR2(50) NOT NULL,
  password_salt VARCHAR2(32) NOT NULL,
  password_hash VARCHAR2(64) NOT NULL,
  role_id       NUMBER NOT NULL,
  student_id    NUMBER(10),                  -- only for student accounts
  is_active     NUMBER(1) DEFAULT 1 NOT NULL,
  created_at    TIMESTAMP DEFAULT SYSTIMESTAMP NOT NULL,
  CONSTRAINT pk_app_users PRIMARY KEY (user_id),
  CONSTRAINT uq_app_users_name UNIQUE (username),
  CONSTRAINT fk_usr_role    FOREIGN KEY (role_id)    REFERENCES roles (role_id),
  CONSTRAINT fk_usr_student FOREIGN KEY (student_id) REFERENCES students (student_id),
  CONSTRAINT ck_usr_active CHECK (is_active IN (0,1))
);

-- 9. audit_logs
CREATE TABLE audit_log (
  log_id      NUMBER GENERATED ALWAYS AS IDENTITY,
  user_id     NUMBER,                        -- NULL for system actions such as the load
  action_type VARCHAR2(20) NOT NULL,
  table_name  VARCHAR2(30) NOT NULL,
  record_id   VARCHAR2(50),
  old_value   VARCHAR2(4000),
  new_value   VARCHAR2(4000),
  details     VARCHAR2(500),
  logged_at   TIMESTAMP DEFAULT SYSTIMESTAMP NOT NULL,
  CONSTRAINT pk_audit_log PRIMARY KEY (log_id),
  CONSTRAINT fk_log_user FOREIGN KEY (user_id) REFERENCES app_users (user_id),
  CONSTRAINT ck_log_action CHECK (action_type IN
    ('INSERT','UPDATE','DELETE','LOAD','FLAG','DENIED','USER_CHANGE','AI_QUERY'))
);

-- 10. risk_flags: current risk level oof each enrollment

create table risk_flags (
    flag_id number generated always as identity,
    enrolment_id NUMBER NOT NULL,
    avg_score    NUMBER(5,2),
    late_count   NUMBER(4) NOT NULL,
    risk_level   VARCHAR2(6) NOT NULL,
    flagged_at   TIMESTAMP DEFAULT SYSTIMESTAMP NOT NULL,
    CONSTRAINT pk_risk_flags PRIMARY KEY (flag_id),
    CONSTRAINT fk_rf_enrolment FOREIGN KEY (enrolment_id) REFERENCES enrollments (enrolment_id),
    CONSTRAINT uq_rf_enrolment UNIQUE (enrolment_id),
    CONSTRAINT ck_rf_level CHECK (risk_level IN ('LOW','MEDIUM','HIGH'))
);

-- extra tables

-- Bad rows from the cleaning step, with the reason (points back to a staging row)
CREATE TABLE rejected_rows (
  reject_id    NUMBER GENERATED ALWAYS AS IDENTITY,
  source_table VARCHAR2(30)  NOT NULL,
  stg_row_id   NUMBER        NOT NULL,
  reason       VARCHAR2(200) NOT NULL,
  raw_data     VARCHAR2(1000),
  rejected_at  TIMESTAMP DEFAULT SYSTIMESTAMP NOT NULL,
  CONSTRAINT pk_rejected_rows PRIMARY KEY (reject_id)
);

-- One summary row per table per load run
CREATE TABLE load_report (
  report_id     NUMBER GENERATED ALWAYS AS IDENTITY,
  run_at        TIMESTAMP DEFAULT SYSTIMESTAMP NOT NULL,
  table_name    VARCHAR2(30) NOT NULL,
  rows_read     NUMBER NOT NULL,
  rows_loaded   NUMBER NOT NULL,
  rows_rejected NUMBER NOT NULL,
  rows_flagged  NUMBER DEFAULT 0 NOT NULL,
  CONSTRAINT pk_load_report PRIMARY KEY (report_id)
);

-- The LOW / MEDIUM / HIGH limits in one place
CREATE TABLE risk_settings (
  setting_name  VARCHAR2(30) NOT NULL,
  setting_value NUMBER NOT NULL,
  description   VARCHAR2(200),
  CONSTRAINT pk_risk_settings PRIMARY KEY (setting_name)
);

-- Weekly withdrawals per presentation, with the two forecasts
CREATE TABLE withdrawal_forecast (
  course_pres_id      NUMBER NOT NULL,
  week_no             NUMBER(3) NOT NULL,
  actual_withdrawals  NUMBER,
  forecast_moving_avg NUMBER(8,2),
  forecast_trend      NUMBER(8,2),
  CONSTRAINT pk_withdrawal_forecast PRIMARY KEY (course_pres_id, week_no),
  CONSTRAINT fk_wf_cp FOREIGN KEY (course_pres_id) REFERENCES course_presentations (course_pres_id)
);

-- Name lists used to generate synthetic student names
CREATE TABLE name_pool (
  name_type  VARCHAR2(10) NOT NULL,
  pos_no     NUMBER(4)    NOT NULL,
  name_value VARCHAR2(30) NOT NULL,
  CONSTRAINT pk_name_pool PRIMARY KEY (name_type, pos_no),
  CONSTRAINT ck_np_type CHECK (name_type IN ('MALE','FEMALE','MIDDLE','LAST'))
);

-- ---------------------------------------------------------------------
-- Indexes on foreign keys not already covered by a unique constraint
-- ---------------------------------------------------------------------
CREATE INDEX ix_asm_cp      ON assessments (course_pres_id);
CREATE INDEX ix_enr_cp      ON enrollments (course_pres_id);
CREATE INDEX ix_sco_student ON scores (student_id);
CREATE INDEX ix_usr_role    ON app_users (role_id);
CREATE INDEX ix_usr_student ON app_users (student_id);
CREATE INDEX ix_log_user    ON audit_log (user_id);

-- ---------------------------------------------------------------------
-- Verify
-- ---------------------------------------------------------------------
-- Expect 15 tables (10 core + 5 extra)
SELECT COUNT(*) AS project_tables FROM user_tables
WHERE table_name NOT LIKE 'STG\_%' ESCAPE '\' AND table_name NOT LIKE 'EXT\_%' ESCAPE '\';

-- Expect 11 foreign keys
SELECT COUNT(*) AS foreign_keys FROM user_constraints WHERE constraint_type = 'R';

-- Expect: C (checks) 27, P 15, R 11, U 7 -- roughly; mainly check nothing is missing
SELECT constraint_type, COUNT(*) AS n FROM user_constraints
WHERE table_name NOT LIKE 'STG\_%' ESCAPE '\' AND table_name NOT LIKE 'EXT\_%' ESCAPE '\'
  AND constraint_type IN ('P','R','U','C')
GROUP BY constraint_type ORDER BY 1;