-- ===================================
-- PACKAGE : report_pkg
-- Purpose : Phase 4 - Updated with audit_report
-- Author  : Uwase Quesie | ID: 29208
-- ===================================
CREATE OR REPLACE PACKAGE report_pkg IS
  FUNCTION tuition_for_student(p_student_id NUMBER) RETURN NUMBER;
  FUNCTION tuition_for_credits(p_credits NUMBER)   RETURN NUMBER;
  PROCEDURE student_transcript(p_student_id IN NUMBER);
  PROCEDURE course_report(p_department IN VARCHAR2 DEFAULT NULL);
  PROCEDURE audit_report(p_since IN TIMESTAMP DEFAULT TRUNC(SYSTIMESTAMP));
END report_pkg;
/
CREATE OR REPLACE PACKAGE BODY report_pkg IS

  FUNCTION tuition_for_credits(p_credits NUMBER) RETURN NUMBER IS
  BEGIN
    RETURN NVL(p_credits,0) * reg_constants_pkg.c_tuition_per_credit;
  END tuition_for_credits;

  FUNCTION tuition_for_student(p_student_id NUMBER) RETURN NUMBER IS
    v_credits NUMBER;
  BEGIN
    SELECT NVL(SUM(c.credits),0) INTO v_credits
      FROM enrollments e JOIN courses c ON c.course_id = e.course_id
     WHERE e.student_id = p_student_id AND e.status = reg_constants_pkg.c_status_active;
    RETURN tuition_for_credits(v_credits);
  END tuition_for_student;

  PROCEDURE student_transcript(p_student_id IN NUMBER) IS
    v_gpa NUMBER;
  BEGIN
    DBMS_OUTPUT.PUT_LINE('--- Transcript for Student ID: ' || p_student_id || ' ---');
    FOR r IN (SELECT c.course_code, c.course_name, c.credits, e.score, e.grade
                FROM enrollments e JOIN courses c ON c.course_id = e.course_id
               WHERE e.student_id = p_student_id ORDER BY c.course_code) LOOP
      DBMS_OUTPUT.PUT_LINE(RPAD(r.course_code, 10) || RPAD(r.course_name, 30) || LPAD(r.credits, 3) || '  ' || NVL(TO_CHAR(r.score), 'Not graded') || '  ' || NVL(r.grade, '-'));
    END LOOP;
    SELECT gpa INTO v_gpa FROM students WHERE student_id = p_student_id;
    DBMS_OUTPUT.PUT_LINE('GPA: ' || v_gpa);
    DBMS_OUTPUT.PUT_LINE('Total Tuition: ' || reg_util_pkg.format_rwf(tuition_for_student(p_student_id)));
  END student_transcript;

  PROCEDURE course_report(p_department IN VARCHAR2 DEFAULT NULL) IS
    CURSOR c_courses IS
      SELECT c.course_id, c.course_code, c.course_name
        FROM courses c JOIN departments d ON d.department_id = c.department_id
       WHERE p_department IS NULL OR d.department_name = p_department ORDER BY c.course_code;
    CURSOR c_enr(p_course_id NUMBER) IS
      SELECT score FROM enrollments WHERE course_id = p_course_id AND status = reg_constants_pkg.c_status_active;
    v_a NUMBER; v_b NUMBER; v_c NUMBER; v_d NUMBER; v_f NUMBER; v_u NUMBER;
    v_course_rec c_courses%ROWTYPE;
  BEGIN
    DBMS_OUTPUT.PUT_LINE('--- Course Report for Department: ' || NVL(p_department, 'All') || ' ---');
    OPEN c_courses;
    LOOP
      FETCH c_courses INTO v_course_rec; EXIT WHEN c_courses%NOTFOUND;
      v_a:=0; v_b:=0; v_c:=0; v_d:=0; v_f:=0; v_u:=0;
      FOR e IN c_enr(v_course_rec.course_id) LOOP
        CASE reg_util_pkg.letter_grade(e.score)
          WHEN 'A' THEN v_a:=v_a+1; WHEN 'B' THEN v_b:=v_b+1; WHEN 'C' THEN v_c:=v_c+1;
          WHEN 'D' THEN v_d:=v_d+1; WHEN 'F' THEN v_f:=v_f+1; ELSE v_u:=v_u+1;
        END CASE;
      END LOOP;
      DBMS_OUTPUT.PUT_LINE(RPAD(v_course_rec.course_code, 10) || ' Seats Left: ' || LPAD(reg_util_pkg.seats_left(v_course_rec.course_id), 2) || ' | A=' || v_a || ' B=' || v_b || ' C=' || v_c || ' D=' || v_d || ' F=' || v_f || ' Ungraded=' || v_u);
    END LOOP;
    CLOSE c_courses;
  END course_report;

  PROCEDURE audit_report(p_since IN TIMESTAMP DEFAULT TRUNC(SYSTIMESTAMP)) IS
    CURSOR c_outer IS
      SELECT DISTINCT enrollment_id, student_id, course_id FROM enrollment_audit WHERE changed_at >= p_since;
    CURSOR c_inner(p_id NUMBER) IS
      SELECT action, old_score, new_score, old_grade, new_grade, changed_by, changed_at
        FROM enrollment_audit WHERE enrollment_id = p_id AND changed_at >= p_since ORDER BY changed_at;
    v_student_name VARCHAR2(100);
    v_course_code  VARCHAR2(20);
    v_ins NUMBER := 0; v_upd NUMBER := 0; v_del NUMBER := 0;
  BEGIN
    FOR r_outer IN c_outer LOOP
      SELECT s.first_name || ' ' || s.last_name, c.course_code INTO v_student_name, v_course_code
        FROM students s, courses c WHERE s.student_id = r_outer.student_id AND c.course_id = r_outer.course_id;
      DBMS_OUTPUT.PUT_LINE('Enrollment ' || r_outer.enrollment_id || ' | ' || v_student_name || ' | ' || v_course_code);
      FOR r_inner IN c_inner(r_outer.enrollment_id) LOOP
        IF r_inner.action = 'I' THEN v_ins := v_ins + 1;
        ELSIF r_inner.action = 'U' THEN v_upd := v_upd + 1;
        ELSIF r_inner.action = 'D' THEN v_del := v_del + 1;
        END IF;
        DBMS_OUTPUT.PUT_LINE(r_inner.action || ' | score ' || NVL(TO_CHAR(r_inner.old_score),'NULL') || ' -> ' || NVL(TO_CHAR(r_inner.new_score),'NULL') || ' | grade ' || NVL(r_inner.old_grade,'NULL') || ' -> ' || NVL(r_inner.new_grade,'NULL') || ' | by ' || r_inner.changed_by || ' at ' || TO_CHAR(r_inner.changed_at, 'HH24:MI:SS'));
      END LOOP;
    END LOOP;
    DBMS_OUTPUT.PUT_LINE('Summary: ' || v_ins || ' inserts, ' || v_upd || ' updates, ' || v_del || ' deletes.');
  END audit_report;

END report_pkg;
/