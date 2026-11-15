-- ============================================================
-- Phase 4: REGISTRATION DAY - end-to-end test script
-- Author: Ingabire Alicia | ID: 20251SEN126
--
-- Purpose : proves rules R1-R9 work together. The script builds its
--           own test data (IDs 90001+), runs every function and
--           procedure, prints PASS/FAIL per check, shows the log and
--           the course report, then ROLLBACKs so the database is left
--           exactly as it was (R9: only the caller controls the
--           transaction).
-- Run     : after scripts 01-04, with SET SERVEROUTPUT ON.
-- NOTE    : if STUDENTS / COURSES have extra NOT NULL columns
--           (e.g. email), add them to the fixture INSERTs in section 0.
--           If your "not active" status is not 'Inactive', change
--           c_inactive below.
-- ============================================================
SET SERVEROUTPUT ON SIZE UNLIMITED

 
DECLARE
  -- fixture ids
  c_alice  CONSTANT NUMBER := 90001;  -- Active, GPA 3.5
  c_bob    CONSTANT NUMBER := 90002;  -- Active, GPA 2.0
  c_carl   CONSTANT NUMBER := 90003;  -- Inactive, GPA 1.0
  c_dana   CONSTANT NUMBER := 90004;  -- Active, GPA 3.2
  c_eve    CONSTANT NUMBER := 90005;  -- Active, GPA 1.0 (wrong on purpose)
  c_c101   CONSTANT NUMBER := 90101;  -- TST101, max 2 seats
  c_c501   CONSTANT NUMBER := 90102;  -- TST501, advanced (R4)
  c_c102   CONSTANT NUMBER := 90103;  -- TST102, 5 seats
  c_inactive CONSTANT VARCHAR2(20) := 'Inactive';
 
  v_pass NUMBER := 0;
  v_fail NUMBER := 0;
  v_msg  VARCHAR2(400);
  v_old  students.gpa%TYPE;
  v_new  students.gpa%TYPE;
  v_sc   NUMBER;
  v_ch   NUMBER;
  v_un   NUMBER;
  v_en   NUMBER;
  v_cnt  NUMBER;
 
  PROCEDURE chk (p_name IN VARCHAR2, p_exp IN VARCHAR2, p_act IN VARCHAR2) IS
  BEGIN
    IF NVL(p_exp, '<NULL>') = NVL(p_act, '<NULL>') THEN
      v_pass := v_pass + 1;
      DBMS_OUTPUT.PUT_LINE('  PASS  ' || p_name);
    ELSE
      v_fail := v_fail + 1;
      DBMS_OUTPUT.PUT_LINE('  FAIL  ' || p_name || '  expected [' || p_exp ||
                           '] got [' || p_act || ']');
    END IF;
  END chk;
 
  FUNCTION enr_id (p_s NUMBER, p_c NUMBER) RETURN NUMBER IS
    v NUMBER;
  BEGIN
    SELECT enrollment_id INTO v FROM enrollments
    WHERE  student_id = p_s AND course_id = p_c;
    RETURN v;
  END enr_id;
 
  FUNCTION gpa_of (p_s NUMBER) RETURN VARCHAR2 IS
    v students.gpa%TYPE;
  BEGIN
    SELECT gpa INTO v FROM students WHERE student_id = p_s;
    RETURN TO_CHAR(v);
  END gpa_of;
 
  FUNCTION log_cnt (p_action VARCHAR2) RETURN NUMBER IS
    v NUMBER;
  BEGIN
    SELECT COUNT(*) INTO v FROM registrar_students
    WHERE  action = p_action AND student_id BETWEEN 90001 AND 90005;
    RETURN v;
  END log_cnt;
 
  PROCEDURE head (p_t VARCHAR2) IS
  BEGIN
    DBMS_OUTPUT.PUT_LINE(CHR(10) || '=== ' || p_t || ' ===');
  END head;
 
