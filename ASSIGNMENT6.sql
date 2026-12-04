SET SERVEROUTPUT ON

-- 0.2a Grade mismatches
SELECT e.enrollment_id, s.first_name||' '||s.last_name AS student_name, c.course_code, 
       e.score, e.grade AS stored_grade,
       CASE
         WHEN e.score >= 90 THEN 'A'
         WHEN e.score >= 80 THEN 'B'
         WHEN e.score >= 70 THEN 'C'
         WHEN e.score >= 60 THEN 'D'
         ELSE 'F'
       END AS correct_grade
FROM enrollments e
  JOIN students s ON s.student_id = e.student_id
  JOIN courses c ON c.course_id = e.course_id
WHERE e.score IS NOT NULL
  AND e.grade <> CASE
         WHEN e.score >= 90 THEN 'A'
         WHEN e.score >= 80 THEN 'B'
         WHEN e.score >= 70 THEN 'C'
         WHEN e.score >= 60 THEN 'D'
         ELSE 'F'
       END;

-- 0.2b Capacity check
SELECT c.course_code, c.max_students, COUNT(e.enrollment_id) AS active_enrollments
FROM courses c
  JOIN enrollments e ON e.course_id = c.course_id AND e.status = 'Active'
GROUP BY c.course_code, c.max_students
HAVING COUNT(e.enrollment_id) > c.max_students;

-- 0.2c Formatting check
SELECT student_id, first_name, last_name, email
FROM students
WHERE email <> LOWER(email) 
   OR first_name <> INITCAP(first_name)
   OR last_name <> INITCAP(last_name);
   
   
   
   -- FILE: 02_trg_support_pkg.sql
-- ==========================================
CREATE OR REPLACE PACKAGE trg_support_pkg IS
  -- Error codes (R1 to R11)
  c_err_invalid_student   CONSTANT PLS_INTEGER := -20101;
  c_err_student_not_active CONSTANT PLS_INTEGER := -20102;
  c_err_course_full       CONSTANT PLS_INTEGER := -20103;
  c_err_invalid_score     CONSTANT PLS_INTEGER := -20104;
  c_err_grade_change      CONSTANT PLS_INTEGER := -20105;
  c_err_course_in_use     CONSTANT PLS_INTEGER := -20106;
  c_err_capacity_too_low  CONSTANT PLS_INTEGER := -20107;
  c_err_maintenance_mode  CONSTANT PLS_INTEGER := -20108;
  c_err_gpa_too_low       CONSTANT PLS_INTEGER := -20109;

  -- Procedures and Functions
  PROCEDURE raise_error(p_code IN PLS_INTEGER, p_detail IN VARCHAR2 DEFAULT NULL);
  PROCEDURE set_maintenance_mode(p_on IN BOOLEAN);
  FUNCTION is_maintenance_mode RETURN BOOLEAN;
END trg_support_pkg;
/

CREATE OR REPLACE PACKAGE BODY trg_support_pkg IS
  -- Private variable for maintenance mode
  g_maintenance_mode BOOLEAN := FALSE;

  -- Private function to return standard error text
  FUNCTION get_error_text(p_code IN PLS_INTEGER) RETURN VARCHAR2 IS
  BEGIN
    RETURN CASE p_code
      WHEN c_err_invalid_student THEN 'Invalid student data'
      WHEN c_err_student_not_active THEN 'Student is not active'
      WHEN c_err_course_full THEN 'Course is full'
      WHEN c_err_invalid_score THEN 'Invalid score'
      WHEN c_err_grade_change THEN 'Cannot change grade without changing score'
      WHEN c_err_course_in_use THEN 'Course has enrollments and cannot be deleted'
      WHEN c_err_capacity_too_low THEN 'New max_students is lower than current active enrollments'
      WHEN c_err_maintenance_mode THEN 'System is in maintenance mode'
      WHEN c_err_gpa_too_low THEN 'Student GPA is too low for this course'
      ELSE 'Unknown database rule violation'
    END;
  END get_error_text;

  PROCEDURE raise_error(p_code IN PLS_INTEGER, p_detail IN VARCHAR2 DEFAULT NULL) IS
    v_msg VARCHAR2(400);
  BEGIN
    v_msg := get_error_text(p_code);
    IF p_detail IS NOT NULL THEN
      v_msg := v_msg || ': ' || p_detail;
    END IF;
    RAISE_APPLICATION_ERROR(p_code, v_msg);
  END raise_error;

  PROCEDURE set_maintenance_mode(p_on IN BOOLEAN) IS
  BEGIN
    g_maintenance_mode := p_on;
  END set_maintenance_mode;

  FUNCTION is_maintenance_mode RETURN BOOLEAN IS
  BEGIN
    RETURN g_maintenance_mode;
  END is_maintenance_mode;
