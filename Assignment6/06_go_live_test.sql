-- ===========================================
-- Assignment 6 - Phase 5: Go-Live Test (plain SQL, one transaction)
-- Author : NIYOYITA Larissa Daniella | ID: 29556
-- Run in SQL Developer with F5 (Run Script). No COMMIT anywhere:
-- the single ROLLBACK at the end undoes the whole test.
-- ===========================================
SET SERVEROUTPUT ON SIZE 1000000
SET AUTOCOMMIT OFF

VARIABLE v_enr NUMBER

-- G1: UPDATE enrollments SET score = score  (expect all graded rows updated, 0 mismatches)
DECLARE
    v_expected PLS_INTEGER;
    v_updated  PLS_INTEGER;
    v_before   PLS_INTEGER;
    v_after    PLS_INTEGER;

    FUNCTION mismatches RETURN PLS_INTEGER IS
        v PLS_INTEGER;
    BEGIN
        SELECT COUNT(*) INTO v
          FROM enrollments e
         WHERE (e.score IS NOT NULL OR e.grade IS NOT NULL)
           AND LNNVL(e.grade = CASE
                                  WHEN e.score >= 90 THEN 'A'
                                  WHEN e.score >= 80 THEN 'B'
                                  WHEN e.score >= 70 THEN 'C'
                                  WHEN e.score >= 60 THEN 'D'
                                  WHEN e.score IS NOT NULL THEN 'F'
                               END);
        RETURN v;
    END;
BEGIN
    SELECT COUNT(*) INTO v_expected FROM enrollments WHERE score IS NOT NULL;
    v_before := mismatches;

    UPDATE enrollments SET score = score WHERE score IS NOT NULL;
    v_updated := SQL%ROWCOUNT;

    v_after := mismatches;

    IF v_updated = v_expected AND v_after = 0 THEN
        DBMS_OUTPUT.PUT_LINE('G1 PASS: ' || v_updated || ' rows updated; mismatches '
                             || v_before || ' -> ' || v_after);
    ELSE
        DBMS_OUTPUT.PUT_LINE('G1 FAIL: updated=' || v_updated || ' expected=' || v_expected ||
                             ' mismatches after=' || v_after);
    END IF;
EXCEPTION WHEN OTHERS THEN
    DBMS_OUTPUT.PUT_LINE('G1 FAIL: ' || SQLERRM);
END;
/

-- G2: valid student, untidy input, no status
DECLARE
    v_id   students.student_id%TYPE;
    v_info VARCHAR2(300);
BEGIN
    SELECT MAX(student_id) + 1 INTO v_id FROM students;
    INSERT INTO students (student_id, first_name, last_name, email)
    VALUES (v_id, ' jane ', ' DOE', 'Jane.Doe@Email.com');

    SELECT first_name || ' / ' || last_name || ' / ' || email || ' / ' || status
      INTO v_info FROM students WHERE student_id = v_id;

    IF v_info = 'Jane / Doe / jane.doe@email.com / Active' THEN
        DBMS_OUTPUT.PUT_LINE('G2 PASS: ' || v_info);
    ELSE
        DBMS_OUTPUT.PUT_LINE('G2 FAIL: ' || v_info);
    END IF;
EXCEPTION WHEN OTHERS THEN
    DBMS_OUTPUT.PUT_LINE('G2 FAIL: ' || SQLERRM);
END;
/

-- G3: invalid e-mail -> -20101
BEGIN
    INSERT INTO students (student_id, first_name, last_name, email)
    VALUES ((SELECT MAX(student_id) + 1 FROM students), 'x', 'y', 'jane.doe-at-email');
    DBMS_OUTPUT.PUT_LINE('G3 FAIL: no error');
EXCEPTION WHEN OTHERS THEN
    IF SQLCODE = trg_support_pkg.c_err_invalid_student THEN
        DBMS_OUTPUT.PUT_LINE('G3 PASS: ' || SQLERRM);
    ELSE
        DBMS_OUTPUT.PUT_LINE('G3 FAIL: ' || SQLERRM);
    END IF;
END;
/

-- G4: invalid status -> -20101
BEGIN
    UPDATE students SET status = 'Expelled' WHERE student_id = 1001;
    DBMS_OUTPUT.PUT_LINE('G4 FAIL: no error');
