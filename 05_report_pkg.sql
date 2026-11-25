-- ===================================
-- PACKAGE : report_pkg
-- Purpose : reports and tuition (R10)
-- Public  : tuition_for_student, tuition_for_credits,
--           student_transcript, course_report
-- ===================================
CREATE OR REPLACE PACKAGE report_pkg IS
   FUNCTION tuition_for_student(p_student_id NUMBER) RETURN NUMBER;
   FUNCTION tuition_for_credits(p_credits NUMBER) RETURN NUMBER;
   PROCEDURE student_transcript(p_student_id IN NUMBER);
   PROCEDURE course_report(p_department IN VARCHAR2 DEFAULT NULL);
END report_pkg;
/

CREATE OR REPLACE PACKAGE BODY report_pkg IS

   -- ===================================
   -- PUBLIC: tuition_for_credits
   -- Applies the rate constant (R10)
   -- ===================================
   FUNCTION tuition_for_credits(p_credits NUMBER) RETURN NUMBER IS
   BEGIN
      RETURN NVL(p_credits,0) * reg_constants_pkg.c_tuition_per_credit;
   END;

   -- ===================================
   -- PUBLIC: tuition_for_student
   -- Calculates for a specific student (R10)
   -- ===================================
   FUNCTION tuition_for_student(p_student_id NUMBER) RETURN NUMBER IS
      v_credits NUMBER;
   BEGIN
      SELECT NVL(SUM(c.credits),0) INTO v_credits
        FROM enrollments e
        JOIN courses c ON c.course_id = e.course_id
       WHERE e.student_id = p_student_id
         AND e.status = reg_constants_pkg.c_status_active;
      RETURN tuition_for_credits(v_credits);
   END;

   -- ===================================
   -- PUBLIC: student_transcript
   -- Cursor FOR loop to print a transcript
   -- ===================================
   PROCEDURE student_transcript(p_student_id IN NUMBER) IS
      v_gpa    students.gpa%TYPE;
      v_creds  NUMBER := 0;
      v_score  VARCHAR2(20);
   BEGIN
      DBMS_OUTPUT.PUT_LINE('--- Transcript for ' ||
                           reg_util_pkg.student_name(p_student_id) || ' ---');
      FOR r IN (SELECT c.course_code, c.course_name, c.credits, e.score
                  FROM enrollments e JOIN courses c ON c.course_id = e.course_id
                 WHERE e.student_id = p_student_id
                 ORDER BY c.course_code) LOOP
         v_score := NVL(TO_CHAR(r.score),'Not graded');
         DBMS_OUTPUT.PUT_LINE(RPAD(r.course_code,8) || ' ' ||
                              RPAD(r.course_name,30) || ' ' ||
                              LPAD(r.credits,2) || 'cr  ' ||
                              RPAD(v_score,10) || ' ' ||
                              NVL(reg_util_pkg.letter_grade(r.score),'-'));
         v_creds := v_creds + r.credits;
      END LOOP;
      SELECT NVL(gpa,0) INTO v_gpa FROM students WHERE student_id = p_student_id;
      DBMS_OUTPUT.PUT_LINE('GPA: ' || v_gpa);
      DBMS_OUTPUT.PUT_LINE('Total credits: ' || v_creds);
      DBMS_OUTPUT.PUT_LINE('Tuition: ' || reg_util_pkg.format_rwf(tuition_for_credits(v_creds)));
   END;

   -- ===================================
   -- PUBLIC: course_report
   -- Explicit cursor loops for course stats
   -- ===================================
   PROCEDURE course_report(p_department IN VARCHAR2 DEFAULT NULL) IS
      CURSOR c_outer IS
         SELECT c.course_id, c.course_code, c.max_students
           FROM courses c
          WHERE p_department IS NULL OR c.department = p_department
          ORDER BY c.course_code;
      CURSOR c_inner(p_cid NUMBER) IS
         SELECT score FROM enrollments WHERE course_id = p_cid;
      v_cnt   NUMBER;
      v_a     NUMBER;
      v_b     NUMBER;
      v_c     NUMBER;
      v_d     NUMBER;
      v_f     NUMBER;
      v_ungr  NUMBER;
      v_grade VARCHAR2(2);
   BEGIN
      FOR co IN c_outer LOOP
         v_a:=0; v_b:=0; v_c:=0; v_d:=0; v_f:=0; v_ungr:=0;
         OPEN c_inner(co.course_id);
         LOOP
            FETCH c_inner INTO v_cnt;
            EXIT WHEN c_inner%NOTFOUND;
            v_grade := reg_util_pkg.letter_grade(v_cnt);
            IF v_grade IS NULL THEN v_ungr:=v_ungr+1;
            ELSIF v_grade='A' THEN v_a:=v_a+1;
            ELSIF v_grade='B' THEN v_b:=v_b+1;
            ELSIF v_grade='C' THEN v_c:=v_c+1;
            ELSIF v_grade='D' THEN v_d:=v_d+1;
            ELSE v_f:=v_f+1;
            END IF;
         END LOOP;
         CLOSE c_inner;
         DBMS_OUTPUT.PUT_LINE(RPAD(co.course_code,8) ||
            ' seats left: ' || reg_util_pkg.seats_left(co.course_id) ||
            ' | A:'||v_a||' B:'||v_b||' C:'||v_c||' D:'||v_d||' F:'||v_f||
            ' ungraded:'||v_ungr);
      END LOOP;
   END course_report;

END report_pkg;
/
SELECT s.student_id,
       report_pkg.tuition_for_student(s.student_id) AS pkg_tuition
  FROM students s WHERE s.student_id BETWEEN 1001 AND 1010
 ORDER BY s.student_id;
 SET SERVEROUTPUT ON;
BEGIN
   report_pkg.student_transcript(1001);
END;
/
SET SERVEROUTPUT ON;
BEGIN
   report_pkg.course_report('Computer Science');
END;
/