BEGIN
  DBMS_OUTPUT.PUT_LINE('REGISTRATION DAY TEST - ' || TO_CHAR(SYSDATE, 'YYYY-MM-DD HH24:MI'));
 
  ---------------------------------------------------------------
  head('0. Fixtures');
  ---------------------------------------------------------------
  INSERT INTO students (student_id, first_name, last_name, gpa, status) VALUES (c_alice, 'Alice', 'Test', 3.5, 'Active');
  INSERT INTO students (student_id, first_name, last_name, gpa, status) VALUES (c_bob,   'Bob',   'Test', 2.0, 'Active');
  INSERT INTO students (student_id, first_name, last_name, gpa, status) VALUES (c_carl,  'Carl',  'Test', 1.0, c_inactive);
  INSERT INTO students (student_id, first_name, last_name, gpa, status) VALUES (c_dana,  'Dana',  'Test', 3.2, 'Active');
  INSERT INTO students (student_id, first_name, last_name, gpa, status) VALUES (c_eve,   'Eve',   'Test', 1.0, 'Active');
 
  INSERT INTO courses (course_id, course_code, course_name, max_students, department, instructor)
  VALUES (c_c101, 'TST101', 'Test Intro',    2, 'Test', 'Dr. Small');
  INSERT INTO courses (course_id, course_code, course_name, max_students, department, instructor)
  VALUES (c_c501, 'TST501', 'Test Advanced', 5, 'Test', 'Dr. Big');
  INSERT INTO courses (course_id, course_code, course_name, max_students, department, instructor)
  VALUES (c_c102, 'TST102', 'Test Second',   5, 'Test', NULL);
 
  -- Carl is Inactive: give him a graded enrollment so the batch must skip him
  INSERT INTO enrollments (enrollment_id, student_id, course_id, enrollment_date, status, score)
  VALUES (enrollment_seq.NEXTVAL, c_carl, c_c102, SYSDATE, 'Active', 100);
  DBMS_OUTPUT.PUT_LINE('  5 students, 3 courses, 1 enrollment created (rolled back at the end)');
 
  ---------------------------------------------------------------
  head('1. fn_letter_grade (R6) - boundaries');
  ---------------------------------------------------------------
  chk('100  -> A', 'A', fn_letter_grade(100));
  chk('90   -> A', 'A', fn_letter_grade(90));
  chk('89.5 -> B', 'B', fn_letter_grade(89.5));
  chk('80   -> B', 'B', fn_letter_grade(80));
  chk('79.5 -> C', 'C', fn_letter_grade(79.5));
  chk('70   -> C', 'C', fn_letter_grade(70));
  chk('69.5 -> D', 'D', fn_letter_grade(69.5));
  chk('60   -> D', 'D', fn_letter_grade(60));
  chk('59.5 -> F', 'F', fn_letter_grade(59.5));
  chk('0    -> F', 'F', fn_letter_grade(0));
  chk('NULL -> NULL', NULL, fn_letter_grade(NULL));
 
  ---------------------------------------------------------------
  head('2. fn_student_name / fn_seats_left / fn_student_average');
  ---------------------------------------------------------------
  chk('name of Alice',        'Alice Test',      fn_student_name(c_alice));
  chk('unknown student',      'Unknown student', fn_student_name(-1));
  chk('seats TST101 (empty)', '2',               TO_CHAR(fn_seats_left(c_c101)));
  chk('seats of missing course', NULL,           TO_CHAR(fn_seats_left(-1)));
  chk('average, nothing graded', NULL,           TO_CHAR(fn_student_average(c_alice)));
 
  ---------------------------------------------------------------
  head('3. pr_rnd_score (R5) - nearest 0.5');
  ---------------------------------------------------------------
  v_sc := 87.3;  pr_rnd_score(v_sc); chk('87.3  -> 87.5', '87.5', TO_CHAR(v_sc));
  v_sc := 87.2;  pr_rnd_score(v_sc); chk('87.2  -> 87',   '87',   TO_CHAR(v_sc));
  v_sc := 87.25; pr_rnd_score(v_sc); chk('87.25 -> 87.5', '87.5', TO_CHAR(v_sc));
  v_sc := 87.75; pr_rnd_score(v_sc); chk('87.75 -> 88',   '88',   TO_CHAR(v_sc));
  v_sc := NULL;  pr_rnd_score(v_sc); chk('NULL stays NULL', NULL, TO_CHAR(v_sc));
 
  ---------------------------------------------------------------
  head('4. fn_can_enroll - every outcome and the check order');
  ---------------------------------------------------------------
  chk('unknown student',                   'STUDENT NOT FOUND', fn_can_enroll(-1, c_c101));
  chk('inactive student',                  'STUDENT NOT ACTIVE', fn_can_enroll(c_carl, c_c101));
  chk('inactive + bad course -> R1 first', 'STUDENT NOT ACTIVE', fn_can_enroll(c_carl, -1));
  chk('unknown course',                    'COURSE NOT FOUND',  fn_can_enroll(c_alice, -1));
  chk('valid enrollment',                  'OK',                fn_can_enroll(c_alice, c_c101));
  chk('GPA 2.0 into level-5 course',       'GPA TOO LOW',       fn_can_enroll(c_bob, c_c501));
  chk('GPA 3.5 into level-5 course',       'OK',                fn_can_enroll(c_alice, c_c501));
  chk('GPA 2.0 into level-1 course',       'OK',                fn_can_enroll(c_bob, c_c102));
 
  ---------------------------------------------------------------
  head('5. pr_enroll_student (R1-R4, R8)');
  ---------------------------------------------------------------
  pr_enroll_student(c_alice, c_c101, v_msg);
  chk('Alice -> TST101',  'Enrolled: Alice Test in TST101', v_msg);
  pr_enroll_student(c_dana, c_c101, v_msg);
  chk('Dana -> TST101 (fills the course)', 'Enrolled: Dana Test in TST101', v_msg);
  chk('TST101 now has 0 seats', '0', TO_CHAR(fn_seats_left(c_c101)));
  pr_enroll_student(c_bob, c_c101, v_msg);
  chk('Bob -> full TST101',  'Rejected: COURSE FULL', v_msg);
  pr_enroll_student(c_alice, c_c101, v_msg);
  chk('Alice again (R2)',    'Rejected: ALREADY ENROLLED', v_msg);
  pr_enroll_student(c_bob, c_c501, v_msg);
  chk('Bob -> TST501 (R4)',  'Rejected: GPA TOO LOW', v_msg);
  pr_enroll_student(c_carl, c_c101, v_msg);
  chk('Carl inactive (R1)',  'Rejected: STUDENT NOT ACTIVE', v_msg);
  pr_enroll_student(-1, c_c101, v_msg);
  chk('unknown student',     'Rejected: STUDENT NOT FOUND', v_msg);
  pr_enroll_student(c_alice, c_c501, v_msg);
  chk('Alice -> TST501',     'Enrolled: Alice Test in TST501', v_msg);
  pr_enroll_student(c_alice, c_c102, v_msg);
  chk('Alice -> TST102',     'Enrolled: Alice Test in TST102', v_msg);
  pr_enroll_student(c_eve, c_c102, v_msg);
  chk('Eve -> TST102',       'Enrolled: Eve Test in TST102', v_msg);
 
  SELECT COUNT(*) INTO v_cnt FROM enrollments
  WHERE  course_id = c_c101 AND status = 'Active';
  chk('TST101 never exceeds capacity (2)', '2', TO_CHAR(v_cnt));
 
  ---------------------------------------------------------------
  head('6. pr_record_score (R5, R6, R8)');
  ---------------------------------------------------------------
  pr_record_score(enr_id(c_alice, c_c101), 80, v_msg);
  chk('Alice TST101 = 80', 'Score saved: 80 (B)', v_msg);
  pr_record_score(enr_id(c_alice, c_c501), 90, v_msg);
  chk('Alice TST501 = 90', 'Score saved: 90 (A)', v_msg);
  pr_record_score(enr_id(c_dana, c_c101), 87.3, v_msg);
  chk('Dana 87.3 rounds to 87.5', 'Score saved: 87.5 (B)', v_msg);
 
  v_en := enr_id(c_eve, c_c102);
  pr_record_score(v_en, 101, v_msg);
  chk('score 101 rejected', 'Rejected: score must be between 0 and 100', v_msg);
  pr_record_score(v_en, -1, v_msg);
  chk('score -1 rejected',  'Rejected: score must be between 0 and 100', v_msg);
  pr_record_score(v_en, NULL, v_msg);
  chk('NULL score rejected','Rejected: score must be between 0 and 100', v_msg);
  SELECT COUNT(*) INTO v_cnt FROM enrollments WHERE enrollment_id = v_en AND score IS NULL;
  chk('rejected scores left the row untouched', '1', TO_CHAR(v_cnt));
  pr_record_score(v_en, 99.8, v_msg);
  chk('Eve 99.8 -> 100 (A)', 'Score saved: 100 (A)', v_msg);
  pr_record_score(-999, 50, v_msg);
  chk('missing enrollment', 'Rejected: enrollment not found', v_msg);
 
  ---------------------------------------------------------------
  head('7. pr_recalculate_gpa (R7, R8)');
  ---------------------------------------------------------------
  pr_recalculate_gpa(c_alice, v_old, v_new);
  chk('Alice old GPA', '3.5', TO_CHAR(v_old));
  chk('Alice new GPA = avg(80,90)/25', '3.4', TO_CHAR(v_new));
  chk('Alice GPA stored', '3.4', gpa_of(c_alice));
  pr_recalculate_gpa(c_alice, v_old, v_new);
  chk('second run: no change', TO_CHAR(v_old), TO_CHAR(v_new));
  SELECT COUNT(*) INTO v_cnt FROM registrar_students
  WHERE  action = 'GPA_UPDATE' AND student_id = c_alice;
  chk('only one GPA_UPDATE row for Alice', '1', TO_CHAR(v_cnt));
  pr_recalculate_gpa(-1, v_old, v_new);
  chk('unknown student: both OUT NULL', NULL, TO_CHAR(v_old) || TO_CHAR(v_new));
  -- Bob has no graded course: GPA must stay as it is
  pr_recalculate_gpa(c_bob, v_old, v_new);
  chk('no graded course: GPA unchanged', '2', TO_CHAR(v_new));
 
  ---------------------------------------------------------------
  head('8. pr_recalculate_all_gpas (R1, R7) - cursor batch');
  ---------------------------------------------------------------
  pr_recalculate_all_gpas(1, v_ch, v_un);
  DBMS_OUTPUT.PUT_LINE('  changed=' || v_ch || ' unchanged=' || v_un);
  chk('Dana 3.2 -> 3.5 (87.5/25)', '3.5', gpa_of(c_dana));
  chk('Eve 1.0 -> 4 (100/25)',     '4',   gpa_of(c_eve));
  chk('Carl inactive: untouched',  '1',   gpa_of(c_carl));
  chk('Bob ungraded: untouched',   '2',   gpa_of(c_bob));
  pr_recalculate_all_gpas(1, v_ch, v_un);
  chk('second batch run changes nothing', '0', TO_CHAR(v_ch));
  pr_recalculate_all_gpas(p_min_graded => 99, p_changed => v_ch, p_unchanged => v_un);
  chk('min_graded 99 -> nobody processed', '0', TO_CHAR(v_ch + v_un));
 
  ---------------------------------------------------------------
  head('9. Audit log (R8) - counts for the test students');
  ---------------------------------------------------------------
  chk('ENROLL rows',          '5', TO_CHAR(log_cnt('ENROLL')));
  chk('ENROLL_REJECTED rows', '4', TO_CHAR(log_cnt('ENROLL_REJECTED')));
  chk('SCORE rows',           '4', TO_CHAR(log_cnt('SCORE')));
  chk('SCORE_REJECTED rows',  '3', TO_CHAR(log_cnt('SCORE_REJECTED')));
  chk('GPA_UPDATE rows',      '3', TO_CHAR(log_cnt('GPA_UPDATE')));
  DBMS_OUTPUT.PUT_LINE(CHR(10) || '  LOG (test students only):');
  FOR r IN (SELECT log_id, action, student_id, course_id, details
            FROM   registrar_students
            WHERE  student_id BETWEEN 90001 AND 90005
            ORDER  BY log_id) LOOP
    DBMS_OUTPUT.PUT_LINE('  ' || RPAD(r.log_id, 4) || RPAD(r.action, 17) ||
                         RPAD(NVL(TO_CHAR(r.student_id), '-'), 7) ||
                         RPAD(NVL(TO_CHAR(r.course_id), '-'), 7) || r.details);
  END LOOP;
 
  ---------------------------------------------------------------
  head('10. pr_course_report (cursor report)');
  ---------------------------------------------------------------
  pr_course_report('Test');
 
  ---------------------------------------------------------------
  head('11. R9 - rollback leaves no trace');
  ---------------------------------------------------------------
  ROLLBACK;
  SELECT COUNT(*) INTO v_cnt FROM students WHERE student_id BETWEEN 90001 AND 90005;
  chk('test students gone after ROLLBACK', '0', TO_CHAR(v_cnt));
  SELECT COUNT(*) INTO v_cnt FROM registrar_students WHERE student_id BETWEEN 90001 AND 90005;
  chk('test log rows gone after ROLLBACK', '0', TO_CHAR(v_cnt));
 
  DBMS_OUTPUT.PUT_LINE(CHR(10) || '==================================================');
  DBMS_OUTPUT.PUT_LINE('RESULT: ' || v_pass || ' passed, ' || v_fail || ' failed');
  DBMS_OUTPUT.PUT_LINE('==================================================');
EXCEPTION
  WHEN OTHERS THEN
    ROLLBACK;
    DBMS_OUTPUT.PUT_LINE('TEST ABORTED: ' || SQLERRM);
    DBMS_OUTPUT.PUT_LINE(DBMS_UTILITY.FORMAT_ERROR_BACKTRACE);
END;
/
 