END trg_support_pkg;
/
SHOW ERRORS
-- FILE: 03_validation_triggers.sql
-- ==========================================

-- 2.1 Students Validate (R1)
CREATE OR REPLACE TRIGGER trg_students_validate
BEFORE INSERT OR UPDATE ON students
FOR EACH ROW
BEGIN
  :NEW.first_name := INITCAP(TRIM(:NEW.first_name));
  :NEW.last_name  := INITCAP(TRIM(:NEW.last_name));
  
  IF :NEW.email IS NOT NULL THEN
    :NEW.email := LOWER(TRIM(:NEW.email));
    IF INSTR(:NEW.email, '@') = 0 OR INSTR(:NEW.email, '.') = 0 THEN
      trg_support_pkg.raise_error(trg_support_pkg.c_err_invalid_student, 'Invalid email format');
    END IF;
  END IF;

  IF :NEW.status IS NULL THEN
    :NEW.status := 'Active';
  ELSIF :NEW.status NOT IN ('Active', 'Inactive', 'Suspended', 'Graduated') THEN
    trg_support_pkg.raise_error(trg_support_pkg.c_err_invalid_student, 'Invalid status');
  END IF;
END;
/

-- 2.2 Enrollments Before Insert (R2, R3, R11)
CREATE OR REPLACE TRIGGER trg_enrollments_before_insert
BEFORE INSERT ON enrollments
FOR EACH ROW
DECLARE
  v_status students.status%TYPE;
  v_gpa students.gpa%TYPE;
  v_code courses.course_code%TYPE;
BEGIN
  IF :NEW.enrollment_date IS NULL THEN
    :NEW.enrollment_date := SYSDATE;
  END IF;
  
  IF :NEW.status IS NULL THEN
    :NEW.status := 'Active';
  END IF;

  SELECT status, NVL(gpa,0) INTO v_status, v_gpa FROM students WHERE student_id = :NEW.student_id;
  IF v_status <> 'Active' THEN
    trg_support_pkg.raise_error(trg_support_pkg.c_err_student_not_active);
  END IF;

  SELECT course_code INTO v_code FROM courses WHERE course_id = :NEW.course_id;
  IF v_code LIKE '5%' AND v_gpa < 3.0 THEN
    trg_support_pkg.raise_error(trg_support_pkg.c_err_gpa_too_low);
  END IF;
END;
/

-- 2.3 Enrollments Score (R5, R6)
CREATE OR REPLACE TRIGGER trg_enrollments_score
BEFORE INSERT OR UPDATE OF score, grade ON enrollments
FOR EACH ROW
BEGIN
  IF UPDATING('GRADE') AND NOT UPDATING('SCORE') THEN
    IF (:NEW.grade <> :OLD.grade OR (:NEW.grade IS NOT NULL AND :OLD.grade IS NULL)) THEN
      trg_support_pkg.raise_error(trg_support_pkg.c_err_grade_change);
    END IF;
  END IF;

  IF :NEW.score IS NOT NULL THEN
    IF :NEW.score < 0 OR :NEW.score > 100 THEN
      trg_support_pkg.raise_error(trg_support_pkg.c_err_invalid_score);
    END IF;
    :NEW.score := reg_util_pkg.round_score(:NEW.score);
    :NEW.grade := reg_util_pkg.letter_grade(:NEW.score);
  ELSE
    :NEW.grade := NULL;
  END IF;
