-- ===========================================
-- PACKAGE : registrar_pkg
-- Purpose : enrollment, scores and GPA (R1-R9)
-- Public  : enroll_student (2 versions), record_score,
--           recalculate_gpa, print_session_summary,
--           reset_session
-- Private : can_enroll, log_action, session counters,
--           g_session_start, g_current_semester
-- Author  : NIYOYITA Larissa Daniella | ID: 29556
-- ===========================================
CREATE OR REPLACE PACKAGE registrar_pkg IS

   PROCEDURE enroll_student(p_student_id IN NUMBER,
                            p_course_id  IN NUMBER,
                            p_message    OUT VARCHAR2);

   PROCEDURE enroll_student(p_student_id   IN NUMBER,
                            p_course_code  IN VARCHAR2,
                            p_message      OUT VARCHAR2);

   PROCEDURE record_score(p_enrollment_id IN NUMBER,
                          p_score         IN NUMBER,
                          p_message       OUT VARCHAR2);

   PROCEDURE recalculate_gpa(p_student_id IN NUMBER,
                             p_old_gpa    OUT NUMBER,
                             p_new_gpa    OUT NUMBER);

   PROCEDURE print_session_summary;
   PROCEDURE reset_session;

END registrar_pkg;
/
SHOW ERRORS PACKAGE registrar_pkg

