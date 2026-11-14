SET SERVEROUTPUT ON SIZE UNLIMITED
SET TAB OFF

-- ===========================================
-- PROCEDURE: pr_log_action
-- Purpose : writes one row to REGISTRAR_LOG
-- Params  : p_action IN registrar_log.action%TYPE,
--           p_student_id IN registrar_log.student_id%TYPE,
--           p_course_id IN registrar_log.course_id%TYPE DEFAULT NULL,
--           p_details IN registrar_log.details%TYPE DEFAULT NULL
-- Returns : none
-- Rules   : R8
-- Author  : Qketzia Mpole | ID: 29027
-- ===========================================
CREATE OR REPLACE PROCEDURE pr_log_action (
  p_action     IN registrar_log.action%TYPE,
  p_student_id IN registrar_log.student_id%TYPE,
  p_course_id  IN registrar_log.course_id%TYPE DEFAULT NULL,
  p_details    IN registrar_log.details%TYPE DEFAULT NULL
) IS
BEGIN
  INSERT INTO registrar_log (log_id, action, student_id, course_id, details)
  VALUES (registrar_log_seq.NEXTVAL, p_action, p_student_id, p_course_id, p_details);
END;
/

-- ===========================================
-- PROCEDURE: pr_round_score
-- Purpose : rounds a score to the nearest 0.5
-- Params  : p_score IN OUT NUMBER
-- Returns : none (the rounded value is returned in p_score)
-- Rules   : R5
-- Author  : Qketzia Mpole | ID: 29027
-- ===========================================
CREATE OR REPLACE PROCEDURE pr_round_score (
  p_score IN OUT NUMBER
) IS
BEGIN
  p_score := ROUND(p_score * 2) / 2;
END;
/

-- ===========================================
-- PROCEDURE: pr_enroll_student
-- Purpose : enrolls a student in a course when all rules pass
-- Params  : p_student_id IN students.student_id%TYPE,
--           p_course_id IN courses.course_id%TYPE,
--           p_message OUT VARCHAR2
-- Returns : none (result message is returned in p_message)
-- Rules   : R1, R2, R3, R4, R8
-- Author  : Qketzia Mpole | ID: 29027
-- ===========================================
CREATE OR REPLACE PROCEDURE pr_enroll_student (
  p_student_id IN students.student_id%TYPE,
  p_course_id  IN courses.course_id%TYPE,
  p_message    OUT VARCHAR2
) IS
  v_decision VARCHAR2(30);
  v_name     VARCHAR2(120);
  v_code     courses.course_code%TYPE;
BEGIN
  v_decision := fn_can_enroll(p_student_id, p_course_id);

  IF v_decision = 'OK' THEN
    v_name := fn_student_name(p_student_id);

    SELECT course_code
    INTO   v_code
    FROM   courses
    WHERE  course_id = p_course_id;

    BEGIN
      INSERT INTO enrollments (enrollment_id, student_id, course_id, enrollment_date, status)
      VALUES (enrollment_seq.NEXTVAL, p_student_id, p_course_id, SYSDATE, 'Active');

      pr_log_action('ENROLL', p_student_id, p_course_id,
                    v_name || ' enrolled in ' || v_code);

      p_message := 'Enrolled: ' || v_name || ' in ' || v_code;
    EXCEPTION
      WHEN DUP_VAL_ON_INDEX THEN
        pr_log_action('ENROLL_REJECTED', p_student_id, p_course_id, 'ALREADY ENROLLED');
        p_message := 'Rejected: ALREADY ENROLLED';
      WHEN OTHERS THEN
        pr_log_action('ENROLL_REJECTED', p_student_id, p_course_id, SUBSTR(SQLERRM, 1, 400));
        p_message := 'Rejected: ' || SUBSTR(SQLERRM, 1, 200);
    END;
  ELSE
    pr_log_action('ENROLL_REJECTED', p_student_id, p_course_id, v_decision);
    p_message := 'Rejected: ' || v_decision;
  END IF;
