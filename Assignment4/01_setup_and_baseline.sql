-- ===========================================
-- SCRIPT  : 01_setup_and_baseline.sql
-- Purpose : Phase 0 - creates the REGISTRAR_LOG table and its
--           sequence, then holds the SQL baseline queries
-- Rules   : R8 (log table), R7 (GPA check query)
-- Author  : Laure Inema Sentama | ID: 28954
-- ===========================================

CREATE TABLE registrar_log (
  log_id      NUMBER PRIMARY KEY,
  action      VARCHAR2(30) NOT NULL,
  student_id  NUMBER,
  course_id   NUMBER,
  details     VARCHAR2(400),
  logged_by   VARCHAR2(30) DEFAULT USER,
  logged_at   DATE DEFAULT SYSDATE,
  CONSTRAINT ck_log_action CHECK (
    action IN ('ENROLL', 'ENROLL_REJECTED', 'SCORE', 'SCORE_REJECTED', 'GPA_UPDATE')
  )
);

CREATE SEQUENCE registrar_log_seq START WITH 1;