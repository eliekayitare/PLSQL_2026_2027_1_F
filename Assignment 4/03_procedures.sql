/* Phase 2 - Q2.1: Procedure for recording registrar actions */

-- ===========================================
-- PROCEDURE: pr_log_action
-- Purpose : records an action in REGISTRAR_LOG
-- Params  : p_action IN registrar_log.action%TYPE,
--           p_student_id IN registrar_log.student_id%TYPE,
--           p_course_id IN registrar_log.course_id%TYPE DEFAULT NULL,
--           p_details IN registrar_log.details%TYPE DEFAULT NULL
-- Returns : None
-- Rules   : R8
-- Author  : Kirenga Aime Jules | ID: 27345
-- ===========================================
CREATE OR REPLACE PROCEDURE pr_log_action (
p_action IN registrar_log.action%TYPE,
p_student_id IN registrar_log.student_id%TYPE,
p_course_id IN registrar_log.course_id%TYPE DEFAULT NULL,
 p_details IN registrar_log.details%TYPE DEFAULT NULL
)
IS
BEGIN
    INSERT INTO registrar_log (
log_id,
action,
student_id,
course_id,
details
    )
VALUES (
registrar_log_seq.NEXTVAL,
p_action,
p_student_id,
p_course_id,
p_details
    );
END;
/

/* Phase 2 - Q2.2: Round a score to the nearest 0.5 */

-- ===========================================
-- PROCEDURE: pr_round_score
-- Purpose : rounds a score to the nearest 0.5
-- Params  : p_score IN OUT NUMBER
-- Returns : None (updated value through IN OUT parameter)
-- Rules   : R5
-- Author  : Kirenga Aime Jules | ID: 27345
-- ===========================================
CREATE OR REPLACE PROCEDURE pr_round_score (
 p_score IN OUT NUMBER
)
IS
BEGIN
 p_score := ROUND(p_score * 2) / 2;
END;
/
SET SERVEROUTPUT ON;
DECLARE
v_score NUMBER := 87.3;
BEGIN
 pr_round_score(v_score);
DBMS_OUTPUT.PUT_LINE('Rounded score: ' || v_score);
END;
/

-- QUESTION 2.3: PR_ENROLL_STUDENT
---- ===========================================
-- PROCEDURE: pr_enroll_student
-- Purpose : enrolls an eligible student or records rejection
-- Params  : p_student_id IN students.student_id%TYPE,
--           p_course_id IN courses.course_id%TYPE,
--           p_message OUT VARCHAR2
-- Returns : None (result through OUT parameter)
-- Rules   : R1, R2, R3, R4, R8
-- Author  : Kirenga Aime Jules | ID: 27345
-- ===========================================


CREATE OR REPLACE PROCEDURE pr_enroll_student(
 p_student_id IN students.student_id%TYPE,
 p_course_id IN courses.course_id%TYPE,
 p_message OUT VARCHAR2
)
IS
 v_result VARCHAR2(50);
v_student_name VARCHAR2(100);
 v_course_code courses.course_code%TYPE;
BEGIN
 v_result := fn_can_enroll(p_student_id, p_course_id);
    IF v_result = 'OK' THEN
INSERT INTO enrollments (
enrollment_id,
 student_id,
course_id,
 enrollment_date,
 status,
 grade,
score
        )
VALUES (
enrollment_seq.NEXTVAL,
p_student_id,
p_course_id,
SYSDATE,
'Active',
 NULL,
NULL
);

        v_student_name := fn_student_name(p_student_id);

SELECT course_code
INTO v_course_code
FROM courses
WHERE course_id = p_course_id;
 pr_log_action(
'ENROLL',
  p_student_id,
 p_course_id,
'Student enrolled successfully'
        );
p_message := 'Enrolled: ' || v_student_name ||
                     ' in ' || v_course_code;

    ELSE

pr_log_action(
'ENROLL_REJECTED',
 p_student_id,
 p_course_id,
  v_result
    );
p_message := 'Rejected: ' || v_result;
    END IF;
END;
/

-- QUESTION 2.3: Test student enrollment

SET SERVEROUTPUT ON;
DECLARE
    v_message VARCHAR2(200);
BEGIN
    pr_enroll_student(1001, 101, v_message);
    DBMS_OUTPUT.PUT_LINE(v_message);
END;
/

-- QUESTION 2.3: Find an available enrollment combination

SELECT s.student_id, c.course_id, c.course_code
FROM students s
CROSS JOIN courses c
WHERE NOT EXISTS (
SELECT 1
FROM enrollments e
WHERE e.student_id = s.student_id
AND e.course_id = c.course_id
)
AND ROWNUM = 1;



-- QUESTION 2.3: Test successful enrollment
SET SERVEROUTPUT ON;

DECLARE
    v_message VARCHAR2(200);
BEGIN
    pr_enroll_student(1003, 101, v_message);
    DBMS_OUTPUT.PUT_LINE(v_message);
END;
/