END;
/

-- ===========================================
-- PROCEDURE: pr_record_score
-- Purpose : stores a valid score and its letter grade
-- Params  : p_enrollment_id IN enrollments.enrollment_id%TYPE,
--           p_score IN enrollments.score%TYPE,
--           p_message OUT VARCHAR2
-- Returns : none (result message is returned in p_message)
-- Rules   : R5, R6, R8
-- Author  : Qketzia Mpole | ID: 29027
-- ===========================================
CREATE OR REPLACE PROCEDURE pr_record_score (
  p_enrollment_id IN enrollments.enrollment_id%TYPE,
  p_score         IN enrollments.score%TYPE,
  p_message       OUT VARCHAR2
) IS
  v_student_id enrollments.student_id%TYPE;
  v_course_id  enrollments.course_id%TYPE;
  v_old_score  enrollments.score%TYPE;
  v_new_score  enrollments.score%TYPE;
  v_grade      enrollments.grade%TYPE;
BEGIN
  SELECT (SELECT student_id FROM enrollments WHERE enrollment_id = p_enrollment_id),
         (SELECT course_id FROM enrollments WHERE enrollment_id = p_enrollment_id),
         (SELECT score FROM enrollments WHERE enrollment_id = p_enrollment_id)
  INTO   v_student_id, v_course_id, v_old_score
  FROM   dual;

  IF p_score IS NULL OR p_score < 0 OR p_score > 100 THEN
    pr_log_action('SCORE_REJECTED', v_student_id, v_course_id,
                  'Enrollment ' || p_enrollment_id || ': attempted score ' ||
                  NVL(TO_CHAR(p_score), 'NULL') || ' is outside 0-100');

    p_message := 'Rejected: score must be between 0 and 100';
    RETURN;
  END IF;

  v_new_score := p_score;
  pr_round_score(v_new_score);
  v_grade := fn_letter_grade(v_new_score);

  UPDATE enrollments
  SET    score = v_new_score,
         grade = v_grade
  WHERE  enrollment_id = p_enrollment_id;

  IF SQL%ROWCOUNT = 0 THEN
    pr_log_action('SCORE_REJECTED', v_student_id, v_course_id,
                  'Enrollment ' || p_enrollment_id || ' not found; attempted score ' ||
                  v_new_score);

    p_message := 'Rejected: enrollment not found';
    RETURN;
  END IF;

  pr_log_action('SCORE', v_student_id, v_course_id,
                'Enrollment ' || p_enrollment_id || ': old score ' ||
                NVL(TO_CHAR(v_old_score), 'none') || ' -> new score ' ||
                v_new_score || ' (' || v_grade || ')');

  p_message := 'Score saved: ' || v_new_score || ' (' || v_grade || ')';
END;
/

-- ===========================================
-- PROCEDURE: pr_recalculate_gpa
-- Purpose : recalculates one student's GPA from graded scores
-- Params  : p_student_id IN students.student_id%TYPE,
--           p_old_gpa OUT students.gpa%TYPE,
--           p_new_gpa OUT students.gpa%TYPE
-- Returns : none (old and new GPA are returned in the OUT parameters)
-- Rules   : R7, R8
-- Author  : Qketzia Mpole | ID: 29027
-- ===========================================
CREATE OR REPLACE PROCEDURE pr_recalculate_gpa (
  p_student_id IN students.student_id%TYPE,
  p_old_gpa    OUT students.gpa%TYPE,
  p_new_gpa    OUT students.gpa%TYPE
) IS
  v_old_gpa students.gpa%TYPE;
  v_average NUMBER;
  v_new_gpa students.gpa%TYPE;
