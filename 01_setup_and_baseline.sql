-- ===========================================
-- TASK 0.1: Create REGISTRAR_LOG table
-- Purpose: Records all registrar module activities
-- Student: Cyuzuzo Lydivine | ID: 29670
-- ===========================================

CREATE TABLE REGISTRAR_LOG (
    LOG_ID NUMBER PRIMARY KEY,
    ACTION VARCHAR2(30) NOT NULL,
    STUDENT_ID NUMBER,
    COURSE_ID NUMBER,
    DETAILS VARCHAR2(400),
    LOGGED_BY VARCHAR2(30) DEFAULT USER,
    LOGGED_AT DATE DEFAULT SYSDATE,

    CONSTRAINT CHK_REGISTRAR_ACTION
    CHECK (ACTION IN ('ENROLL','ENROLL_REJECTED','SCORE',
         'SCORE_REJECTED','GPA_UPDATE'
        ))
        );
CREATE SEQUENCE REGISTRAR_LOG_SEQ
START WITH 1
INCREMENT BY 1 NOCACHE;
