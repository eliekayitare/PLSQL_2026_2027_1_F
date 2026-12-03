-- ============================================================
-- INSY 8311 - Assignment 6 : Guarding the Registrar Data
-- File    : 05_report_pkg_audit.sql   (Phase 4)
-- Author  : Munezero Sandra | ID: 28759
-- Purpose : add audit_report to report_pkg (built in Assignment 5)
-- ============================================================
SET SERVEROUTPUT ON SIZE UNLIMITED

PROMPT === Subprograms currently in REPORT_PKG (they must still exist after this script) ===
SELECT procedure_name FROM user_procedures
 WHERE object_name = 'REPORT_PKG' AND procedure_name IS NOT NULL
 ORDER BY procedure_name;

CREATE OR REPLACE PACKAGE report_pkg IS
  FUNCTION  tuition_for_credits (p_credits    IN NUMBER) RETURN NUMBER;
  FUNCTION  tuition_for_student (p_student_id IN NUMBER) RETURN NUMBER;
  PROCEDURE student_transcript  (p_student_id IN NUMBER);
  PROCEDURE course_report       (p_department IN VARCHAR2 DEFAULT NULL);

  PROCEDURE audit_report(p_since IN TIMESTAMP DEFAULT TRUNC(SYSTIMESTAMP));
END report_pkg;
/