EXCEPTION WHEN OTHERS THEN
    IF SQLCODE = trg_support_pkg.c_err_invalid_student THEN
        DBMS_OUTPUT.PUT_LINE('G4 PASS: ' || SQLERRM);
    ELSE
        DBMS_OUTPUT.PUT_LINE('G4 FAIL: ' || SQLERRM);
    END IF;
END;
/

-- G5: enrollment defaults (ID kept in :v_enr for G12)
DECLARE
    v_date   enrollments.enrollment_date%TYPE;
    v_status enrollments.status%TYPE;
BEGIN
    SELECT MAX(enrollment_id) + 1 INTO :v_enr FROM enrollments;
    INSERT INTO enrollments (enrollment_id, student_id, course_id)
    VALUES (:v_enr, 1010, 103);

    SELECT enrollment_date, status INTO v_date, v_status
      FROM enrollments WHERE enrollment_id = :v_enr;

    IF TRUNC(v_date) = TRUNC(SYSDATE) AND v_status = 'Active' THEN
        DBMS_OUTPUT.PUT_LINE('G5 PASS: enrollment ' || :v_enr || ' date=' ||
                             TO_CHAR(v_date, 'DD-MON-YYYY') || ' status=' || v_status);
    ELSE
        DBMS_OUTPUT.PUT_LINE('G5 FAIL: date=' || v_date || ' status=' || v_status);
    END IF;
EXCEPTION WHEN OTHERS THEN
    DBMS_OUTPUT.PUT_LINE('G5 FAIL: ' || SQLERRM);
END;
/

-- G6: GPA too low for a 500-level course -> -20109
BEGIN
    INSERT INTO enrollments (enrollment_id, student_id, course_id)
    VALUES ((SELECT MAX(enrollment_id) + 1 FROM enrollments), 1016, 110);
    DBMS_OUTPUT.PUT_LINE('G6 FAIL: no error');
EXCEPTION WHEN OTHERS THEN
    IF SQLCODE = trg_support_pkg.c_err_gpa_too_low THEN
        DBMS_OUTPUT.PUT_LINE('G6 PASS: ' || SQLERRM);
    ELSE
        DBMS_OUTPUT.PUT_LINE('G6 FAIL: ' || SQLERRM);
    END IF;
END;
/

-- G7: suspending student 1049 drops his/her Active enrollments
DECLARE
    v_before PLS_INTEGER;
    v_after  PLS_INTEGER;
BEGIN
    SELECT COUNT(*) INTO v_before FROM enrollments
     WHERE student_id = 1049 AND status = 'Active';

    UPDATE students SET status = 'Suspended' WHERE student_id = 1049;

    SELECT COUNT(*) INTO v_after FROM enrollments
     WHERE student_id = 1049 AND status = 'Active';

    IF v_before = 1 AND v_after = 0 THEN
        DBMS_OUTPUT.PUT_LINE('G7 PASS: ' || v_before || ' enrollment set to Dropped');
    ELSE
        DBMS_OUTPUT.PUT_LINE('G7 FAIL: active before=' || v_before || ' after=' || v_after);
    END IF;
EXCEPTION WHEN OTHERS THEN
    DBMS_OUTPUT.PUT_LINE('G7 FAIL: ' || SQLERRM);
END;
/

-- G8: enroll a non-Active student -> -20102
BEGIN
    INSERT INTO enrollments (enrollment_id, student_id, course_id)
    VALUES ((SELECT MAX(enrollment_id) + 1 FROM enrollments), 1049, 105);
    DBMS_OUTPUT.PUT_LINE('G8 FAIL: no error');
EXCEPTION WHEN OTHERS THEN
    IF SQLCODE = trg_support_pkg.c_err_student_not_active THEN
        DBMS_OUTPUT.PUT_LINE('G8 PASS: ' || SQLERRM);
    ELSE
        DBMS_OUTPUT.PUT_LINE('G8 FAIL: ' || SQLERRM);
    END IF;
END;
/

-- G9: max_students = 3 allowed (3 Active enrollments)
DECLARE
    v_max   courses.max_students%TYPE;
    v_activ PLS_INTEGER;
