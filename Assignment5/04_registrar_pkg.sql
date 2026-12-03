-- ===========================================
-- PACKAGE : registrar_pkg
-- Purpose : enrollment, scores and GPA (R1-R9)
-- Public  : enroll_student (2 versions), record_score,
--           recalculate_gpa, print_session_summary,
--           reset_session
-- Private : can_enroll, log_action, session counters, g_start, g_semester
--Author  : Nadia Niyompano | ID: 29124
-- ===========================================
CREATE OR REPLACE PACKAGE registrar_pkg IS
PROCEDURE enroll_student(p_student_id IN NUMBER, p_course_id  IN NUMBER,
p_message OUT VARCHAR2);
PROCEDURE enroll_student(p_student_id  IN NUMBER,
p_course_code IN VARCHAR2, p_message OUT VARCHAR2);
PROCEDURE record_score(p_enrollment_id IN NUMBER,
p_score IN NUMBER, p_message OUT VARCHAR2);
PROCEDURE recalculate_gpa(p_student_id IN NUMBER,
p_old_gpa OUT NUMBER, p_new_gpa OUT NUMBER);
PROCEDURE print_session_summary;
PROCEDURE reset_session;
END registrar_pkg;
/
SHOW ERRORS

CREATE OR REPLACE PACKAGE BODY registrar_pkg IS

   -------- private session state ----------
g_enrolled NUMBER := 0;
g_rejected NUMBER := 0;
g_scores_saved NUMBER := 0;
g_scores_rejected NUMBER := 0;
g_gpa_updates NUMBER := 0;
g_start TIMESTAMP;
g_semester courses.semester%TYPE;

   -------- private routines ----------

--   log_action: R8. Writes one REGISTRAR_LOG row. No COMMIT (R9).
--   Private because only this package may write audit rows.
PROCEDURE log_action(p_action IN VARCHAR2, p_student_id IN NUMBER,
p_course_id  IN NUMBER, p_details IN VARCHAR2) IS
BEGIN
INSERT INTO registrar_log (log_id, action, student_id, course_id, details)
VALUES (registrar_log_seq.NEXTVAL, p_action, p_student_id, p_course_id,
SUBSTR(p_details, 1, 400));
END log_action;

--   can_enroll: R1-R4. Returns 'OK' or the first failing rule.
--   Private because it is an internal check, not a public service.
FUNCTION can_enroll(p_student_id NUMBER, p_course_id NUMBER) RETURN VARCHAR2 IS
v_status students.status%TYPE;
v_gpa students.gpa%TYPE;
v_code courses.course_code%TYPE;
v_n NUMBER;
BEGIN
BEGIN
SELECT status, gpa INTO v_status, v_gpa
FROM  students WHERE student_id = p_student_id;
EXCEPTION WHEN NO_DATA_FOUND THEN RETURN 'STUDENT NOT FOUND';
END;

IF v_status <> reg_constants_pkg.c_student_active THEN
RETURN 'STUDENT NOT ACTIVE';
END IF;

BEGIN
SELECT course_code INTO v_code FROM courses WHERE course_id = p_course_id;
EXCEPTION WHEN NO_DATA_FOUND THEN RETURN 'COURSE NOT FOUND';
END;

SELECT COUNT(*) INTO v_n FROM enrollments
WHERE  student_id = p_student_id AND course_id = p_course_id;
IF v_n > 0 THEN RETURN 'ALREADY ENROLLED'; END IF;

IF reg_util_pkg.seats_left(p_course_id) <= 0 THEN
RETURN 'COURSE FULL';
END IF;

--   R4: first digit of the number part of the code is the level (CS501 -> 5)
IF REGEXP_SUBSTR(v_code, '[0-9]') = reg_constants_pkg.c_advanced_level
AND NVL(v_gpa, 0) < reg_constants_pkg.c_min_gpa_500 THEN
RETURN 'GPA TOO LOW';
END IF;
RETURN 'OK';
END can_enroll;

   -------- public routines ----------

--   enroll_student (by id): R1-R4, R8. OUT p_message = result text.
PROCEDURE enroll_student(p_student_id IN NUMBER,
p_course_id  IN NUMBER, p_message OUT VARCHAR2) IS
v_reason VARCHAR2(30);
v_code courses.course_code%TYPE;
BEGIN
v_reason := can_enroll(p_student_id, p_course_id);
IF v_reason = 'OK' THEN
INSERT INTO enrollments (enrollment_id, student_id, course_id, status)
VALUES (enrollments_seq.NEXTVAL, p_student_id, p_course_id,
reg_constants_pkg.c_enroll_active);
SELECT course_code INTO v_code FROM courses WHERE course_id = p_course_id;
p_message := 'Enrolled: ' || reg_util_pkg.student_name(p_student_id)
|| ' in ' || v_code || ' (' || g_semester || ')';
log_action(reg_constants_pkg.c_act_enroll, p_student_id, p_course_id, p_message);
g_enrolled := g_enrolled + 1;
ELSE
p_message := 'Rejected: ' || v_reason;
log_action(reg_constants_pkg.c_act_enroll_rejected, p_student_id, p_course_id, p_message);
g_rejected := g_rejected + 1;
END IF;
END enroll_student;