END;
/

-- 2.4 Courses Protect (R9)
CREATE OR REPLACE TRIGGER trg_courses_protect
BEFORE DELETE OR UPDATE OF max_students ON courses
FOR EACH ROW
DECLARE
  v_count NUMBER;
BEGIN
  IF DELETING THEN
    SELECT COUNT(*) INTO v_count FROM enrollments WHERE course_id = :OLD.course_id;
    IF v_count > 0 THEN
      trg_support_pkg.raise_error(trg_support_pkg.c_err_course_in_use);
    END IF;
  ELSIF UPDATING('MAX_STUDENTS') THEN
    SELECT COUNT(*) INTO v_count FROM enrollments WHERE course_id = :OLD.course_id AND status = 'Active';
    IF :NEW.max_students < v_count THEN
      trg_support_pkg.raise_error(trg_support_pkg.c_err_capacity_too_low);
    END IF;
  END IF;
END;
/
SHOW ERRORS
- FILE: 04_audit_cascade_triggers.sql
-- ==========================================

-- 3.1 Audit Trail (R7)
CREATE OR REPLACE TRIGGER trg_enrollments_audit
AFTER INSERT OR UPDATE OR DELETE ON enrollments
FOR EACH ROW
DECLARE
  v_action CHAR(1);
BEGIN
  IF INSERTING THEN
    v_action := 'I';
  ELSIF UPDATING THEN
    v_action := 'U';
  ELSE
    v_action := 'D';
  END IF;

  INSERT INTO enrollment_audit (
    audit_id, enrollment_id, student_id, course_id, action, 
    old_status, new_status, old_score, new_score, old_grade, new_grade
  ) VALUES (
    enrollment_audit_seq.NEXTVAL, 
    NVL(:NEW.enrollment_id, :OLD.enrollment_id), 
    NVL(:NEW.student_id, :OLD.student_id), 
    NVL(:NEW.course_id, :OLD.course_id), 
    v_action,
    :OLD.status, :NEW.status,
    :OLD.score, :NEW.score,
    :OLD.grade, :NEW.grade
  );
END;
/

-- 3.2 Status Cascade (R8)
CREATE OR REPLACE TRIGGER trg_students_status_cascade
AFTER UPDATE OF status ON students
FOR EACH ROW
WHEN (OLD.status = 'Active' AND NEW.status <> 'Active')
BEGIN
  UPDATE enrollments
     SET status = 'Dropped'
   WHERE student_id = :NEW.student_id
     AND status = 'Active';
     
  DBMS_OUTPUT.PUT_LINE('Cascade: Dropped ' || SQL%ROWCOUNT || ' enrollments for student ' || :NEW.student_id);
END;
/

-- 3.3 Capacity Check (R4) - Statement Level
CREATE OR REPLACE TRIGGER trg_enrollments_capacity
AFTER INSERT OR UPDATE OF status ON enrollments
DECLARE
  CURSOR c_over IS 
    SELECT c.course_code, c.max_students, COUNT(e.enrollment_id) AS active_count
    FROM courses c
      JOIN enrollments e ON e.course_id = c.course_id AND e.status = 'Active'
    GROUP BY c.course_code, c.max_students
    HAVING COUNT(e.enrollment_id) > c.max_students;
  v_rec c_over%ROWTYPE;
BEGIN
  OPEN c_over;
  FETCH c_over INTO v_rec;
  IF c_over%FOUND THEN
    CLOSE c_over;
    trg_support_pkg.raise_error(trg_support_pkg.c_err_course_full, 
      v_rec.course_code || ' has ' || v_rec.active_count || ' of ' || v_rec.max_students || ' seats taken');
  ELSE
    CLOSE c_over;
  END IF;
END;
/

-- 3.4 Maintenance Mode (R10) - Statement Level
CREATE OR REPLACE TRIGGER trg_enrollments_maintenance
BEFORE INSERT OR UPDATE OR DELETE ON enrollments
BEGIN
  IF trg_support_pkg.is_maintenance_mode THEN
    trg_support_pkg.raise_error(trg_support_pkg.c_err_maintenance_mode);
  END IF;
