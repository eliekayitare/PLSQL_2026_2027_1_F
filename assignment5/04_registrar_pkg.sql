-- ===========================================
-- PACKAGE : registrar_pkg
-- Purpose : enrollment, scores and GPA (R1-R9)
-- Public  : enroll_student (2 versions), record_score,
--           recalculate_gpa, print_session_summary,
--           reset_session
-- Author  : [Umuhire Kevine] | ID: [28877]
-- ===========================================
CREATE OR REPLACE PACKAGE registrar_pkg IS
   PROCEDURE enroll_student(
      p_student_id IN NUMBER,
      p_course_id  IN NUMBER,
      p_message    OUT VARCHAR2
   );
   PROCEDURE enroll_student(
      p_student_id  IN NUMBER,
      p_course_code IN VARCHAR2,
      p_message     OUT VARCHAR2
   );
   PROCEDURE record_score(
      p_enrollment_id IN NUMBER,
      p_score         IN NUMBER,
      p_message       OUT VARCHAR2
   );
   PROCEDURE recalculate_gpa(
      p_student_id IN NUMBER,
      p_old_gpa    OUT NUMBER,
      p_new_gpa    OUT NUMBER
   );
   PROCEDURE print_session_summary;
   PROCEDURE reset_session;
END registrar_pkg;
/
SHOW ERRORS PACKAGE registrar_pkg