BEGIN
    UPDATE courses SET max_students = 3 WHERE course_id = 115;
    SELECT max_students INTO v_max FROM courses WHERE course_id = 115;
    SELECT COUNT(*) INTO v_activ FROM enrollments
     WHERE course_id = 115 AND status = 'Active';
    IF v_max = 3 AND v_activ = 3 THEN
        DBMS_OUTPUT.PUT_LINE('G9 PASS: max_students=3, Active=' || v_activ);
    ELSE
        DBMS_OUTPUT.PUT_LINE('G9 FAIL: max=' || v_max || ' active=' || v_activ);
    END IF;
EXCEPTION WHEN OTHERS THEN
    DBMS_OUTPUT.PUT_LINE('G9 FAIL: ' || SQLERRM);
END;
/

-- G10: course 115 is now full -> -20103, insert undone
DECLARE
    v_before PLS_INTEGER;
    v_after  PLS_INTEGER;
BEGIN
    SELECT COUNT(*) INTO v_before FROM enrollments;
    BEGIN
        INSERT INTO enrollments (enrollment_id, student_id, course_id)
        VALUES ((SELECT MAX(enrollment_id) + 1 FROM enrollments), 1020, 115);
        DBMS_OUTPUT.PUT_LINE('G10 FAIL: no error');
    EXCEPTION WHEN OTHERS THEN
        SELECT COUNT(*) INTO v_after FROM enrollments;
        IF SQLCODE = trg_support_pkg.c_err_course_full AND v_after = v_before THEN
            DBMS_OUTPUT.PUT_LINE('G10 PASS: ' || SQLERRM || ' (insert undone)');
        ELSE
            DBMS_OUTPUT.PUT_LINE('G10 FAIL: ' || SQLERRM || ' rows ' || v_before || '->' || v_after);
        END IF;
    END;
END;
/

-- G11: max_students = 2 -> -20107
BEGIN
    UPDATE courses SET max_students = 2 WHERE course_id = 115;
    DBMS_OUTPUT.PUT_LINE('G11 FAIL: no error');
EXCEPTION WHEN OTHERS THEN
    IF SQLCODE = trg_support_pkg.c_err_capacity_too_low THEN
        DBMS_OUTPUT.PUT_LINE('G11 PASS: ' || SQLERRM);
    ELSE
        DBMS_OUTPUT.PUT_LINE('G11 FAIL: ' || SQLERRM);
    END IF;
END;
/

-- G12: rounding on the G5 enrollment
DECLARE
    v_score enrollments.score%TYPE;
    v_grade enrollments.grade%TYPE;
BEGIN
    UPDATE enrollments SET score = 87.3 WHERE enrollment_id = :v_enr;
    SELECT score, grade INTO v_score, v_grade
      FROM enrollments WHERE enrollment_id = :v_enr;
    IF v_score = 87.5 AND v_grade = 'B' THEN
        DBMS_OUTPUT.PUT_LINE('G12 PASS: score=' || v_score || ' grade=' || v_grade);
    ELSE
        DBMS_OUTPUT.PUT_LINE('G12 FAIL: score=' || v_score || ' grade=' || v_grade);
    END IF;
EXCEPTION WHEN OTHERS THEN
    DBMS_OUTPUT.PUT_LINE('G12 FAIL: ' || SQLERRM);
END;
/

-- G13: score 105 -> -20104
BEGIN
    UPDATE enrollments SET score = 105 WHERE enrollment_id = 5;
    DBMS_OUTPUT.PUT_LINE('G13 FAIL: no error');
EXCEPTION WHEN OTHERS THEN
    IF SQLCODE = trg_support_pkg.c_err_invalid_score THEN
        DBMS_OUTPUT.PUT_LINE('G13 PASS: ' || SQLERRM);
    ELSE
        DBMS_OUTPUT.PUT_LINE('G13 FAIL: ' || SQLERRM);
    END IF;
END;
/

-- G14: grade changed on its own -> -20105
BEGIN
    UPDATE enrollments SET grade = 'A' WHERE enrollment_id = 5;
    DBMS_OUTPUT.PUT_LINE('G14 FAIL: no error');
EXCEPTION WHEN OTHERS THEN
    IF SQLCODE = trg_support_pkg.c_err_grade_change THEN
        DBMS_OUTPUT.PUT_LINE('G14 PASS: ' || SQLERRM);
    ELSE
        DBMS_OUTPUT.PUT_LINE('G14 FAIL: ' || SQLERRM);
    END IF;