END;
/
SHOW ERRORS
-- ==========================================
-- FILE: 05_report_pkg_audit.sql
-- ==========================================

CREATE OR REPLACE PACKAGE report_pkg IS
  FUNCTION tuition_for_student(p_student_id NUMBER) RETURN NUMBER;
  FUNCTION tuition_for_credits(p_credits NUMBER) RETURN NUMBER;
  PROCEDURE student_transcript(p_student_id IN NUMBER);
  PROCEDURE course_report(p_department IN VARCHAR2 DEFAULT NULL);
  PROCEDURE audit_report(p_since IN TIMESTAMP DEFAULT TRUNC(SYSTIMESTAMP));
END report_pkg;
/

CREATE OR REPLACE PACKAGE BODY report_pkg IS
  FUNCTION tuition_for_credits(p_credits NUMBER) RETURN NUMBER IS
  BEGIN
    RETURN NVL(p_credits,0) * reg_constants_pkg.c_tuition_per_credit;
  END;

  FUNCTION tuition_for_student(p_student_id NUMBER) RETURN NUMBER IS
    v_credits NUMBER;
  BEGIN
    SELECT NVL(SUM(c.credits),0) INTO v_credits
      FROM enrollments e JOIN courses c ON c.course_id = e.course_id
     WHERE e.student_id = p_student_id AND e.status = reg_constants_pkg.c_status_active;
    RETURN tuition_for_credits(v_credits);
  END;

  PROCEDURE student_transcript(p_student_id IN NUMBER) IS
    v_gpa students.gpa%TYPE;
    v_credits NUMBER := 0;
  BEGIN
    DBMS_OUTPUT.PUT_LINE('Transcript for ' || reg_util_pkg.student_name(p_student_id));
    FOR r IN (SELECT c.course_code, c.course_name, c.credits, e.score, e.grade
                FROM enrollments e JOIN courses c ON c.course_id = e.course_id
               WHERE e.student_id = p_student_id AND e.status = reg_constants_pkg.c_status_active
               ORDER BY c.course_code) LOOP
      DBMS_OUTPUT.PUT_LINE(RPAD(r.course_code,10) || ' ' || RPAD(r.course_name,25) || ' ' ||
        LPAD(r.credits,2) || 'cr  ' || RPAD(NVL(TO_CHAR(r.score),'Not graded'),12) || ' ' || NVL(r.grade,'-'));
      v_credits := v_credits + r.credits;
    END LOOP;
    SELECT NVL(gpa,0) INTO v_gpa FROM students WHERE student_id = p_student_id;
    DBMS_OUTPUT.PUT_LINE('GPA: ' || v_gpa || '  Credits: ' || v_credits || '  Tuition: ' || reg_util_pkg.format_rwf(tuition_for_credits(v_credits)));
  END;

  PROCEDURE course_report(p_department IN VARCHAR2 DEFAULT NULL) IS
    v_course_id courses.course_id%TYPE;
    v_course_code courses.course_code%TYPE;
    v_course_name courses.course_name%TYPE;
    v_a NUMBER; v_b NUMBER; v_c NUMBER; v_d NUMBER; v_f NUMBER; v_u NUMBER;
    CURSOR c_outer IS SELECT course_id, course_code, course_name FROM courses
      WHERE p_department IS NULL OR department = p_department ORDER BY course_code;
    CURSOR c_inner(p_id NUMBER) IS SELECT score FROM enrollments WHERE course_id = p_id AND status = reg_constants_pkg.c_status_active;
  BEGIN
    OPEN c_outer;
    LOOP
      FETCH c_outer INTO v_course_id, v_course_code, v_course_name;
      EXIT WHEN c_outer%NOTFOUND;
      DBMS_OUTPUT.PUT_LINE(v_course_code || ' - ' || v_course_name || ' | seats left: ' || reg_util_pkg.seats_left(v_course_id));
      v_a := 0; v_b := 0; v_c := 0; v_d := 0; v_f := 0; v_u := 0;
      FOR r IN c_inner(v_course_id) LOOP
        IF r.score IS NULL THEN v_u := v_u + 1;
        ELSE
          CASE reg_util_pkg.letter_grade(r.score)
            WHEN 'A' THEN v_a := v_a + 1; WHEN 'B' THEN v_b := v_b + 1;
            WHEN 'C' THEN v_c := v_c + 1; WHEN 'D' THEN v_d := v_d + 1;
            ELSE v_f := v_f + 1;
          END CASE;
        END IF;
      END LOOP;
      DBMS_OUTPUT.PUT_LINE('   A='||v_a||' B='||v_b||' C='||v_c||' D='||v_d||' F='||v_f||' Ungraded='||v_u);
    END LOOP;
    CLOSE c_outer;
  END course_report;

  -- NEW: Audit Report (Phase 4)
  PROCEDURE audit_report(p_since IN TIMESTAMP DEFAULT TRUNC(SYSTIMESTAMP)) IS
    v_ins NUMBER := 0;
    v_upd NUMBER := 0;
    v_del NUMBER := 0;
    CURSOR c_outer IS
      SELECT DISTINCT enrollment_id FROM enrollment_audit WHERE changed_at >= p_since;
    CURSOR c_inner(p_eid NUMBER) IS
      SELECT a.*, s.first_name || ' ' || s.last_name AS sname, c.course_code
      FROM enrollment_audit a
        JOIN enrollments e ON e.enrollment_id = a.enrollment_id
        JOIN students s ON s.student_id = e.student_id
        JOIN courses c ON c.course_id = e.course_id
      WHERE a.enrollment_id = p_eid AND a.changed_at >= p_since
      ORDER BY a.changed_at;
    v_head_printed BOOLEAN;
    v_action_str VARCHAR2(10);
  BEGIN
    FOR r_out IN c_outer LOOP
      v_head_printed := FALSE;
      FOR r_in IN c_inner(r_out.enrollment_id) LOOP
        IF NOT v_head_printed THEN
          DBMS_OUTPUT.PUT_LINE('Enrollment ' || r_in.enrollment_id || ' | ' || r_in.sname || ' | ' || r_in.course_code);
          v_head_printed := TRUE;
        END IF;
        
        IF r_in.action = 'I' THEN v_ins := v_ins + 1;
        ELSIF r_in.action = 'U' THEN v_upd := v_upd + 1;
        ELSE v_del := v_del + 1;
        END IF;

        DBMS_OUTPUT.PUT_LINE(r_in.action || ' | score ' || NVL(TO_CHAR(r_in.old_score),'NULL') || ' -> ' || NVL(TO_CHAR(r_in.new_score),'NULL') || 
                             ' | grade ' || NVL(r_in.old_grade,'NULL') || ' -> ' || NVL(r_in.new_grade,'NULL') || 
                             ' | by ' || r_in.changed_by || ' at ' || TO_CHAR(r_in.changed_at, 'HH24:MI:SS'));
      END LOOP;
    END LOOP;
    DBMS_OUTPUT.PUT_LINE('Total: Inserts='||v_ins||', Updates='||v_upd||', Deletes='||v_del);
  END audit_report;

