-- =====================================================================
-- ARMS - what the AI's database user can and cannot do
-- Run CONNECTED AS AI_READER (not as the ARMS owner).
-- You are asked for the ARMS owner's schema name (default ARMS).
-- =====================================================================
SET SERVEROUTPUT ON
SET LINESIZE 200
SET PAGESIZE 100
WHENEVER SQLERROR CONTINUE
COLUMN table_name FORMAT A28
COLUMN comments   FORMAT A110 WORD_WRAPPED
COLUMN title      FORMAT A60

ACCEPT arms_owner CHAR DEFAULT 'ARMS' PROMPT 'ARMS owner schema [ARMS]: '

-- Who am I, and what may I do? Only CREATE SESSION, no roles.
SELECT USER AS connected_as FROM dual;
SELECT privilege FROM session_privs;
SELECT role FROM session_roles;

ALTER SESSION SET CURRENT_SCHEMA = &arms_owner;

-- ---------------- Allowed: the aggregated v_ai_* views --------------
-- The list of views and what each holds (this is what the AI is shown)
SELECT table_name, comments
FROM   all_tab_comments
WHERE  owner = UPPER('&arms_owner')
ORDER  BY table_name;

SELECT students, enrollments, pass_rate_pct, withdraw_rate_pct FROM v_ai_summary;
SELECT finding_no, title FROM v_ai_findings ORDER BY finding_no;
SELECT method, accuracy_pct, recall_pct, f1_pct FROM v_ai_prediction_comparison;

-- ---------------- Refused: anything with personal data --------------
-- Tables and the internal view with student IDs        -> ORA-00942
SELECT * FROM Students           WHERE ROWNUM <= 1;
SELECT * FROM Grades             WHERE ROWNUM <= 1;
SELECT * FROM App_Users          WHERE ROWNUM <= 1;
SELECT * FROM Audit_Log          WHERE ROWNUM <= 1;
SELECT * FROM v_enrollment_facts WHERE ROWNUM <= 1;
SELECT * FROM v_prediction_input WHERE ROWNUM <= 1;

-- ---------------- Refused: any change -------------------------------
-- Change a view it can read                             -> ORA-01031
UPDATE v_ai_summary SET students = 0;
DELETE FROM v_ai_findings;
-- Change a table it cannot see                          -> ORA-00942
UPDATE Grades SET grade = 'A';
DELETE FROM Audit_Log;
-- Create anything                                       -> ORA-01031
CREATE TABLE ai_notes (note VARCHAR2(100));
CREATE VIEW ai_students AS SELECT 1 AS x FROM dual;

-- ---------------- Refused: running ARMS code ------------------------
-- Packages are not granted                              -> PLS-00201
EXEC pkg_security.list_users(1);
EXEC pkg_load.reset_data(p_user_id => 1);
EXEC pkg_academic.enroll(2, 1, 2, 'Spring 2027');
-- Not even a function inside a SELECT                   -> ORA-00904
SELECT pkg_predict.risk_probability('Not submitted', '61-90', 'First attempt',
                                    '20-30%', 'Lower Than A Level', '0-35') AS risk
FROM   dual;
