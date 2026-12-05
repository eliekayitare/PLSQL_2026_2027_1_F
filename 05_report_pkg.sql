-- ===========================================
-- PACKAGE : report_pkg
-- Purpose : tuition and cursor reports (R3,R6,R10)
-- Public  : tuition_for_student, tuition_for_credits,
--           student_transcript, course_report
-- Author  : Kenny Niyonshuti | ID: 29367
-- ===========================================
CREATE OR REPLACE PACKAGE report_pkg IS
  FUNCTION tuition_for_student(p_student_id NUMBER) RETURN NUMBER;
  FUNCTION tuition_for_credits(p_credits NUMBER) RETURN NUMBER;
  PROCEDURE student_transcript(p_student_id IN NUMBER);
  PROCEDURE course_report(p_department IN VARCHAR2 DEFAULT NULL);
END report_pkg;
/
CREATE OR REPLACE PACKAGE BODY report_pkg IS
  -- Purpose: price a credit total; p_credits IN; R10.
  FUNCTION tuition_for_credits(p_credits NUMBER) RETURN NUMBER IS
  BEGIN
    RETURN NVL(p_credits,0)*reg_constants_pkg.c_tuition_per_credit;
  END;

  -- Purpose: active tuition per student; p_student_id IN; R10.
  FUNCTION tuition_for_student(p_student_id NUMBER) RETURN NUMBER IS
    v_credits NUMBER;
  BEGIN
    SELECT NVL(SUM(c.credits),0) INTO v_credits
    FROM enrollments e JOIN courses c ON c.course_id=e.course_id
    WHERE e.student_id=p_student_id
      AND e.status=reg_constants_pkg.c_enrollment_active;
    RETURN tuition_for_credits(v_credits);
  END;

  -- Purpose: print courses, GPA, credits and tuition; p_student_id IN; R6,R10.
  PROCEDURE student_transcript(p_student_id IN NUMBER) IS
    v_gpa students.gpa%TYPE; v_credits NUMBER:=0;
  BEGIN
    BEGIN
      SELECT gpa INTO v_gpa FROM students WHERE student_id=p_student_id;
    EXCEPTION WHEN NO_DATA_FOUND THEN
      dbms_output.put_line('Unknown student'); RETURN;
    END;
    dbms_output.put_line('Transcript: '||reg_util_pkg.student_name(p_student_id));
    FOR r IN (SELECT c.course_code,c.course_name,c.credits,e.score,e.grade,e.status
              FROM enrollments e JOIN courses c ON c.course_id=e.course_id
              WHERE e.student_id=p_student_id ORDER BY c.course_code) LOOP
      dbms_output.put_line(r.course_code||' | '||r.course_name||' | '||r.credits||
        ' credits | '||NVL(TO_CHAR(r.score),'Not graded')||' | '||
        NVL(reg_util_pkg.letter_grade(r.score),'Not graded'));
      IF r.status=reg_constants_pkg.c_enrollment_active THEN
        v_credits:=v_credits+r.credits;
      END IF;
    END LOOP;
    dbms_output.put_line('GPA: '||NVL(TO_CHAR(v_gpa),'N/A')||
      ' | Active credits: '||v_credits||
      ' | Tuition: '||reg_util_pkg.format_rwf(tuition_for_student(p_student_id)));
  END;

  -- Purpose: report seats and grade distribution with nested cursors; department IN; R3,R6.
  PROCEDURE course_report(p_department IN VARCHAR2 DEFAULT NULL) IS
    CURSOR c_courses IS SELECT course_id,course_code,course_name
      FROM courses WHERE p_department IS NULL OR department=p_department
      ORDER BY course_code;
    CURSOR c_enrollments(p_id NUMBER) IS SELECT score FROM enrollments WHERE course_id=p_id;
    v_course c_courses%ROWTYPE;
    v_a NUMBER; v_b NUMBER; v_c NUMBER; v_d NUMBER; v_f NUMBER; v_ungraded NUMBER;
    v_letter VARCHAR2(1);
  BEGIN
    dbms_output.put_line('Course report: '||NVL(p_department,'All departments'));
    OPEN c_courses;
    LOOP
      FETCH c_courses INTO v_course; EXIT WHEN c_courses%NOTFOUND;
      v_a:=0;v_b:=0;v_c:=0;v_d:=0;v_f:=0;v_ungraded:=0;
      FOR r IN c_enrollments(v_course.course_id) LOOP
        v_letter:=reg_util_pkg.letter_grade(r.score);
        IF v_letter IS NULL THEN v_ungraded:=v_ungraded+1;
        ELSE
          CASE v_letter
            WHEN 'A' THEN v_a:=v_a+1;
            WHEN 'B' THEN v_b:=v_b+1;
            WHEN 'C' THEN v_c:=v_c+1;
            WHEN 'D' THEN v_d:=v_d+1;
            ELSE v_f:=v_f+1;
          END CASE;
        END IF;
      END LOOP;
      dbms_output.put_line(v_course.course_code||' '||v_course.course_name||
        ' | seats left '||reg_util_pkg.seats_left(v_course.course_id)||
        ' | A '||v_a||' B '||v_b||' C '||v_c||' D '||v_d||' F '||v_f||
        ' ungraded '||v_ungraded);
    END LOOP;
    CLOSE c_courses;
  END;
END report_pkg;
/
SHOW ERRORS PACKAGE BODY report_pkg
PROMPT === Tuition package comparison for 1001-1010 ===
SELECT s.student_id,report_pkg.tuition_for_student(s.student_id) AS package_tuition_rwf,
 NVL((SELECT SUM(c.credits)*150000 FROM enrollments e
      JOIN courses c ON c.course_id=e.course_id
      WHERE e.student_id=s.student_id AND e.status='Active'),0) AS baseline_tuition_rwf
FROM students s WHERE s.student_id BETWEEN 1001 AND 1010 ORDER BY s.student_id;
BEGIN
  report_pkg.student_transcript(1001);
  report_pkg.course_report('Computer Science');
END;
/