-- QUESTION 2.4: PR_RECORD_SCORE
-- ===========================================
-- PROCEDURE: pr_record_score
-- Purpose : validates, rounds and records an enrollment score
-- Params  : p_enrollment_id IN enrollments.enrollment_id%TYPE,
--           p_score IN NUMBER,
--           p_message OUT VARCHAR2
-- Returns : None (result through OUT parameter)
-- Rules   : R5, R6, R8
-- Author  : Kirenga Aime Jules | ID: 27345
-- ===========================================

CREATE OR REPLACE PROCEDURE pr_record_score(
p_enrollment_id IN enrollments.enrollment_id%TYPE,
p_score IN enrollments.score%TYPE,
p_message OUT VARCHAR2
)
IS
v_score enrollments.score%TYPE;
v_old_score enrollments.score%TYPE;
v_student_id enrollments.student_id%TYPE;
v_course_id enrollments.course_id%TYPE;
v_grade enrollments.grade%TYPE;
BEGIN
SELECT MAX(student_id), MAX(course_id), MAX(score)
INTO v_student_id, v_course_id, v_old_score
FROM enrollments
WHERE enrollment_id = p_enrollment_id;
IF p_score < 0 OR p_score > 100 THEN
 pr_log_action(
'SCORE_REJECTED',
v_student_id,
v_course_id,
'Invalid score: ' || p_score
);
 p_message := 'Rejected: Score must be between 0 and 100';
ELSE
v_score := p_score;
pr_round_score(v_score);
v_grade := fn_letter_grade(v_score);
UPDATE enrollments
SET score = v_score,
 grade = v_grade
WHERE enrollment_id = p_enrollment_id;
IF SQL%ROWCOUNT = 0 THEN
 pr_log_action(
'SCORE_REJECTED',
 v_student_id,
 v_course_id,
'Enrollment not found'
 );
 p_message := 'Rejected: Enrollment not found';
 ELSE
pr_log_action(
'SCORE',
 v_student_id,
 v_course_id,
'Old score: ' || NVL(TO_CHAR(v_old_score), 'NULL') ||
 ', New score: ' || TO_CHAR(v_score)
);
p_message := 'Score saved: ' || v_score ||
  ' (' || v_grade || ')';
 END IF;
    END IF;
END;
/


-- QUESTION 2.4: Check enrollment records
SELECT enrollment_id, student_id, course_id, score, grade
FROM enrollments
ORDER BY enrollment_id;


-- QUESTION 2.4: Test valid score
SET SERVEROUTPUT ON;

DECLARE
 v_message VARCHAR2(200);
BEGIN
pr_record_score(81, 87.3, v_message);
DBMS_OUTPUT.PUT_LINE(v_message);
END;
/


-- QUESTION 2.5: pr_recalculate_all_gpas
---- ===========================================
-- PROCEDURE: pr_recalculate_gpa
-- Purpose : recalculates and updates a student's GPA
-- Params  : p_student_id IN students.student_id%TYPE,
--           p_old_gpa OUT students.gpa%TYPE,
--           p_new_gpa OUT students.gpa%TYPE
-- Returns : None (old and new GPA through OUT parameters)
-- Rules   : R7, R8
-- Author  : Kirenga Aime Jules | ID: 27345
-- ===========================================

CREATE OR REPLACE PROCEDURE pr_recalculate_gpa(
 p_student_id IN students.student_id%TYPE,
 p_old_gpa OUT students.gpa%TYPE,
 p_new_gpa OUT students.gpa%TYPE
)
IS
v_average NUMBER;
BEGIN
SELECT gpa
INTO p_old_gpa
FROM students
WHERE student_id = p_student_id;
v_average := fn_student_average(p_student_id);
IF v_average IS NULL THEN
 p_new_gpa := p_old_gpa;
ELSE
p_new_gpa := LEAST(ROUND(v_average / 25, 2), 4.00);
IF NVL(p_old_gpa, -1) <> p_new_gpa THEN
UPDATE students
  SET gpa = p_new_gpa
WHERE student_id = p_student_id;
 pr_log_action(
'GPA_UPDATE',
p_student_id,
NULL,
'Old GPA: ' || p_old_gpa ||
 ', New GPA: ' || p_new_gpa
);
 END IF;
END IF;
END;
/



SET SERVEROUTPUT ON;

DECLARE
 v_old_gpa students.gpa%TYPE;
v_new_gpa students.gpa%TYPE;
BEGIN
pr_recalculate_gpa(
1003,
v_old_gpa,
v_new_gpa
);
DBMS_OUTPUT.PUT_LINE('Student ID: 1003');
DBMS_OUTPUT.PUT_LINE('Old GPA: ' || v_old_gpa);
DBMS_OUTPUT.PUT_LINE('New GPA: ' || v_new_gpa);
END;
/



SELECT student_id, gpa
FROM students
WHERE student_id = 1003;

SELECT log_id, action, student_id, details, logged_at
FROM registrar_log
WHERE student_id = 1003
AND action = 'GPA_UPDATE'
ORDER BY log_id DESC;


