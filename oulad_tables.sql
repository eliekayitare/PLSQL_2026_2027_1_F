-- =====================================================================
-- ARMS - tables for the real dataset (OULAD, Open University, 2013-2014)
-- ---------------------------------------------------------------------
-- Run order:
--   1. createTable.sql
--   2. InsertTable.sql
--   3. security.sql
--   4. instructorStudentRecords.sql
--   5. businessRules.sql
--   6. auditTriggers.sql
--   7. oulad_tables.sql              <- this script
--   8. dataset\load_staging.ps1      (CSV files -> STG_ tables)
--   9. pkg_load.sql, then EXEC pkg_load.run_load(p_user_id => 1);
--  10. verify_load.sql
--  11. analyticsViews.sql
--  12. predictionModels.sql
--  13. webSupport.sql            (pkg_web, for the website)
--  14. aiReader_user.sql          (as SYSTEM: creates AI_READER)
--  15. aiReader_grants.sql
--  16. charts\make_charts.ps1     (optional: redraws the charts)
--  17. demo_businessRules.sql
--  18. demo_auditTriggers.sql
--  19. demo_aiReader.sql          (as AI_READER)
--  20. demo_liveRuleChange.sql
--  21. website\setup_website.ps1, then website\run_website.ps1
-- =====================================================================

-- ---------------------------------------------------------------------
-- 1. STAGING tables: raw CSV text, every column VARCHAR2.
--    Nothing is checked here; pkg_load validates each row.
-- ---------------------------------------------------------------------
CREATE TABLE stg_courses (
    code_module                 VARCHAR2(10),
    code_presentation           VARCHAR2(10),
    module_presentation_length  VARCHAR2(10)
);

CREATE TABLE stg_assessments (
    code_module        VARCHAR2(10),
    code_presentation  VARCHAR2(10),
    id_assessment      VARCHAR2(20),
    assessment_type    VARCHAR2(10),
    assess_date        VARCHAR2(10),
    weight             VARCHAR2(10)
);

CREATE TABLE stg_student_info (
    code_module           VARCHAR2(10),
    code_presentation     VARCHAR2(10),
    id_student            VARCHAR2(20),
    gender                VARCHAR2(5),
    region                VARCHAR2(60),
    highest_education     VARCHAR2(60),
    imd_band              VARCHAR2(20),
    age_band              VARCHAR2(20),
    num_of_prev_attempts  VARCHAR2(10),
    studied_credits       VARCHAR2(10),
    disability            VARCHAR2(5),
    final_result          VARCHAR2(20)
);

CREATE TABLE stg_registration (
    code_module          VARCHAR2(10),
    code_presentation    VARCHAR2(10),
    id_student           VARCHAR2(20),
    date_registration    VARCHAR2(10),
    date_unregistration  VARCHAR2(10)
);

CREATE TABLE stg_student_assessment (
    id_assessment   VARCHAR2(20),
    id_student      VARCHAR2(20),
    date_submitted  VARCHAR2(10),
    is_banked       VARCHAR2(5),
    score           VARCHAR2(10)
);

-- ---------------------------------------------------------------------
-- 2. New permanent tables
-- ---------------------------------------------------------------------
-- Student background from the dataset (one row per student)
CREATE TABLE Student_Profiles (
    student_id         INT
                       CONSTRAINT pk_student_profiles PRIMARY KEY
                       CONSTRAINT fk_profile_student REFERENCES Students(student_id),
    gender             VARCHAR2(1)  CONSTRAINT ck_profile_gender CHECK (gender IN ('M', 'F')),
    region             VARCHAR2(60),
    highest_education  VARCHAR2(60),
    imd_band           VARCHAR2(20),   -- deprivation band of home area; NULL when unknown
    age_band           VARCHAR2(20),
    disability         VARCHAR2(1)  CONSTRAINT ck_profile_disability CHECK (disability IN ('Y', 'N'))
);

-- Extra enrollment facts from the dataset
ALTER TABLE Enrollments ADD (
    final_result         VARCHAR2(20)
                         CONSTRAINT ck_enroll_result
                         CHECK (final_result IN ('Distinction', 'Pass', 'Fail', 'Withdrawn')),
    unregistration_date  DATE,          -- date the student withdrew, if they did
    prev_attempts        NUMBER(3),     -- earlier attempts at this course
    studied_credits      NUMBER(4)      -- total credits the student was taking that term
);

-- Assessments of each course offering (TMA = tutor-marked, CMA = computer-marked)
CREATE TABLE Assessments (
    assessment_id    INT          CONSTRAINT pk_assessments PRIMARY KEY,
    course_id        INT NOT NULL CONSTRAINT fk_assess_course REFERENCES Courses(course_id),
    term_name        VARCHAR2(20) NOT NULL CONSTRAINT fk_assess_term REFERENCES Terms(term_name),
    assessment_type  VARCHAR2(10) NOT NULL
                     CONSTRAINT ck_assess_type CHECK (assessment_type IN ('TMA', 'CMA', 'Exam')),
    due_day          NUMBER(4),   -- days after the term start; NULL when not set
    weight           NUMBER(5,2) NOT NULL CONSTRAINT ck_assess_weight CHECK (weight BETWEEN 0 AND 100)
);