BEGIN
  BEGIN
    SELECT gpa
    INTO   v_old_gpa
    FROM   students
    WHERE  student_id = p_student_id;
  EXCEPTION
    WHEN NO_DATA_FOUND THEN
      p_old_gpa := NULL;
      p_new_gpa := NULL;
      RETURN;
  END;

  p_old_gpa := v_old_gpa;
  v_average := fn_student_average(p_student_id);

  IF v_average IS NULL THEN
    p_new_gpa := v_old_gpa;
    RETURN;
  END IF;

  v_new_gpa := ROUND(LEAST(v_average / 25, 4), 2);
  p_new_gpa := v_new_gpa;

  IF v_old_gpa IS NULL OR v_new_gpa <> v_old_gpa THEN
    UPDATE students
    SET    gpa = v_new_gpa
    WHERE  student_id = p_student_id;

    pr_log_action('GPA_UPDATE', p_student_id, NULL,
                  'GPA ' || NVL(TO_CHAR(v_old_gpa), 'none') || ' -> ' || v_new_gpa);
  END IF;
END;
/

-- ===========================================
-- PROCEDURE: pr_recalculate_all_gpas
-- Purpose : recalculates GPAs for all Active students
-- Params  : p_min_graded IN NUMBER DEFAULT 1,
--           p_changed OUT NUMBER,
--           p_unchanged OUT NUMBER
-- Returns : none (counts are returned in the OUT parameters)
-- Rules   : R7, R8
-- Author  : Qketzia Mpole | ID: 29027
-- ===========================================
CREATE OR REPLACE PROCEDURE pr_recalculate_all_gpas (
  p_min_graded IN NUMBER DEFAULT 1,
  p_changed    OUT NUMBER,
  p_unchanged  OUT NUMBER
) IS
  CURSOR c_students IS
    SELECT student_id
    FROM   students
    WHERE  status = 'Active';

  v_graded  PLS_INTEGER;
  v_old_gpa students.gpa%TYPE;
  v_new_gpa students.gpa%TYPE;
BEGIN
  p_changed := 0;
  p_unchanged := 0;

  FOR r_student IN c_students LOOP
    SELECT COUNT(*)
    INTO   v_graded
    FROM   enrollments
    WHERE  student_id = r_student.student_id
      AND  score IS NOT NULL;

    IF v_graded >= NVL(p_min_graded, 1) THEN
      pr_recalculate_gpa(r_student.student_id, v_old_gpa, v_new_gpa);

      IF (v_old_gpa IS NULL AND v_new_gpa IS NOT NULL)
         OR (v_old_gpa IS NOT NULL AND v_new_gpa IS NOT NULL AND v_old_gpa <> v_new_gpa) THEN
        p_changed := p_changed + 1;
      ELSE
        p_unchanged := p_unchanged + 1;
      END IF;
    END IF;
  END LOOP;
END;
/

-- ===========================================
-- PROCEDURE: pr_course_report
-- Purpose : prints a per-course report with grades and seats
-- Params  : p_department IN courses.department%TYPE DEFAULT NULL
-- Returns : none
-- Rules   : R3, R6
-- Author  : Qketzia Mpole | ID: 29027
-- ===========================================
CREATE OR REPLACE PROCEDURE pr_course_report (
  p_department IN courses.department%TYPE DEFAULT NULL
) IS
  CURSOR c_courses IS
    SELECT course_id, course_code, course_name, instructor
    FROM   courses
    WHERE  p_department IS NULL OR department = p_department
    ORDER  BY course_code;

  CURSOR c_enrollments (p_course_id courses.course_id%TYPE) IS
    SELECT score
    FROM   enrollments
    WHERE  course_id = p_course_id;

  r_course c_courses%ROWTYPE;
  r_enroll c_enrollments%ROWTYPE;

  v_graded       PLS_INTEGER;
  v_sum          NUMBER;
  v_average      NUMBER;
  v_a            PLS_INTEGER;
  v_b            PLS_INTEGER;
  v_c            PLS_INTEGER;
  v_d            PLS_INTEGER;
  v_f            PLS_INTEGER;
  v_courses      PLS_INTEGER := 0;
  v_total_graded PLS_INTEGER := 0;
  v_total_sum    NUMBER := 0;
  v_total_a      PLS_INTEGER := 0;
  v_total_b      PLS_INTEGER := 0;
  v_total_c      PLS_INTEGER := 0;
  v_total_d      PLS_INTEGER := 0;
  v_total_f      PLS_INTEGER := 0;