END;
/

-- G15: delete a course that has enrollments -> -20106
BEGIN
    DELETE FROM courses WHERE course_id = 101;
    DBMS_OUTPUT.PUT_LINE('G15 FAIL: no error');
EXCEPTION WHEN OTHERS THEN
    IF SQLCODE = trg_support_pkg.c_err_course_in_use THEN
        DBMS_OUTPUT.PUT_LINE('G15 PASS: ' || SQLERRM);
    ELSE
        DBMS_OUTPUT.PUT_LINE('G15 FAIL: ' || SQLERRM);
    END IF;
END;
/

-- G16: maintenance mode on -> DELETE blocked -> mode off (same session)
DECLARE
    v_exists PLS_INTEGER;
BEGIN
    trg_support_pkg.set_maintenance_mode(TRUE);
    BEGIN
        DELETE FROM enrollments WHERE enrollment_id = 75;
        DBMS_OUTPUT.PUT_LINE('G16 FAIL: no error');
    EXCEPTION WHEN OTHERS THEN
        SELECT COUNT(*) INTO v_exists FROM enrollments WHERE enrollment_id = 75;
        IF SQLCODE = trg_support_pkg.c_err_maintenance_mode AND v_exists = 1 THEN
            DBMS_OUTPUT.PUT_LINE('G16 PASS: ' || SQLERRM);
        ELSE
            DBMS_OUTPUT.PUT_LINE('G16 FAIL: ' || SQLERRM);
        END IF;
    END;
    trg_support_pkg.set_maintenance_mode(FALSE);
EXCEPTION WHEN OTHERS THEN
    trg_support_pkg.set_maintenance_mode(FALSE);   -- never leave the lock on
    DBMS_OUTPUT.PUT_LINE('G16 FAIL: ' || SQLERRM);
END;
/

-- G17: audit rows by action for this run (expected I=1, U=73, D=0)
SELECT action, COUNT(*) AS audit_rows
  FROM enrollment_audit
 GROUP BY action
 ORDER BY action;

DECLARE
    v_i PLS_INTEGER;
    v_u PLS_INTEGER;
    v_d PLS_INTEGER;
BEGIN
    SELECT NVL(SUM(CASE WHEN action = 'I' THEN 1 END), 0),
           NVL(SUM(CASE WHEN action = 'U' THEN 1 END), 0),
           NVL(SUM(CASE WHEN action = 'D' THEN 1 END), 0)
      INTO v_i, v_u, v_d
      FROM enrollment_audit;
    IF v_i = 1 AND v_u = 73 AND v_d = 0 THEN
        DBMS_OUTPUT.PUT_LINE('G17 PASS: I=' || v_i || ' U=' || v_u || ' D=' || v_d);
    ELSE
        DBMS_OUTPUT.PUT_LINE('G17 FAIL: I=' || v_i || ' U=' || v_u || ' D=' || v_d);
    END IF;
END;
/

-- Audit report, before the end of the transaction
BEGIN
    report_pkg.audit_report;
END;
/

-- G18: ROLLBACK, then prove the data is back to its original state
ROLLBACK;

DECLARE
    v_enr   PLS_INTEGER;
    v_stu   PLS_INTEGER;
    v_max   courses.max_students%TYPE;
    v_audit PLS_INTEGER;
BEGIN
    SELECT COUNT(*) INTO v_enr   FROM enrollments;
    SELECT COUNT(*) INTO v_stu   FROM students;
    SELECT max_students INTO v_max FROM courses WHERE course_id = 115;
    SELECT COUNT(*) INTO v_audit FROM enrollment_audit;

    IF v_enr = 75 AND v_stu = 50 AND v_max = 35 AND v_audit = 0 THEN
        DBMS_OUTPUT.PUT_LINE('G18 PASS: enrollments=' || v_enr || ' students=' || v_stu ||
                             ' course115 max=' || v_max || ' audit rows=' || v_audit);
    ELSE
        DBMS_OUTPUT.PUT_LINE('G18 FAIL: enrollments=' || v_enr || ' students=' || v_stu ||
                             ' course115 max=' || v_max || ' audit rows=' || v_audit);
    END IF;
END;
/