CREATE OR REPLACE PACKAGE BODY registrar_pkg IS

   -- ---- private session state ----
   g_enrolled         PLS_INTEGER := 0;
   g_rejected         PLS_INTEGER := 0;
   g_scores_saved     PLS_INTEGER := 0;
   g_scores_rejected  PLS_INTEGER := 0;
   g_gpa_updates      PLS_INTEGER := 0;
   g_session_start    TIMESTAMP WITH TIME ZONE;
   g_current_semester courses.semester%TYPE;

   -- -----------------------------------------
   -- PRIVATE: can_enroll
   -- Purpose : check enrollment rules in a fixed order
   -- Params  : p_student_id, p_course_id (IN)
   -- Returns : 'OK' or the first failing rule
   -- Rules   : R1, R2, R3, R4
   -- -----------------------------------------
   FUNCTION can_enroll(p_student_id NUMBER,
                       p_course_id  NUMBER) RETURN VARCHAR2 IS
      v_status students.status%TYPE;
      v_gpa    students.gpa%TYPE;
      v_code   courses.course_code%TYPE;
      v_count  NUMBER;
      v_seats  NUMBER;
   BEGIN
      BEGIN
         SELECT status, gpa INTO v_status, v_gpa
           FROM students
          WHERE student_id = p_student_id;
      EXCEPTION
         WHEN NO_DATA_FOUND THEN
            RETURN 'STUDENT NOT FOUND';
      END;

      IF v_status IS NULL
         OR v_status <> reg_constants_pkg.c_status_active THEN
         RETURN 'STUDENT NOT ACTIVE';
      END IF;

      BEGIN
         SELECT course_code INTO v_code
           FROM courses
          WHERE course_id = p_course_id;
      EXCEPTION
         WHEN NO_DATA_FOUND THEN
            RETURN 'COURSE NOT FOUND';
      END;

      SELECT COUNT(*) INTO v_count
        FROM enrollments
       WHERE student_id = p_student_id
         AND course_id  = p_course_id;
      IF v_count > 0 THEN
         RETURN 'ALREADY ENROLLED';
      END IF;

      v_seats := reg_util_pkg.seats_left(p_course_id);
      IF v_seats <= 0 THEN
         RETURN 'COURSE FULL';
      END IF;

      -- R4: 500-level course = code ends in 5 followed by two digits
      IF REGEXP_LIKE(v_code, '5[0-9]{2}$') THEN
         IF NVL(v_gpa, 0) < reg_constants_pkg.c_gpa_min_500 THEN
            RETURN 'GPA TOO LOW';
         END IF;
      END IF;

      RETURN 'OK';
   END can_enroll;

   -- -----------------------------------------
   -- PRIVATE: log_action
   -- Purpose : write one row to REGISTRAR_LOG (no COMMIT)
   -- Params  : p_action, p_student_id, p_course_id, p_details (IN)
   -- Rules   : R8, R9
   -- -----------------------------------------
   PROCEDURE log_action(p_action     VARCHAR2,
                        p_student_id NUMBER,
                        p_course_id  NUMBER,
                        p_details    VARCHAR2) IS
   BEGIN
      INSERT INTO registrar_log(log_id, action, student_id,
                                course_id, details)
      VALUES (registrar_log_seq.NEXTVAL, p_action, p_student_id,
              p_course_id, p_details);
   END log_action;

   -- -----------------------------------------
   -- PUBLIC: enroll_student (by course ID)
   -- Purpose : enroll a student after can_enroll says OK
   -- Params  : p_student_id, p_course_id (IN); p_message (OUT)
   -- Rules   : R1-R4, R8, R9
   -- -----------------------------------------
   PROCEDURE enroll_student(p_student_id IN NUMBER,
                            p_course_id  IN NUMBER,
                            p_message    OUT VARCHAR2) IS
      v_check VARCHAR2(30);
      v_code  courses.course_code%TYPE;
      v_name  VARCHAR2(120);
   BEGIN
      v_check := can_enroll(p_student_id, p_course_id);

      IF v_check <> 'OK' THEN
         log_action(reg_constants_pkg.c_log_enroll_rej,
                    p_student_id, p_course_id, 'Rejected: ' || v_check);
         g_rejected := g_rejected + 1;
         p_message  := 'Rejected: ' || v_check;
         RETURN;
      END IF;

      INSERT INTO enrollments(enrollment_id, student_id, course_id,
                              enrollment_date, status)
      VALUES ((SELECT NVL(MAX(enrollment_id), 0) + 1 FROM enrollments),
              p_student_id, p_course_id, SYSDATE,
              reg_constants_pkg.c_status_active);

      SELECT course_code INTO v_code
        FROM courses
       WHERE course_id = p_course_id;
      v_name := reg_util_pkg.student_name(p_student_id);

      p_message := 'Enrolled: ' || v_name || ' in ' || v_code ||
                   ' (' || g_current_semester || ')';
      log_action(reg_constants_pkg.c_log_enroll,
                 p_student_id, p_course_id, p_message);
      g_enrolled := g_enrolled + 1;
   END enroll_student;

   -- -----------------------------------------
   -- PUBLIC: enroll_student (by course code)
   -- Purpose : find the course ID, then call the ID version
   -- Params  : p_student_id, p_course_code (IN); p_message (OUT)
   -- -----------------------------------------
   PROCEDURE enroll_student(p_student_id  IN NUMBER,
                            p_course_code IN VARCHAR2,
                            p_message     OUT VARCHAR2) IS
      v_course_id courses.course_id%TYPE;
   BEGIN
      BEGIN
         SELECT course_id INTO v_course_id
           FROM courses
          WHERE course_code = p_course_code;
      EXCEPTION
         WHEN NO_DATA_FOUND THEN
            log_action(reg_constants_pkg.c_log_enroll_rej,
                       p_student_id, NULL, 'Rejected: COURSE NOT FOUND');
            g_rejected := g_rejected + 1;
            p_message  := 'Rejected: COURSE NOT FOUND';
            RETURN;
      END;

      enroll_student(p_student_id, v_course_id, p_message);
   END enroll_student;

   -- -----------------------------------------
   -- PUBLIC: record_score
   -- Purpose : validate, round and store a score and its grade
   -- Params  : p_enrollment_id, p_score (IN); p_message (OUT)
   -- Rules   : R5, R6, R8, R9
   -- -----------------------------------------
   PROCEDURE record_score(p_enrollment_id IN NUMBER,
                          p_score         IN NUMBER,
                          p_message       OUT VARCHAR2) IS
      v_rounded NUMBER;
      v_grade   VARCHAR2(2);
      v_sid     NUMBER;
      v_cid     NUMBER;
   BEGIN
      -- find the owner of the enrollment (may not exist)
      BEGIN
         SELECT student_id, course_id INTO v_sid, v_cid
           FROM enrollments
          WHERE enrollment_id = p_enrollment_id;
      EXCEPTION
         WHEN NO_DATA_FOUND THEN
            log_action(reg_constants_pkg.c_log_score_rej,
                       NULL, NULL,
                       'Rejected: ENROLLMENT NOT FOUND (' ||
                       p_enrollment_id || ')');
            g_scores_rejected := g_scores_rejected + 1;
            p_message := 'Rejected: ENROLLMENT NOT FOUND';
            RETURN;
      END;

      IF p_score IS NULL
         OR p_score < reg_constants_pkg.c_score_min
         OR p_score > reg_constants_pkg.c_score_max THEN
         log_action(reg_constants_pkg.c_log_score_rej,
                    v_sid, v_cid, 'Rejected score: ' || p_score);
         g_scores_rejected := g_scores_rejected + 1;
         p_message := 'Rejected: score out of range';
         RETURN;
      END IF;

      v_rounded := reg_util_pkg.round_score(p_score);
      v_grade   := reg_util_pkg.letter_grade(v_rounded);

      UPDATE enrollments
         SET score = v_rounded,
             grade = v_grade
       WHERE enrollment_id = p_enrollment_id;

      p_message := 'Score saved: ' || v_rounded || ' (' || v_grade || ')';
      log_action(reg_constants_pkg.c_log_score, v_sid, v_cid, p_message);
      g_scores_saved := g_scores_saved + 1;
   END record_score;

   -- -----------------------------------------
   -- PUBLIC: recalculate_gpa
   -- Purpose : GPA = average graded score / divisor, capped
   -- Params  : p_student_id (IN); p_old_gpa, p_new_gpa (OUT)
   -- Rules   : R7, R8, R9
   -- -----------------------------------------
   PROCEDURE recalculate_gpa(p_student_id IN NUMBER,
                             p_old_gpa    OUT NUMBER,
                             p_new_gpa    OUT NUMBER) IS
      v_avg NUMBER;
      v_cnt NUMBER;
   BEGIN
      BEGIN
         SELECT NVL(gpa, 0) INTO p_old_gpa
           FROM students
          WHERE student_id = p_student_id;
      EXCEPTION
         WHEN NO_DATA_FOUND THEN
            p_old_gpa := NULL;      -- unknown student: nothing to update
            p_new_gpa := NULL;
            RETURN;
      END;

      SELECT COUNT(score), AVG(score) INTO v_cnt, v_avg
        FROM enrollments
       WHERE student_id = p_student_id
         AND score IS NOT NULL;

      IF v_cnt = 0 THEN
         p_new_gpa := p_old_gpa;    -- nothing graded: no change
         RETURN;
      END IF;

      p_new_gpa := LEAST(reg_constants_pkg.c_gpa_max,
                         ROUND(v_avg / reg_constants_pkg.c_gpa_divisor, 2));

      UPDATE students
         SET gpa = p_new_gpa
       WHERE student_id = p_student_id;

      log_action(reg_constants_pkg.c_log_gpa_update,
                 p_student_id, NULL,
                 'GPA ' || p_old_gpa || ' -> ' || p_new_gpa);
      g_gpa_updates := g_gpa_updates + 1;
   END recalculate_gpa;

   -- -----------------------------------------
   -- PUBLIC: print_session_summary
   -- Purpose : print the session counters (no DML)
   -- -----------------------------------------
   PROCEDURE print_session_summary IS
   BEGIN
      DBMS_OUTPUT.PUT_LINE('--- Session summary ---');
      DBMS_OUTPUT.PUT_LINE('Session started : ' ||
                           TO_CHAR(g_session_start, 'YYYY-MM-DD HH24:MI:SS'));
      DBMS_OUTPUT.PUT_LINE('Enrolled        : ' || g_enrolled);
      DBMS_OUTPUT.PUT_LINE('Rejected        : ' || g_rejected);
      DBMS_OUTPUT.PUT_LINE('Scores saved    : ' || g_scores_saved);
      DBMS_OUTPUT.PUT_LINE('Scores rejected : ' || g_scores_rejected);
      DBMS_OUTPUT.PUT_LINE('GPA updates     : ' || g_gpa_updates);
   END print_session_summary;

   -- -----------------------------------------
   -- PUBLIC: reset_session
   -- Purpose : set all session counters back to zero
   -- -----------------------------------------
   PROCEDURE reset_session IS
   BEGIN
      g_enrolled        := 0;
      g_rejected        := 0;
      g_scores_saved    := 0;
      g_scores_rejected := 0;
      g_gpa_updates     := 0;
   END reset_session;

BEGIN
   -- initialization section: runs once per session, on first use
   g_session_start := SYSTIMESTAMP;
   SELECT MAX(semester) INTO g_current_semester FROM courses;
   DBMS_OUTPUT.PUT_LINE('registrar_pkg loaded for ' || g_current_semester);
END registrar_pkg;
/
SHOW ERRORS PACKAGE BODY registrar_pkg

SET SERVEROUTPUT ON
BEGIN
   registrar_pkg.print_session_summary;
END;
/