CREATE OR REPLACE PACKAGE BODY registrar_pkg IS

   g_boot_time     TIMESTAMP;
   g_active_term   courses.semester%TYPE;
   g_ok_enroll     PLS_INTEGER := 0;
   g_rej_enroll    PLS_INTEGER := 0;
   g_ok_scores     PLS_INTEGER := 0;
   g_rej_scores    PLS_INTEGER := 0;
   g_gpa_changed   PLS_INTEGER := 0;

   PROCEDURE write_audit(
      p_event      IN VARCHAR2,
      p_student_id IN NUMBER,
      p_course_id  IN NUMBER,
      p_note       IN VARCHAR2
   ) IS
   BEGIN
      INSERT INTO registrar_log (
         log_id, action, student_id, course_id, details
      ) VALUES (
         registrar_log_seq.NEXTVAL, p_event, p_student_id, p_course_id,
         SUBSTR(p_note, 1, 400)
      );
   END write_audit;

   FUNCTION check_enrollment_rules(
      p_student_id IN NUMBER,
      p_course_id  IN NUMBER
   ) RETURN VARCHAR2 IS
      v_stu_status students.status%TYPE;
      v_stu_gpa    students.gpa%TYPE;
      v_crs_code   courses.course_code%TYPE;
      v_dup_count  PLS_INTEGER;
      v_open_seats NUMBER;
      v_course_num NUMBER;
   BEGIN
      BEGIN
         SELECT status, gpa
           INTO v_stu_status, v_stu_gpa
           FROM students
          WHERE student_id = p_student_id;
      EXCEPTION
         WHEN NO_DATA_FOUND THEN
            RETURN 'STUDENT NOT FOUND';
      END;

      IF NVL(v_stu_status, 'X') <> reg_constants_pkg.c_status_active THEN
         RETURN 'STUDENT NOT ACTIVE';
      END IF;

      BEGIN
         SELECT course_code
           INTO v_crs_code
           FROM courses
          WHERE course_id = p_course_id;
      EXCEPTION
         WHEN NO_DATA_FOUND THEN
            RETURN 'COURSE NOT FOUND';
      END;

      SELECT COUNT(*)
        INTO v_dup_count
        FROM enrollments
       WHERE student_id = p_student_id
         AND course_id  = p_course_id
         AND status     = reg_constants_pkg.c_status_active;

      IF v_dup_count > 0 THEN
         RETURN 'ALREADY ENROLLED';
      END IF;

      v_open_seats := reg_util_pkg.seats_left(p_course_id);
      IF v_open_seats IS NULL OR v_open_seats <= 0 THEN
         RETURN 'COURSE FULL';
      END IF;

      BEGIN
         v_course_num := TO_NUMBER(REGEXP_SUBSTR(v_crs_code, '[0-9]+'));
      EXCEPTION
         WHEN VALUE_ERROR THEN
            v_course_num := 0;
      END;

      IF v_course_num >= reg_constants_pkg.c_advanced_level
         AND NVL(v_stu_gpa, 0) < reg_constants_pkg.c_gpa_min_advanced THEN
         RETURN 'GPA TOO LOW';
      END IF;

      RETURN 'OK';
   END check_enrollment_rules;

   PROCEDURE enroll_student(
      p_student_id IN NUMBER,
      p_course_id  IN NUMBER,
      p_message    OUT VARCHAR2
   ) IS
      v_verdict VARCHAR2(50);
      v_code    courses.course_code%TYPE;
   BEGIN
      v_verdict := check_enrollment_rules(p_student_id, p_course_id);

      IF v_verdict <> 'OK' THEN
         p_message    := 'Rejected: ' || v_verdict;
         g_rej_enroll := g_rej_enroll + 1;
         write_audit(reg_constants_pkg.c_act_enroll_rejected, p_student_id, p_course_id, p_message);
         RETURN;
      END IF;

      INSERT INTO enrollments (
         enrollment_id, student_id, course_id, status
      ) VALUES (
         enrollment_seq.NEXTVAL, p_student_id, p_course_id, reg_constants_pkg.c_status_active
      );

      SELECT course_code INTO v_code FROM courses WHERE course_id = p_course_id;
      p_message   := 'Enrolled: ' || reg_util_pkg.student_name(p_student_id)
                     || ' in ' || v_code || ' (' || NVL(g_active_term, 'Current') || ')';
      g_ok_enroll := g_ok_enroll + 1;
      write_audit(reg_constants_pkg.c_act_enroll, p_student_id, p_course_id, p_message);
   END enroll_student;

   PROCEDURE enroll_student(
      p_student_id  IN NUMBER,
      p_course_code IN VARCHAR2,
      p_message     OUT VARCHAR2
   ) IS
      v_cid courses.course_id%TYPE;
   BEGIN
      SELECT course_id
        INTO v_cid
        FROM courses
       WHERE course_code = p_course_code;

      enroll_student(p_student_id, v_cid, p_message);
   EXCEPTION
      WHEN NO_DATA_FOUND THEN
         p_message    := 'Rejected: COURSE NOT FOUND';
         g_rej_enroll := g_rej_enroll + 1;
         write_audit(
            reg_constants_pkg.c_act_enroll_rejected,
            p_student_id,
            NULL,
            p_message || ' (' || p_course_code || ')'
         );
   END enroll_student;

   PROCEDURE record_score(
      p_enrollment_id IN NUMBER,
      p_score         IN NUMBER,
      p_message       OUT VARCHAR2
   ) IS
      v_sid     enrollments.student_id%TYPE;
      v_cid     enrollments.course_id%TYPE;
      v_rounded NUMBER;
      v_ltr     VARCHAR2(2);
   BEGIN
      SELECT student_id, course_id
        INTO v_sid, v_cid
        FROM enrollments
       WHERE enrollment_id = p_enrollment_id;

      IF p_score IS NULL
         OR p_score < reg_constants_pkg.c_score_min
         OR p_score > reg_constants_pkg.c_score_max THEN
         p_message    := 'Rejected: score must be between '
                         || reg_constants_pkg.c_score_min || ' and '
                         || reg_constants_pkg.c_score_max;
         g_rej_scores := g_rej_scores + 1;
         write_audit(
            reg_constants_pkg.c_act_score_rejected,
            v_sid,
            v_cid,
            p_message || ' (got ' || NVL(TO_CHAR(p_score), 'NULL') || ')'
         );
         RETURN;
      END IF;

      v_rounded := reg_util_pkg.round_score(p_score);
      v_ltr     := reg_util_pkg.letter_grade(v_rounded);

      UPDATE enrollments
         SET score = v_rounded,
             grade = v_ltr
       WHERE enrollment_id = p_enrollment_id;

      p_message   := 'Score saved: ' || TO_CHAR(v_rounded, 'FM990.0') || ' (' || v_ltr || ')';
      g_ok_scores := g_ok_scores + 1;
      write_audit(reg_constants_pkg.c_act_score, v_sid, v_cid, p_message);
   EXCEPTION
      WHEN NO_DATA_FOUND THEN
         p_message    := 'Rejected: ENROLLMENT NOT FOUND';
         g_rej_scores := g_rej_scores + 1;
         write_audit(
            reg_constants_pkg.c_act_score_rejected,
            NULL,
            NULL,
            p_message || ' (id ' || p_enrollment_id || ')'
         );
   END record_score;

   PROCEDURE recalculate_gpa(
      p_student_id IN NUMBER,
      p_old_gpa    OUT NUMBER,
      p_new_gpa    OUT NUMBER
   ) IS
      v_mean   NUMBER;
      v_graded PLS_INTEGER;
      v_raw    NUMBER;
   BEGIN
      SELECT gpa
        INTO p_old_gpa
        FROM students
       WHERE student_id = p_student_id;

      SELECT COUNT(score), AVG(score)
        INTO v_graded, v_mean
        FROM enrollments
       WHERE student_id = p_student_id
         AND score IS NOT NULL;

      IF v_graded = 0 THEN
         p_new_gpa := p_old_gpa;
         RETURN;
      END IF;

      v_raw     := ROUND(v_mean / reg_constants_pkg.c_gpa_divisor, 2);
      p_new_gpa := LEAST(reg_constants_pkg.c_gpa_max, v_raw);

      UPDATE students
         SET gpa = p_new_gpa
       WHERE student_id = p_student_id;

      g_gpa_changed := g_gpa_changed + 1;
      write_audit(
         reg_constants_pkg.c_act_gpa_update,
         p_student_id,
         NULL,
         'GPA ' || NVL(TO_CHAR(p_old_gpa), 'NULL') || ' -> ' || p_new_gpa
      );
   EXCEPTION
      WHEN NO_DATA_FOUND THEN
         p_old_gpa := NULL;
         p_new_gpa := NULL;
   END recalculate_gpa;

   PROCEDURE print_session_summary IS
   BEGIN
      DBMS_OUTPUT.PUT_LINE('=== Registrar Session Counters ===');
      DBMS_OUTPUT.PUT_LINE('Started at         : ' || TO_CHAR(g_boot_time, 'YYYY-MM-DD HH24:MI:SS'));
      DBMS_OUTPUT.PUT_LINE('Active term        : ' || NVL(g_active_term, 'N/A'));
      DBMS_OUTPUT.PUT_LINE('Enrollments ok     : ' || g_ok_enroll);
      DBMS_OUTPUT.PUT_LINE('Enrollments denied : ' || g_rej_enroll);
      DBMS_OUTPUT.PUT_LINE('Scores recorded    : ' || g_ok_scores);
      DBMS_OUTPUT.PUT_LINE('Scores denied      : ' || g_rej_scores);
      DBMS_OUTPUT.PUT_LINE('GPA recalculations : ' || g_gpa_changed);
   END print_session_summary;

   PROCEDURE reset_session IS
   BEGIN
      g_ok_enroll   := 0;
      g_rej_enroll  := 0;
      g_ok_scores   := 0;
      g_rej_scores  := 0;
      g_gpa_changed := 0;
   END reset_session;

BEGIN
   g_boot_time := SYSTIMESTAMP;
   SELECT MAX(semester) INTO g_active_term FROM courses;
   DBMS_OUTPUT.PUT_LINE('registrar_pkg initialized for term: ' || NVL(g_active_term, 'N/A'));
END registrar_pkg;
/
SHOW ERRORS PACKAGE BODY registrar_pkg;
