CREATE OR REPLACE PACKAGE report_pkg IS
   FUNCTION tuition_for_credits(p_credits IN NUMBER) RETURN NUMBER;
   FUNCTION tuition_for_student(p_student_id IN NUMBER) RETURN NUMBER;
   PROCEDURE student_transcript(p_student_id IN NUMBER);
   PROCEDURE course_report(p_department IN VARCHAR2 DEFAULT NULL);
END report_pkg;
/
SHOW ERRORS PACKAGE report_pkg

CREATE OR REPLACE PACKAGE BODY report_pkg IS

   FUNCTION active_credits_total(p_student_id IN NUMBER) RETURN NUMBER IS
      v_sum NUMBER;
   BEGIN
      SELECT NVL(SUM(c.credits), 0)
        INTO v_sum
        FROM enrollments e
        JOIN courses c ON c.course_id = e.course_id
       WHERE e.student_id = p_student_id
         AND e.status     = reg_constants_pkg.c_status_active;
      RETURN v_sum;
   END active_credits_total;

   FUNCTION tuition_for_credits(p_credits IN NUMBER) RETURN NUMBER IS
   BEGIN
      RETURN NVL(p_credits, 0) * reg_constants_pkg.c_tuition_per_credit;
   END tuition_for_credits;

   FUNCTION tuition_for_student(p_student_id IN NUMBER) RETURN NUMBER IS
   BEGIN
      RETURN tuition_for_credits(active_credits_total(p_student_id));
   END tuition_for_student;

   PROCEDURE student_transcript(p_student_id IN NUMBER) IS
      v_stu_name VARCHAR2(240);
      v_stu_gpa  students.gpa%TYPE;
      v_row_cnt  PLS_INTEGER := 0;
      v_due      NUMBER;
   BEGIN
      SELECT first_name || ' ' || last_name, gpa
        INTO v_stu_name, v_stu_gpa
        FROM students
       WHERE student_id = p_student_id;

      DBMS_OUTPUT.PUT_LINE('Student Record: ' || v_stu_name || ' [ID: ' || p_student_id || ']');
      DBMS_OUTPUT.PUT_LINE('----------------------------------------------------------------');

      FOR item IN (
         SELECT c.course_code,
                c.course_name,
                c.credits,
                e.score,
                e.grade
           FROM enrollments e
           JOIN courses c ON c.course_id = e.course_id
          WHERE e.student_id = p_student_id
          ORDER BY c.course_code
      ) LOOP
         v_row_cnt := v_row_cnt + 1;
         DBMS_OUTPUT.PUT_LINE(
            RPAD(item.course_code, 9)
            || RPAD(item.course_name, 31)
            || LPAD(item.credits, 2) || ' cr  '
            || RPAD(NVL(TO_CHAR(item.score, 'FM990.0'), 'Pending'), 9)
            || 'Grade: ' || NVL(item.grade, '-')
         );
      END LOOP;

      IF v_row_cnt = 0 THEN
         DBMS_OUTPUT.PUT_LINE('No course enrollments on file.');
      END IF;

      v_due := tuition_for_student(p_student_id);
      DBMS_OUTPUT.PUT_LINE('----------------------------------------------------------------');
      DBMS_OUTPUT.PUT_LINE('Current GPA    : ' || NVL(TO_CHAR(v_stu_gpa, 'FM0.00'), 'N/A'));
      DBMS_OUTPUT.PUT_LINE('Active Credits : ' || active_credits_total(p_student_id));
      DBMS_OUTPUT.PUT_LINE('Tuition Due    : ' || reg_util_pkg.format_rwf(v_due));
   EXCEPTION
      WHEN NO_DATA_FOUND THEN
         DBMS_OUTPUT.PUT_LINE('No student found with ID ' || p_student_id);
   END student_transcript;

   PROCEDURE course_report(p_department IN VARCHAR2 DEFAULT NULL) IS
      CURSOR cur_scores(p_cid NUMBER) IS
         SELECT score
           FROM enrollments
          WHERE course_id = p_cid;

      v_sc        enrollments.score%TYPE;
      v_ltr_grade VARCHAR2(2);
      cnt_a       PLS_INTEGER;
      cnt_b       PLS_INTEGER;
      cnt_c       PLS_INTEGER;
      cnt_d       PLS_INTEGER;
      cnt_f       PLS_INTEGER;
      cnt_na      PLS_INTEGER;
      cnt_rows    PLS_INTEGER;
      v_dept_cnt  PLS_INTEGER := 0;
   BEGIN
      DBMS_OUTPUT.PUT_LINE('Department Summary: ' || NVL(p_department, 'ALL DEPARTMENTS'));
      DBMS_OUTPUT.PUT_LINE('================================================================');

      FOR crs IN (
         SELECT course_id, course_code, course_name, department, max_students
           FROM courses
          WHERE p_department IS NULL OR department = p_department
          ORDER BY department, course_code
      ) LOOP
         v_dept_cnt := v_dept_cnt + 1;
         cnt_a := 0; cnt_b := 0; cnt_c := 0; cnt_d := 0; cnt_f := 0; cnt_na := 0;
         cnt_rows := 0;

         OPEN cur_scores(crs.course_id);
         LOOP
            FETCH cur_scores INTO v_sc;
            EXIT WHEN cur_scores%NOTFOUND;
            cnt_rows := cnt_rows + 1;

            IF v_sc IS NULL THEN
               cnt_na := cnt_na + 1;
            ELSE
               v_ltr_grade := reg_util_pkg.letter_grade(v_sc);
               IF v_ltr_grade = 'A' THEN
                  cnt_a := cnt_a + 1;
               ELSIF v_ltr_grade = 'B' THEN
                  cnt_b := cnt_b + 1;
               ELSIF v_ltr_grade = 'C' THEN
                  cnt_c := cnt_c + 1;
               ELSIF v_ltr_grade = 'D' THEN
                  cnt_d := cnt_d + 1;
               ELSE
                  cnt_f := cnt_f + 1;
               END IF;
            END IF;
         END LOOP;
         CLOSE cur_scores;

         DBMS_OUTPUT.PUT_LINE(
            crs.course_code || ' | ' || crs.course_name || ' (' || crs.department || ')'
         );
         DBMS_OUTPUT.PUT_LINE(
            '   Enrolled=' || cnt_rows
            || ', Cap=' || crs.max_students
            || ', Remaining=' || reg_util_pkg.seats_left(crs.course_id)
         );
         DBMS_OUTPUT.PUT_LINE(
            '   Breakdown -> A:' || cnt_a || ' B:' || cnt_b || ' C:' || cnt_c
            || ' D:' || cnt_d || ' F:' || cnt_f || ' Ungraded:' || cnt_na
         );
      END LOOP;

      IF v_dept_cnt = 0 THEN
         DBMS_OUTPUT.PUT_LINE('No matching courses for department: ' || p_department);
      END IF;
   EXCEPTION
      WHEN OTHERS THEN
         IF cur_scores%ISOPEN THEN
            CLOSE cur_scores;
         END IF;
         RAISE;
   END course_report;

END report_pkg;
/
SHOW ERRORS PACKAGE BODY report_pkg