-- enroll_student (by code): finds the id, then calls the id version.
-- An unknown code gives a NULL id, which can_enroll reports as COURSE NOT FOUND.
PROCEDURE enroll_student(p_student_id  IN NUMBER, p_course_code IN VARCHAR2,
p_message OUT VARCHAR2) IS
v_id courses.course_id%TYPE;
BEGIN
BEGIN
SELECT course_id INTO v_id FROM courses WHERE course_code = p_course_code;
EXCEPTION WHEN NO_DATA_FOUND THEN v_id := NULL;
END;
enroll_student(p_student_id, v_id, p_message);
END enroll_student;

--   record_score: R5, R6, R8. Rounds then stores score and letter grade.
PROCEDURE record_score(p_enrollment_id IN NUMBER,
p_score IN NUMBER, p_message OUT VARCHAR2) IS
v_student enrollments.student_id%TYPE;
v_course  enrollments.course_id%TYPE;
v_score   NUMBER;
v_grade  VARCHAR2(2);
BEGIN
BEGIN
SELECT student_id, course_id INTO v_student, v_course
FROM  enrollments WHERE enrollment_id = p_enrollment_id;
EXCEPTION WHEN NO_DATA_FOUND THEN
p_message := 'Rejected: ENROLLMENT NOT FOUND';
log_action(reg_constants_pkg.c_act_score_rejected, NULL, NULL,
p_message || ' (id ' || p_enrollment_id || ')');
g_scores_rejected := g_scores_rejected + 1;
RETURN;
END;

IF p_score IS NULL
OR p_score < reg_constants_pkg.c_score_min
OR p_score > reg_constants_pkg.c_score_max THEN
p_message := 'Rejected: score must be between '
|| reg_constants_pkg.c_score_min || ' and ' || reg_constants_pkg.c_score_max;
log_action(reg_constants_pkg.c_act_score_rejected, v_student, v_course, p_message);
g_scores_rejected := g_scores_rejected + 1;
ELSE
v_score := reg_util_pkg.round_score(p_score);
v_grade := reg_util_pkg.letter_grade(v_score);
UPDATE enrollments SET score = v_score, grade = v_grade
WHERE  enrollment_id = p_enrollment_id;
p_message := 'Score saved: ' || TO_CHAR(v_score, 'FM990.0') || ' (' || v_grade || ')';
log_action(reg_constants_pkg.c_act_score, v_student, v_course, p_message);
g_scores_saved := g_scores_saved + 1;
END IF;
END record_score;

--   recalculate_gpa: R7, R8. OUT old and new GPA. Only changes data when
--   at least one course is graded.
PROCEDURE recalculate_gpa(p_student_id IN NUMBER, p_old_gpa OUT NUMBER,
p_new_gpa OUT NUMBER) IS
v_avg   NUMBER;
v_count NUMBER;
BEGIN
BEGIN
SELECT gpa INTO p_old_gpa FROM students WHERE student_id = p_student_id;
EXCEPTION WHEN NO_DATA_FOUND THEN
p_old_gpa := NULL; p_new_gpa := NULL; RETURN;
END;

SELECT AVG(score), COUNT(score) INTO v_avg, v_count
FROM enrollments WHERE student_id = p_student_id AND score IS NOT NULL;

IF v_count = 0 THEN
p_new_gpa := p_old_gpa;
ELSE
p_new_gpa := LEAST(ROUND(v_avg / reg_constants_pkg.c_gpa_divisor, 2),
reg_constants_pkg.c_gpa_max);
UPDATE students SET gpa = p_new_gpa WHERE student_id = p_student_id;
log_action(reg_constants_pkg.c_act_gpa_update, p_student_id, NULL,
'GPA ' || p_old_gpa || ' -> ' || p_new_gpa);
g_gpa_updates := g_gpa_updates + 1;
END IF;
END recalculate_gpa;

--   print_session_summary: prints the counters; writes nothing to the DB.
PROCEDURE print_session_summary IS
BEGIN
DBMS_OUTPUT.PUT_LINE('--- Session summary (started '
|| TO_CHAR(g_start, 'YYYY-MM-DD HH24:MI:SS') || ') ---');
DBMS_OUTPUT.PUT_LINE('Enrolled : ' || g_enrolled);
DBMS_OUTPUT.PUT_LINE('Rejected : ' || g_rejected);
DBMS_OUTPUT.PUT_LINE('Scores saved : ' || g_scores_saved);
DBMS_OUTPUT.PUT_LINE('Scores rejected : ' || g_scores_rejected);
DBMS_OUTPUT.PUT_LINE('GPA updates  : ' || g_gpa_updates);
END print_session_summary;

--   reset_session: counters back to zero.
PROCEDURE reset_session IS
BEGIN
g_enrolled := 0; g_rejected := 0; g_scores_saved := 0;
g_scores_rejected := 0; g_gpa_updates := 0;
END reset_session;

-- Initialization section: runs once per session, on first reference to the package
BEGIN
g_start := SYSTIMESTAMP;
SELECT MAX(semester) INTO g_semester FROM courses;
DBMS_OUTPUT.PUT_LINE('registrar_pkg loaded for ' || g_semester);
END registrar_pkg;
/
SHOW ERRORS