BEGIN
  OPEN c_courses;

  LOOP
    FETCH c_courses INTO r_course;
    EXIT WHEN c_courses%NOTFOUND;

    v_graded := 0;
    v_sum := 0;
    v_a := 0;
    v_b := 0;
    v_c := 0;
    v_d := 0;
    v_f := 0;

    OPEN c_enrollments(r_course.course_id);

    LOOP
      FETCH c_enrollments INTO r_enroll;
      EXIT WHEN c_enrollments%NOTFOUND;

      IF r_enroll.score IS NOT NULL THEN
        v_graded := v_graded + 1;
        v_sum := v_sum + r_enroll.score;

        CASE fn_letter_grade(r_enroll.score)
          WHEN 'A' THEN v_a := v_a + 1;
          WHEN 'B' THEN v_b := v_b + 1;
          WHEN 'C' THEN v_c := v_c + 1;
          WHEN 'D' THEN v_d := v_d + 1;
          WHEN 'F' THEN v_f := v_f + 1;
          ELSE NULL;
        END CASE;
      END IF;
    END LOOP;

    CLOSE c_enrollments;

    v_average := CASE
                   WHEN v_graded = 0 THEN NULL
                   ELSE ROUND(v_sum / v_graded, 1)
                 END;

    DBMS_OUTPUT.PUT_LINE(
      RPAD(r_course.course_code, 9) || ' ' ||
      RPAD(r_course.course_name, 32) || ' | ' ||
      RPAD(NVL(r_course.instructor, 'No instructor'), 18) || ' | seats left: ' ||
      LPAD(fn_seats_left(r_course.course_id), 3) || ' | graded: ' ||
      LPAD(v_graded, 2) || ' | avg: ' ||
      RPAD(NVL(TO_CHAR(v_average, 'FM990.0'), 'n/a'), 5) || ' | A:' ||
      v_a || ' B:' || v_b || ' C:' || v_c || ' D:' || v_d || ' F:' || v_f
    );

    v_courses := v_courses + 1;
    v_total_graded := v_total_graded + v_graded;
    v_total_sum := v_total_sum + v_sum;
    v_total_a := v_total_a + v_a;
    v_total_b := v_total_b + v_b;
    v_total_c := v_total_c + v_c;
    v_total_d := v_total_d + v_d;
    v_total_f := v_total_f + v_f;
  END LOOP;

  CLOSE c_courses;

  v_average := CASE
                 WHEN v_total_graded = 0 THEN NULL
                 ELSE ROUND(v_total_sum / v_total_graded, 1)
               END;

  DBMS_OUTPUT.PUT_LINE(
    'TOTAL ' || RPAD(NVL(p_department, 'ALL DEPARTMENTS'), 20) || ' | courses: ' ||
    v_courses || ' | graded: ' || v_total_graded || ' | avg: ' ||
    NVL(TO_CHAR(v_average, 'FM990.0'), 'n/a') || ' | A:' ||
    v_total_a || ' B:' || v_total_b || ' C:' || v_total_c || ' D:' ||
    v_total_d || ' F:' || v_total_f
  );
EXCEPTION
  WHEN OTHERS THEN
    IF c_courses%ISOPEN THEN
      CLOSE c_courses;
    END IF;

    IF c_enrollments%ISOPEN THEN
      CLOSE c_enrollments;
    END IF;

    RAISE;
END;
/

DECLARE
  v_score NUMBER := 87.3;
BEGIN
  DBMS_OUTPUT.PUT_LINE('Before pr_round_score: ' || v_score);
  pr_round_score(v_score);
  DBMS_OUTPUT.PUT_LINE('After  pr_round_score: ' || v_score);
END;
/