CREATE OR REPLACE PACKAGE BODY report_pkg IS

  -- ================= Assignment 5 code (unchanged) =================

  -- -----------------------------------------------------------------
  -- tuition_for_credits : credits * tuition rate. Read-only.
  -- Parameters : p_credits (IN NUMBER)
  -- Rules      : R10 (rate comes from reg_constants_pkg)
  -- -----------------------------------------------------------------
  FUNCTION tuition_for_credits (p_credits IN NUMBER) RETURN NUMBER IS
  BEGIN
    RETURN NVL(p_credits, 0) * reg_constants_pkg.c_tuition_per_credit;
  END tuition_for_credits;

  -- -----------------------------------------------------------------
  -- tuition_for_student : credits of the student's Active enrollments,
  -- priced by calling tuition_for_credits. 0 when nothing is enrolled.
  -- Parameters : p_student_id (IN NUMBER)
  -- Rules      : R10
  -- -----------------------------------------------------------------
  FUNCTION tuition_for_student (p_student_id IN NUMBER) RETURN NUMBER IS
    v_credits NUMBER;
  BEGIN
    SELECT NVL(SUM(c.credits), 0)
    INTO   v_credits
    FROM   enrollments e
           JOIN courses c ON c.course_id = e.course_id
    WHERE  e.student_id = p_student_id
    AND    e.status     = reg_constants_pkg.c_enrollment_active;

    RETURN tuition_for_credits(v_credits);
  END tuition_for_student;

  -- -----------------------------------------------------------------
  -- student_transcript : one line per course (cursor FOR loop), then GPA,
  -- total credits (Active enrollments) and tuition.
  -- Parameters : p_student_id (IN NUMBER)
  -- Rules      : R6 (letter grade computed from the score), R10
  -- -----------------------------------------------------------------
  PROCEDURE student_transcript (p_student_id IN NUMBER) IS
    v_gpa     students.gpa%TYPE;
    v_credits NUMBER := 0;
    v_lines   NUMBER := 0;
  BEGIN
    BEGIN
      SELECT gpa INTO v_gpa
      FROM   students
      WHERE  student_id = p_student_id;
    EXCEPTION
      WHEN NO_DATA_FOUND THEN
        DBMS_OUTPUT.PUT_LINE('Student ' || p_student_id || ' not found');
        RETURN;
    END;

    DBMS_OUTPUT.PUT_LINE('========== TRANSCRIPT ==========');
    DBMS_OUTPUT.PUT_LINE('Student: ' || reg_util_pkg.student_name(p_student_id) ||
                         ' (ID ' || p_student_id || ')');
    DBMS_OUTPUT.PUT_LINE('--------------------------------');

    FOR r IN (SELECT c.course_code, c.course_name, c.credits,
                     e.score, e.status
              FROM   enrollments e
                     JOIN courses c ON c.course_id = e.course_id
              WHERE  e.student_id = p_student_id
              ORDER  BY c.course_code) LOOP
      v_lines := v_lines + 1;
      DBMS_OUTPUT.PUT_LINE(
           RPAD(r.course_code, 8) || ' ' || RPAD(r.course_name, 30) ||
           ' credits: ' || r.credits ||
           ' | score: ' || NVL(TO_CHAR(r.score), 'Not graded') ||
           ' | grade: ' || NVL(reg_util_pkg.letter_grade(r.score), '-') ||
           ' | ' || r.status);
      IF r.status = reg_constants_pkg.c_enrollment_active THEN
        v_credits := v_credits + r.credits;
      END IF;
    END LOOP;

    IF v_lines = 0 THEN
      DBMS_OUTPUT.PUT_LINE('No enrollments');
    END IF;

    DBMS_OUTPUT.PUT_LINE('--------------------------------');
    DBMS_OUTPUT.PUT_LINE('GPA            : ' || NVL(TO_CHAR(v_gpa), 'none'));
    DBMS_OUTPUT.PUT_LINE('Total credits  : ' || v_credits || ' (Active enrollments)');
    DBMS_OUTPUT.PUT_LINE('Tuition        : ' ||
                         reg_util_pkg.format_rwf(tuition_for_student(p_student_id)));
    DBMS_OUTPUT.PUT_LINE('================================');
  END student_transcript;

  -- -----------------------------------------------------------------
  -- course_report : explicit OUTER cursor over the courses (one department
  -- or all when NULL) and an INNER cursor with a parameter over each
  -- course's enrollments. Prints seats left and the grade distribution.
  -- Parameters : p_department (IN VARCHAR2 DEFAULT NULL)
  -- Rules      : R3 (seats), R6 (letter_grade)
  -- -----------------------------------------------------------------
  PROCEDURE course_report (p_department IN VARCHAR2 DEFAULT NULL) IS
    -- outer cursor: the courses
    CURSOR cur_courses IS
      SELECT course_id, course_code, course_name, department, max_students
      FROM   courses
      WHERE  p_department IS NULL OR department = p_department
      ORDER  BY department, course_code;

    CURSOR cur_enrollments (p_course_id NUMBER) IS
      SELECT score
      FROM   enrollments
      WHERE  course_id = p_course_id;

    v_course   cur_courses%ROWTYPE;
    v_score    enrollments.score%TYPE;
    v_grade    VARCHAR2(2);
    v_a NUMBER; v_b NUMBER; v_c NUMBER; v_d NUMBER; v_f NUMBER; v_none NUMBER;
    v_found    NUMBER := 0;
  BEGIN
    DBMS_OUTPUT.PUT_LINE('========== COURSE REPORT: ' ||
                         NVL(p_department, 'ALL DEPARTMENTS') || ' ==========');

    OPEN cur_courses;
    LOOP
      FETCH cur_courses INTO v_course;
      EXIT WHEN cur_courses%NOTFOUND;
      v_found := v_found + 1;
      v_a := 0; v_b := 0; v_c := 0; v_d := 0; v_f := 0; v_none := 0;

      OPEN cur_enrollments(v_course.course_id);
      LOOP
        FETCH cur_enrollments INTO v_score;
        EXIT WHEN cur_enrollments%NOTFOUND;

        IF v_score IS NULL THEN
          v_none := v_none + 1;
        ELSE
          v_grade := reg_util_pkg.letter_grade(v_score);
          CASE v_grade
            WHEN 'A' THEN v_a := v_a + 1;
            WHEN 'B' THEN v_b := v_b + 1;
            WHEN 'C' THEN v_c := v_c + 1;
            WHEN 'D' THEN v_d := v_d + 1;
            ELSE          v_f := v_f + 1;
          END CASE;
        END IF;
      END LOOP;
      CLOSE cur_enrollments;

      DBMS_OUTPUT.PUT_LINE(RPAD(v_course.course_code, 8) || ' ' ||
                           RPAD(v_course.course_name, 30) ||
                           ' [' || v_course.department || ']');
      DBMS_OUTPUT.PUT_LINE('   Max students: ' || v_course.max_students ||
                           ' | Seats left: ' ||
                           NVL(TO_CHAR(reg_util_pkg.seats_left(v_course.course_id)), 'n/a'));
      DBMS_OUTPUT.PUT_LINE('   Grades: A=' || v_a || ' B=' || v_b || ' C=' || v_c ||
                           ' D=' || v_d || ' F=' || v_f || ' | Ungraded=' || v_none);
    END LOOP;
    CLOSE cur_courses;

    IF v_found = 0 THEN
      DBMS_OUTPUT.PUT_LINE('No courses found for department: ' || p_department);
    END IF;
  EXCEPTION
    WHEN OTHERS THEN
      -- close any cursor left open, then pass the error on to the caller
      IF cur_enrollments%ISOPEN THEN CLOSE cur_enrollments; END IF;
      IF cur_courses%ISOPEN     THEN CLOSE cur_courses;     END IF;
      RAISE;
  END course_report;

  -- ================= Assignment 6 addition =================

  PROCEDURE audit_report(p_since IN TIMESTAMP DEFAULT TRUNC(SYSTIMESTAMP)) IS

    -- Outer cursor: one row per enrollment that has audit rows since p_since.
    -- LEFT JOINs, so the report still works if the student/course was deleted.
    CURSOR c_enrollments IS
      SELECT a.enrollment_id,
             NVL(s.first_name || ' ' || s.last_name, '(unknown student ' || a.student_id || ')')
               AS student_name,
             NVL(c.course_code, '(unknown course ' || a.course_id || ')') AS course_code
        FROM (SELECT enrollment_id,
                     MAX(student_id) AS student_id,
                     MAX(course_id)  AS course_id
                FROM enrollment_audit
               WHERE changed_at >= p_since
               GROUP BY enrollment_id) a
        LEFT JOIN students s ON s.student_id = a.student_id
        LEFT JOIN courses  c ON c.course_id  = a.course_id
       ORDER BY a.enrollment_id;

    -- Inner cursor (with a parameter): the history of ONE enrollment, oldest first.
    -- audit_id comes from a sequence, so it is the reliable order of events.
    CURSOR c_history(p_enrollment_id NUMBER) IS
      SELECT action, old_status, new_status, old_score, new_score,
             old_grade, new_grade, changed_by, changed_at
        FROM enrollment_audit
       WHERE enrollment_id = p_enrollment_id
         AND changed_at >= p_since
       ORDER BY audit_id;

    v_inserts NUMBER := 0;
    v_updates NUMBER := 0;
    v_deletes NUMBER := 0;
    v_total   NUMBER := 0;

    -- Small private formatter: NULL shows as '-'
    FUNCTION fmt_num(p_n NUMBER) RETURN VARCHAR2 IS
    BEGIN
      RETURN NVL(TO_CHAR(p_n, 'FM990.0'), '-');
    END fmt_num;

  BEGIN
    DBMS_OUTPUT.PUT_LINE('AUDIT REPORT - changes since '
                         || TO_CHAR(p_since, 'YYYY-MM-DD HH24:MI:SS'));
    DBMS_OUTPUT.PUT_LINE('================================================');

    FOR enr IN c_enrollments LOOP
      DBMS_OUTPUT.PUT_LINE('Enrollment ' || enr.enrollment_id || ' - '
                           || enr.student_name || ' / ' || enr.course_code);

      FOR h IN c_history(enr.enrollment_id) LOOP
        DBMS_OUTPUT.PUT_LINE('  ' || h.action
          || ' | score ' || fmt_num(h.old_score) || ' -> ' || fmt_num(h.new_score)
          || ' | grade ' || NVL(h.old_grade, '-') || ' -> ' || NVL(h.new_grade, '-')
          || ' | status ' || NVL(h.old_status, '-') || ' -> ' || NVL(h.new_status, '-')
          || ' | by ' || h.changed_by
          || ' at ' || TO_CHAR(h.changed_at, 'HH24:MI:SS'));

        v_total := v_total + 1;
        IF    h.action = 'I' THEN v_inserts := v_inserts + 1;
        ELSIF h.action = 'U' THEN v_updates := v_updates + 1;
        ELSIF h.action = 'D' THEN v_deletes := v_deletes + 1;
        END IF;
      END LOOP;
    END LOOP;

    DBMS_OUTPUT.PUT_LINE('================================================');
    DBMS_OUTPUT.PUT_LINE('Total changes: ' || v_total
                         || ' (inserts: ' || v_inserts
                         || ', updates: ' || v_updates
                         || ', deletes: ' || v_deletes || ')');
  END audit_report;

END report_pkg;
/
SHOW ERRORS PACKAGE report_pkg;
SHOW ERRORS PACKAGE BODY report_pkg;

PROMPT === REPORT_PKG status (must be VALID) ===
SELECT object_name, object_type, status FROM user_objects
 WHERE object_name = 'REPORT_PKG' ORDER BY object_type;