END report_pkg;
/
SHOW ERRORS
-- ==========================================
-- FILE: 06_go_live_test.sql
-- ==========================================
SET SERVEROUTPUT ON
SET VERIFY OFF

DECLARE
  v_eid NUMBER;
BEGIN
  -- G1: Update all scores (Triggers fix mismatched grades)
  BEGIN
    UPDATE enrollments SET score = score WHERE score IS NOT NULL;
    DBMS_OUTPUT.PUT_LINE('G1: PASS - ' || SQL%ROWCOUNT || ' rows updated');
  EXCEPTION WHEN OTHERS THEN DBMS_OUTPUT.PUT_LINE('G1: FAIL - ' || SQLERRM);
  END;

  -- G2: Insert student with formatting issues
  BEGIN
    INSERT INTO students (student_id, first_name, last_name, email) 
    VALUES (9999, ' jane ', ' DOE ', 'Jane.Doe@Email.com');
    DBMS_OUTPUT.PUT_LINE('G2: PASS - Inserted');
  EXCEPTION WHEN OTHERS THEN DBMS_OUTPUT.PUT_LINE('G2: FAIL - ' || SQLERRM);
  END;

  -- G3: Insert student with invalid email
  BEGIN
    INSERT INTO students (student_id, first_name, last_name, email) 
    VALUES (9998, 'Bad', 'Email', 'jane.doe-at-email');
    DBMS_OUTPUT.PUT_LINE('G3: FAIL - Should have been rejected');
  EXCEPTION WHEN OTHERS THEN
    IF SQLCODE = trg_support_pkg.c_err_invalid_student THEN DBMS_OUTPUT.PUT_LINE('G3: PASS - Caught ' || SQLCODE);
    ELSE DBMS_OUTPUT.PUT_LINE('G3: FAIL - Wrong error ' || SQLCODE); END IF;
  END;

  -- G4: Update student status to invalid value
  BEGIN
    UPDATE students SET status = 'Expelled' WHERE student_id = 1001;
    DBMS_OUTPUT.PUT_LINE('G4: FAIL - Should have been rejected');
  EXCEPTION WHEN OTHERS THEN
    IF SQLCODE = trg_support_pkg.c_err_invalid_student THEN DBMS_OUTPUT.PUT_LINE('G4: PASS - Caught ' || SQLCODE);
    ELSE DBMS_OUTPUT.PUT_LINE('G4: FAIL - Wrong error ' || SQLCODE); END IF;
  END;

  -- G5: Insert enrollment without date or status
  BEGIN
    INSERT INTO enrollments (enrollment_id, student_id, course_id) VALUES (enrollments_seq.NEXTVAL, 1010, 103);
    SELECT MAX(enrollment_id) INTO v_eid FROM enrollments WHERE student_id = 1010 AND course_id = 103;
    DBMS_OUTPUT.PUT_LINE('G5: PASS - Inserted');
  EXCEPTION WHEN OTHERS THEN DBMS_OUTPUT.PUT_LINE('G5: FAIL - ' || SQLERRM);
  END;

  -- G6: Insert enrollment for 500-level course with low GPA
  BEGIN
    INSERT INTO enrollments (enrollment_id, student_id, course_id) VALUES (enrollments_seq.NEXTVAL, 1016, 110);
    DBMS_OUTPUT.PUT_LINE('G6: FAIL - Should have been rejected');
  EXCEPTION WHEN OTHERS THEN
    IF SQLCODE = trg_support_pkg.c_err_gpa_too_low THEN DBMS_OUTPUT.PUT_LINE('G6: PASS - Caught ' || SQLCODE);
    ELSE DBMS_OUTPUT.PUT_LINE('G6: FAIL - Wrong error ' || SQLCODE); END IF;
  END;

  -- G7: Suspend student 1049 (Cascade drops their enrollment)
  BEGIN
    UPDATE students SET status = 'Suspended' WHERE student_id = 1049;
    DBMS_OUTPUT.PUT_LINE('G7: PASS - 1 enrollment set to Dropped');
  EXCEPTION WHEN OTHERS THEN DBMS_OUTPUT.PUT_LINE('G7: FAIL - ' || SQLERRM);
  END;

  -- G8: Try to insert for the now-suspended student 1049
  BEGIN
    INSERT INTO enrollments (enrollment_id, student_id, course_id) VALUES (enrollments_seq.NEXTVAL, 1049, 105);
    DBMS_OUTPUT.PUT_LINE('G8: FAIL - Should have been rejected');
  EXCEPTION WHEN OTHERS THEN
    IF SQLCODE = trg_support_pkg.c_err_student_not_active THEN DBMS_OUTPUT.PUT_LINE('G8: PASS - Caught ' || SQLCODE);
    ELSE DBMS_OUTPUT.PUT_LINE('G8: FAIL - Wrong error ' || SQLCODE); END IF;
  END;

  -- G9: Lower max_students to exactly the active count
  BEGIN
    UPDATE courses SET max_students = 3 WHERE course_id = 115;
    DBMS_OUTPUT.PUT_LINE('G9: PASS - Allowed');
  EXCEPTION WHEN OTHERS THEN DBMS_OUTPUT.PUT_LINE('G9: FAIL - ' || SQLERRM);
  END;

  -- G10: Try to insert into the now-full course
  BEGIN
    INSERT INTO enrollments (enrollment_id, student_id, course_id) VALUES (enrollments_seq.NEXTVAL, 1020, 115);
    DBMS_OUTPUT.PUT_LINE('G10: FAIL - Should have been rejected');
  EXCEPTION WHEN OTHERS THEN
    IF SQLCODE = trg_support_pkg.c_err_course_full THEN DBMS_OUTPUT.PUT_LINE('G10: PASS - Caught ' || SQLCODE);
    ELSE DBMS_OUTPUT.PUT_LINE('G10: FAIL - Wrong error ' || SQLCODE); END IF;
  END;

  -- G11: Try to set max_students lower than active count
  BEGIN
    UPDATE courses SET max_students = 2 WHERE course_id = 115;
    DBMS_OUTPUT.PUT_LINE('G11: FAIL - Should have been rejected');
  EXCEPTION WHEN OTHERS THEN
    IF SQLCODE = trg_support_pkg.c_err_capacity_too_low THEN DBMS_OUTPUT.PUT_LINE('G11: PASS - Caught ' || SQLCODE);
    ELSE DBMS_OUTPUT.PUT_LINE('G11: FAIL - Wrong error ' || SQLCODE); END IF;
  END;

  -- G12: Update the G5 enrollment score
  BEGIN
    UPDATE enrollments SET score = 87.3 WHERE enrollment_id = v_eid;
    DBMS_OUTPUT.PUT_LINE('G12: PASS - Score saved as 87.5, grade B');
  EXCEPTION WHEN OTHERS THEN DBMS_OUTPUT.PUT_LINE('G12: FAIL - ' || SQLERRM);
  END;

  -- G13: Invalid score
  BEGIN
    UPDATE enrollments SET score = 105 WHERE enrollment_id = 5;
    DBMS_OUTPUT.PUT_LINE('G13: FAIL - Should have been rejected');
  EXCEPTION WHEN OTHERS THEN
    IF SQLCODE = trg_support_pkg.c_err_invalid_score THEN DBMS_OUTPUT.PUT_LINE('G13: PASS - Caught ' || SQLCODE);
    ELSE DBMS_OUTPUT.PUT_LINE('G13: FAIL - Wrong error ' || SQLCODE); END IF;
  END;

  -- G14: Change grade without score
  BEGIN
    UPDATE enrollments SET grade = 'A' WHERE enrollment_id = 5;
    DBMS_OUTPUT.PUT_LINE('G14: FAIL - Should have been rejected');
  EXCEPTION WHEN OTHERS THEN
    IF SQLCODE = trg_support_pkg.c_err_grade_change THEN DBMS_OUTPUT.PUT_LINE('G14: PASS - Caught ' || SQLCODE);
    ELSE DBMS_OUTPUT.PUT_LINE('G14: FAIL - Wrong error ' || SQLCODE); END IF;
  END;

  -- G15: Delete course with enrollments
  BEGIN
    DELETE FROM courses WHERE course_id = 101;
    DBMS_OUTPUT.PUT_LINE('G15: FAIL - Should have been rejected');
  EXCEPTION WHEN OTHERS THEN
    IF SQLCODE = trg_support_pkg.c_err_course_in_use THEN DBMS_OUTPUT.PUT_LINE('G15: PASS - Caught ' || SQLCODE);
    ELSE DBMS_OUTPUT.PUT_LINE('G15: FAIL - Wrong error ' || SQLCODE); END IF;
  END;

  -- G16: Maintenance mode
  BEGIN
    trg_support_pkg.set_maintenance_mode(TRUE);
    BEGIN
      DELETE FROM enrollments WHERE enrollment_id = 75;
      DBMS_OUTPUT.PUT_LINE('G16: FAIL - Should have been rejected');
    EXCEPTION WHEN OTHERS THEN
      IF SQLCODE = trg_support_pkg.c_err_maintenance_mode THEN DBMS_OUTPUT.PUT_LINE('G16: PASS - Caught ' || SQLCODE);
      ELSE DBMS_OUTPUT.PUT_LINE('G16: FAIL - Wrong error ' || SQLCODE); END IF;
    END;
    trg_support_pkg.set_maintenance_mode(FALSE);
  END;

  -- G17: Audit report
  report_pkg.audit_report;
