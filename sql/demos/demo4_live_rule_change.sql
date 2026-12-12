-- =====================================================================
-- ARMS - live rule change (demo point 14)
-- ---------------------------------------------------------------------
-- "The university lowers the credit limit from 18 to 12 credits a term."
-- The limit is one constant in pkg_rules: change it, recompile, and the
-- very next enrollment uses the new rule. No table, no other code changes.
--
-- Run once, after demo1_business_rules.sql (Bob then has AI, 3 credits,
-- in Spring 2027). The script puts the limit back to 18 at the end.
-- The website shows the limit in force on its enrollment pages.
-- Users: 2 = registrar.ange. Student 2 = Bob. Courses 104-106: 4 credits.
-- =====================================================================
SET SERVEROUTPUT ON

-- Before: the limit in force and Bob's credits in Spring 2027
SELECT pkg_academic.term_credits(2, 'Spring 2027') AS bob_credits_now FROM dual;
EXEC DBMS_OUTPUT.PUT_LINE('Credit limit now: ' || pkg_rules.c_max_credits_per_term);

-- 1. The change: 18 -> 12
CREATE OR REPLACE PACKAGE pkg_rules AS
    c_max_credits_per_term  CONSTANT NUMBER := 12;   -- R3: was 18
    c_enroll_deadline_days  CONSTANT NUMBER := 14;   -- R4: days after the term start that enrollment stays open
END pkg_rules;
/
EXEC DBMS_OUTPUT.PUT_LINE('Credit limit now: ' || pkg_rules.c_max_credits_per_term);

-- 2. Bob: 3 + 4 = 7 credits, allowed
EXEC pkg_academic.enroll(2, 2, 104, 'Spring 2027');
-- 7 + 4 = 11 credits, allowed
EXEC pkg_academic.enroll(2, 2, 105, 'Spring 2027');
-- 11 + 4 = 15 credits: over the new limit of 12   -> ORA-20403
-- (under the old limit of 18 this was allowed)
EXEC pkg_academic.enroll(2, 2, 106, 'Spring 2027');

-- 3. Back to 18: the same enrollment now goes through
CREATE OR REPLACE PACKAGE pkg_rules AS
    c_max_credits_per_term  CONSTANT NUMBER := 18;   -- R3: most credits a student may take in one term
    c_enroll_deadline_days  CONSTANT NUMBER := 14;   -- R4: days after the term start that enrollment stays open
END pkg_rules;
/
EXEC pkg_academic.enroll(2, 2, 106, 'Spring 2027');
SELECT pkg_academic.term_credits(2, 'Spring 2027') AS bob_credits_now FROM dual;

-- Every object is still valid after the recompiles
SELECT object_name, object_type FROM user_objects WHERE status <> 'VALID';

-- Forget the logged-in user, so later direct SQL is recorded as such
EXEC pkg_security.log_out;