-- Every score a student got on an assessment
CREATE TABLE Assessment_Results (
    assessment_id  INT NOT NULL CONSTRAINT fk_result_assessment REFERENCES Assessments(assessment_id),
    student_id     INT NOT NULL CONSTRAINT fk_result_student REFERENCES Students(student_id),
    submitted_day  NUMBER(4),     -- days after the term start
    is_banked      NUMBER(1)  CONSTRAINT ck_result_banked CHECK (is_banked IN (0, 1)),
    score          NUMBER(5,2) NOT NULL CONSTRAINT ck_result_score CHECK (score BETWEEN 0 AND 100),
    CONSTRAINT pk_assessment_results PRIMARY KEY (assessment_id, student_id)
);
CREATE INDEX ix_result_student ON Assessment_Results (student_id);

-- One row per run of pkg_load.run_load
CREATE TABLE Load_Runs (
    run_id         NUMBER GENERATED ALWAYS AS IDENTITY CONSTRAINT pk_load_runs PRIMARY KEY,
    started_at     TIMESTAMP DEFAULT SYSTIMESTAMP NOT NULL,
    finished_at    TIMESTAMP,
    status         VARCHAR2(10) DEFAULT 'RUNNING' NOT NULL
                   CONSTRAINT ck_load_status CHECK (status IN ('RUNNING', 'DONE', 'FAILED')),
    rows_read      NUMBER DEFAULT 0 NOT NULL,
    rows_loaded    NUMBER DEFAULT 0 NOT NULL,
    rows_rejected  NUMBER DEFAULT 0 NOT NULL,
    loaded_by      VARCHAR2(128) DEFAULT USER NOT NULL
);

-- Every source row that was not loaded, and why
CREATE TABLE Load_Rejects (
    reject_id    NUMBER GENERATED ALWAYS AS IDENTITY CONSTRAINT pk_load_rejects PRIMARY KEY,
    run_id       NUMBER NOT NULL CONSTRAINT fk_reject_run REFERENCES Load_Runs(run_id),
    source_file  VARCHAR2(40)  NOT NULL,
    source_key   VARCHAR2(200),
    reason       VARCHAR2(30)  NOT NULL,
    raw_value    VARCHAR2(400),
    rejected_at  TIMESTAMP DEFAULT SYSTIMESTAMP NOT NULL
);
CREATE INDEX ix_reject_run_reason ON Load_Rejects (run_id, reason);

-- Speeds up the "who taught this course this term" lookups
CREATE INDEX ix_ta_course_term ON Teaching_Assignments (course_id, term_name);

-- ---------------------------------------------------------------------
-- 3. Instructors for the dataset's courses.
--    The dataset is anonymised and has no staff, so these are fictional.
--    AAA, BBB, GGG are Social Sciences modules; CCC-FFF are STEM.
--    In 2014, modules BBB, DDD and FFF got a new instructor (108-110),
--    so the teaching history shows instructors changing over time.
-- ---------------------------------------------------------------------
INSERT INTO Instructors (instructor_id, name, department)
SELECT 101, 'Dr. Jean Bosco Mugisha',  'Social Sciences' FROM DUAL UNION ALL
SELECT 102, 'Dr. Claudine Uwimana',    'Social Sciences' FROM DUAL UNION ALL
SELECT 103, 'Dr. Patrick Niyonzima',   'STEM'            FROM DUAL UNION ALL
SELECT 104, 'Dr. Alice Mukeshimana',   'STEM'            FROM DUAL UNION ALL
SELECT 105, 'Dr. Emmanuel Hakizimana', 'STEM'            FROM DUAL UNION ALL
SELECT 106, 'Dr. Josiane Ingabire',    'STEM'            FROM DUAL UNION ALL
SELECT 107, 'Dr. Olivier Ndayisaba',   'Social Sciences' FROM DUAL UNION ALL
SELECT 108, 'Dr. Solange Umutoni',     'Social Sciences' FROM DUAL UNION ALL
SELECT 109, 'Dr. Kevin Mutabazi',      'STEM'            FROM DUAL UNION ALL
SELECT 110, 'Dr. Samuel Nsengiyumva',  'STEM'            FROM DUAL;

-- A login (APP_USERS) for each of these instructors.
-- User ID = instructor ID (101-110), username instructor101 ... instructor110.
INSERT INTO App_Users (user_id, username, full_name, role_code, status, instructor_id)
SELECT instructor_id, 'instructor' || instructor_id, name, 'INSTRUCTOR', 'ACTIVE', instructor_id
FROM   Instructors
WHERE  instructor_id BETWEEN 101 AND 110;

COMMIT;

-- Their demo password, as for the sample users: Arms@2026
BEGIN
    FOR u IN (SELECT user_id FROM App_Users WHERE user_id BETWEEN 101 AND 110) LOOP
        pkg_security.set_password(p_admin_id => 1, p_user_id => u.user_id, p_password => 'Arms@2026');
    END LOOP;
    pkg_security.log_out;
END;
/

-- Adding columns to ENROLLMENTS above marks the views and packages that
-- use it as invalid; recompile them now so the schema is clean.
BEGIN
    DBMS_UTILITY.COMPILE_SCHEMA(schema => USER, compile_all => FALSE);
END;
/
SELECT object_name, object_type FROM user_objects WHERE status <> 'VALID';