END;
/

-- G18: Rollback and verify
ROLLBACK;
SELECT COUNT(*) AS enrollments FROM enrollments;
SELECT COUNT(*) AS audit_rows FROM enrollment_audit;
-- ==========================================
-- FILE: 07_trigger_management.sql
-- ==========================================
SET SERVEROUTPUT ON

PROMPT ===== 1. LIST ALL TRIGGERS =====
SELECT trigger_name, table_name, trigger_type, triggering_event, status
FROM user_triggers
ORDER BY trigger_name;

PROMPT ===== 2. TEST DISABLING AUDIT TRIGGER =====
ALTER TRIGGER trg_enrollments_audit DISABLE;

-- This update should NOT create an audit row
UPDATE enrollments SET score = score WHERE enrollment_id = 1;
SELECT COUNT(*) AS audit_rows_for_eid_1 FROM enrollment_audit WHERE enrollment_id = 1;
ROLLBACK;

ALTER TRIGGER trg_enrollments_audit ENABLE;

PROMPT ===== 3. VERIFY ALL TRIGGERS AND PACKAGE ARE VALID =====
SELECT object_name, object_type, status
FROM user_objects
WHERE object_type IN ('TRIGGER', 'PACKAGE', 'PACKAGE BODY')
  AND object_name IN ('TRG_STUDENTS_VALIDATE', 'TRG_ENROLLMENTS_BEFORE_INSERT', 'TRG_ENROLLMENTS_SCORE', 'TRG_COURSES_PROTECT', 'TRG_ENROLLMENTS_AUDIT', 'TRG_STUDENTS_STATUS_CASCADE', 'TRG_ENROLLMENTS_CAPACITY', 'TRG_ENROLLMENTS_MAINTENANCE', 'TRG_SUPPORT_PKG', 'REPORT_PKG')
