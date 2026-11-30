-- ===========================================
-- PACKAGE : report_pkg
-- Purpose : tuition calculation and printed reports (R10, R6, R3)
-- Public  : tuition_for_credits, tuition_for_student,
--           student_transcript, course_report
-- Private : none
-- Author  : NIYOYITA Larissa Daniella | ID: 29556
-- ===========================================
CREATE OR REPLACE PACKAGE report_pkg IS

   -- R10: tuition for a number of credits (rate from reg_constants_pkg)
   FUNCTION tuition_for_credits(p_credits NUMBER) RETURN NUMBER;

   -- R10: tuition for a student's Active enrollments (calls the one above)
   FUNCTION tuition_for_student(p_student_id NUMBER) RETURN NUMBER;

   -- one line per enrollment, then GPA, credits and tuition
   PROCEDURE student_transcript(p_student_id IN NUMBER);

   -- per-course seats left and grade distribution
   PROCEDURE course_report(p_department IN VARCHAR2 DEFAULT NULL);

END report_pkg;
/
SHOW ERRORS PACKAGE report_pkg

CREATE OR REPLACE PACKAGE BODY report_pkg IS

   -- -----------------------------------------
   -- tuition_for_credits
   -- Purpose : credits * tuition rate
   -- Params  : p_credits (IN), NULL treated as 0
   -- Rules   : R10 (rate from reg_constants_pkg)
   -- -----------------------------------------
   FUNCTION tuition_for_credits(p_credits NUMBER) RETURN NUMBER IS
   BEGIN
      RETURN NVL(p_credits, 0) * reg_constants_pkg.c_tuition_per_credit;
   END tuition_for_credits;

   -- -----------------------------------------
   -- tuition_for_student
   -- Purpose : tuition over the student's Active enrollments
   -- Params  : p_student_id (IN)
   -- Rules   : R10; calls tuition_for_credits; no DML
   -- -----------------------------------------
   FUNCTION tuition_for_student(p_student_id NUMBER) RETURN NUMBER IS
      v_credits NUMBER;
   BEGIN
      SELECT NVL(SUM(c.credits), 0)
        INTO v_credits
        FROM enrollments e
        JOIN courses c ON c.course_id = e.course_id
       WHERE e.student_id = p_student_id
         AND e.status     = reg_constants_pkg.c_status_active;

      RETURN tuition_for_credits(v_credits);
   END tuition_for_student;

   -- -----------------------------------------
   -- student_transcript
   -- Purpose : print one line per enrollment, then GPA,
   --           total Active credits and tuition
   -- Params  : p_student_id (IN)
   -- Rules   : R6 (grade via letter_grade), R10 (Active credits)
   -- -----------------------------------------
   PROCEDURE student_transcript(p_student_id IN NUMBER) IS
      v_gpa    students.gpa%TYPE;
      v_creds  NUMBER := 0;
      v_score  VARCHAR2(20);
   BEGIN
      BEGIN
         SELECT NVL(gpa, 0) INTO v_gpa
           FROM students
          WHERE student_id = p_student_id;
      EXCEPTION
         WHEN NO_DATA_FOUND THEN
            DBMS_OUTPUT.PUT_LINE('Transcript: student ' ||
                                 p_student_id || ' not found.');
            RETURN;
      END;

      DBMS_OUTPUT.PUT_LINE('--- Transcript for ' ||
                           reg_util_pkg.student_name(p_student_id) || ' ---');

      FOR r IN (SELECT c.course_code, c.course_name, c.credits,
                       e.score, e.status
                  FROM enrollments e
                  JOIN courses c ON c.course_id = e.course_id
                 WHERE e.student_id = p_student_id
                 ORDER BY c.course_code)
      LOOP
         v_score := NVL(TO_CHAR(r.score), 'Not graded');
         DBMS_OUTPUT.PUT_LINE(RPAD(r.course_code, 8) || ' ' ||
                              RPAD(r.course_name, 30) || ' ' ||
                              LPAD(r.credits, 2) || ' cr  ' ||
                              RPAD(v_score, 10) || ' ' ||
                              NVL(reg_util_pkg.letter_grade(r.score), '-'));
         IF r.status = reg_constants_pkg.c_status_active THEN
            v_creds := v_creds + r.credits;
         END IF;
      END LOOP;

      DBMS_OUTPUT.PUT_LINE('GPA                  : ' || v_gpa);
      DBMS_OUTPUT.PUT_LINE('Total credits (Active): ' || v_creds);
      DBMS_OUTPUT.PUT_LINE('Tuition              : ' ||
                           reg_util_pkg.format_rwf(tuition_for_credits(v_creds)));
   END student_transcript;

   -- -----------------------------------------
   -- course_report
   -- Purpose : per course, print seats left and grade distribution
   -- Params  : p_department (IN, DEFAULT NULL = all departments)
   -- Rules   : R3 (seats_left), R6 (letter_grade)
   -- Cursors : explicit outer cursor, inner cursor with a parameter
   -- -----------------------------------------
   PROCEDURE course_report(p_department IN VARCHAR2 DEFAULT NULL) IS
      CURSOR c_outer IS
         SELECT course_id, course_code
           FROM courses
          WHERE p_department IS NULL
             OR department = p_department
          ORDER BY course_code;

      CURSOR c_inner(p_cid NUMBER) IS
         SELECT score
           FROM enrollments
          WHERE course_id = p_cid;

      v_course  c_outer%ROWTYPE;
      v_score   enrollments.score%TYPE;
      v_grade   VARCHAR2(2);
      v_a PLS_INTEGER; v_b PLS_INTEGER; v_c PLS_INTEGER;
      v_d PLS_INTEGER; v_f PLS_INTEGER; v_ungraded PLS_INTEGER;
   BEGIN
      OPEN c_outer;
      LOOP
         FETCH c_outer INTO v_course;
         EXIT WHEN c_outer%NOTFOUND;

         v_a := 0; v_b := 0; v_c := 0; v_d := 0; v_f := 0; v_ungraded := 0;

         OPEN c_inner(v_course.course_id);
         LOOP
            FETCH c_inner INTO v_score;
            EXIT WHEN c_inner%NOTFOUND;

            v_grade := reg_util_pkg.letter_grade(v_score);
            CASE v_grade
               WHEN 'A' THEN v_a := v_a + 1;
               WHEN 'B' THEN v_b := v_b + 1;
               WHEN 'C' THEN v_c := v_c + 1;
               WHEN 'D' THEN v_d := v_d + 1;
               WHEN 'F' THEN v_f := v_f + 1;
               ELSE          v_ungraded := v_ungraded + 1;
            END CASE;
         END LOOP;
         CLOSE c_inner;

         DBMS_OUTPUT.PUT_LINE(RPAD(v_course.course_code, 8) ||
            ' seats left: ' ||
            LPAD(reg_util_pkg.seats_left(v_course.course_id), 3) ||
            ' | A:' || v_a || ' B:' || v_b || ' C:' || v_c ||
            ' D:' || v_d || ' F:' || v_f || ' ungraded:' || v_ungraded);
      END LOOP;
      CLOSE c_outer;
   END course_report;

