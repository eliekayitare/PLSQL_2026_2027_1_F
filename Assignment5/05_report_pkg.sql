-- ===========================================
-- PACKAGE : report_pkg
-- Purpose : tuition (R10), transcripts and course reports
-- Public  : tuition_for_student, tuition_for_credits,
--           student_transcript, course_report
--Author  : Nadia Niyompano | ID: 29124
-- ===========================================
CREATE OR REPLACE PACKAGE report_pkg IS
FUNCTION  tuition_for_credits(p_credits NUMBER) RETURN NUMBER;
FUNCTION  tuition_for_student(p_student_id NUMBER) RETURN NUMBER;
PROCEDURE student_transcript(p_student_id IN NUMBER);
PROCEDURE course_report(p_department IN VARCHAR2 DEFAULT NULL);
END report_pkg;
/
SHOW ERRORS

CREATE OR REPLACE PACKAGE BODY report_pkg IS

--   tuition_for_credits: credits * rate constant.
  FUNCTION tuition_for_credits(p_credits NUMBER) RETURN NUMBER IS
  BEGIN
    RETURN NVL(p_credits, 0) * reg_constants_pkg.c_tuition_per_credit;
  END tuition_for_credits;

--tuition_for_student: R10, credits of Active enrollments, via tuition_for_credits.
  FUNCTION tuition_for_student(p_student_id NUMBER) RETURN NUMBER IS
    v_credits NUMBER;
  BEGIN
    SELECT NVL(SUM(c.credits), 0) INTO v_credits
    FROM   enrollments e JOIN courses c ON c.course_id = e.course_id
    WHERE  e.student_id = p_student_id
    AND    e.status     = reg_constants_pkg.c_enroll_active;
    RETURN tuition_for_credits(v_credits);
  END tuition_for_student;

--   student_transcript: cursor FOR loop, one line per course.
  PROCEDURE student_transcript(p_student_id IN NUMBER) IS
    v_credits NUMBER := 0;
    v_gpa     students.gpa%TYPE;
  BEGIN
DBMS_OUTPUT.PUT_LINE('Transcript: ' || reg_util_pkg.student_name(p_student_id));
FOR r IN (SELECT c.course_code, c.course_name, c.credits, e.score, e.status
FROM   enrollments e JOIN courses c ON c.course_id = e.course_id
WHERE  e.student_id = p_student_id
ORDER  BY c.course_code) LOOP
DBMS_OUTPUT.PUT_LINE(RPAD(r.course_code, 8) || RPAD(r.course_name, 30)
|| LPAD(r.credits, 3) || '  ' || RPAD(NVL(TO_CHAR(r.score), 'Not graded'), 12)
|| NVL(reg_util_pkg.letter_grade(r.score), '-'));
IF r.status = reg_constants_pkg.c_enroll_active THEN
v_credits := v_credits + r.credits;
 END IF;
END LOOP;
SELECT gpa INTO v_gpa FROM students WHERE student_id = p_student_id;
DBMS_OUTPUT.PUT_LINE('GPA : ' || NVL(TO_CHAR(v_gpa), 'n/a'));
DBMS_OUTPUT.PUT_LINE('Total credits : ' || v_credits);
DBMS_OUTPUT.PUT_LINE('Tuition : '|| reg_util_pkg.format_rwf(tuition_for_credits(v_credits)));
EXCEPTION
WHEN NO_DATA_FOUND THEN DBMS_OUTPUT.PUT_LINE('Unknown student');
END student_transcript;

--   course_report: explicit outer cursor + parameterised inner cursor.
PROCEDURE course_report(p_department IN VARCHAR2 DEFAULT NULL) IS
CURSOR c_courses IS
SELECT course_id, course_code, course_name FROM courses
WHERE  p_department IS NULL OR department = p_department
ORDER  BY course_code;
CURSOR c_enr(p_cid NUMBER) IS
SELECT score FROM enrollments WHERE course_id = p_cid;    v_course c_courses%ROWTYPE;
v_a NUMBER; v_b NUMBER; v_c NUMBER; v_d NUMBER; v_f NUMBER; v_u NUMBER;
BEGIN
OPEN c_courses;
LOOP
FETCH c_courses INTO v_course;
EXIT WHEN c_courses%NOTFOUND;
v_a := 0; v_b := 0; v_c := 0; v_d := 0; v_f := 0; v_u := 0;
FOR r IN c_enr(v_course.course_id) LOOP
CASE reg_util_pkg.letter_grade(r.score)
WHEN 'A' THEN v_a := v_a + 1;
WHEN 'B' THEN v_b := v_b + 1;
WHEN 'C' THEN v_c := v_c + 1;
WHEN 'D' THEN v_d := v_d + 1;
WHEN 'F' THEN v_f := v_f + 1;
ELSE          v_u := v_u + 1;
 END CASE;
END LOOP;
DBMS_OUTPUT.PUT_LINE(RPAD(v_course.course_code, 8) || RPAD(v_course.course_name, 30)
|| ' seats left: ' || reg_util_pkg.seats_left(v_course.course_id)
|| ' | A=' || v_a || ' B=' || v_b || ' C=' || v_c
 || ' D=' || v_d || ' F=' || v_f || ' ungraded=' || v_u);
END LOOP;
CLOSE c_courses;
END course_report;

END report_pkg;
/
SHOW ERRORS

-- 4.1 compare with the Phase 0 tuition baseline
SELECT s.student_id, reg_util_pkg.student_name(s.student_id) AS full_name,
       report_pkg.tuition_for_student(s.student_id)          AS tuition
FROM   students s
WHERE  s.student_id BETWEEN 1001 AND 1010
ORDER  BY s.student_id;

-- 4.2 / 4.3 sample runs
SET SERVEROUTPUT ON
EXEC report_pkg.student_transcript(1001)
EXEC report_pkg.course_report('Computer Science')