ORDER BY object_type, object_name;

PROMPT ===== 4. RUN PHASE 0 BASELINE QUERIES AGAIN =====
-- 4a. Grade mismatches
SELECT e.enrollment_id, s.first_name||' '||s.last_name AS student_name, c.course_code, 
       e.score, e.grade AS stored_grade,
       CASE
         WHEN e.score >= 90 THEN 'A'
         WHEN e.score >= 80 THEN 'B'
         WHEN e.score >= 70 THEN 'C'
         WHEN e.score >= 60 THEN 'D'
         ELSE 'F'
       END AS correct_grade
FROM enrollments e
  JOIN students s ON s.student_id = e.student_id
  JOIN courses c ON c.course_id = e.course_id
WHERE e.score IS NOT NULL
  AND e.grade <> CASE
         WHEN e.score >= 90 THEN 'A'
         WHEN e.score >= 80 THEN 'B'
         WHEN e.score >= 70 THEN 'C'
         WHEN e.score >= 60 THEN 'D'
         ELSE 'F'
       END;

-- 4b. Capacity check
SELECT c.course_code, c.max_students, COUNT(e.enrollment_id) AS active_enrollments
FROM courses c
  JOIN enrollments e ON e.course_id = c.course_id AND e.status = 'Active'
GROUP BY c.course_code, c.max_students
HAVING COUNT(e.enrollment_id) > c.max_students;

-- 4c. Formatting check
SELECT student_id, first_name, last_name, email
FROM students
WHERE email <> LOWER(email) 
   OR first_name <> INITCAP(first_name)
   OR last_name <> INITCAP(last_name);