END report_pkg;
/
SHOW ERRORS PACKAGE BODY report_pkg

SET SERVEROUTPUT ON
SET LINESIZE 200

PROMPT ===== 4.1 tuition_for_student vs Phase 0 baseline =====
SELECT s.student_id,
       report_pkg.tuition_for_student(s.student_id) AS pkg_tuition,
       (SELECT NVL(SUM(c.credits), 0) * 150000
          FROM enrollments e
          JOIN courses c ON c.course_id = e.course_id
         WHERE e.student_id = s.student_id
           AND e.status = 'Active')                  AS baseline_tuition,
       CASE WHEN report_pkg.tuition_for_student(s.student_id) =
                 (SELECT NVL(SUM(c.credits), 0) * 150000
                    FROM enrollments e
                    JOIN courses c ON c.course_id = e.course_id
                   WHERE e.student_id = s.student_id
                     AND e.status = 'Active')
            THEN 'MATCH' ELSE 'DIFF' END             AS check_result
  FROM students s
 WHERE s.student_id BETWEEN 1001 AND 1010
 ORDER BY s.student_id;

PROMPT ===== 4.2 student_transcript(1001) =====
BEGIN
   report_pkg.student_transcript(1001);
END;
/

PROMPT ===== 4.3 course_report(Computer Science) =====
BEGIN
   report_pkg.course_report('Computer Science');
END;
/