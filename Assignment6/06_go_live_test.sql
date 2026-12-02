-- ============================================================================
-- SCRIPT: 06_go_live_test.sql
-- PHASE : Phase 5.1 - Go-Live test
-- Plain SQL only (no registrar_pkg), each test in its own inner block,
-- everything in one transaction, ROLLBACK at the end.
-- Author: Hirwa Elysee | ID: 29058
-- ============================================================================
SET SERVEROUTPUT ON SIZE UNLIMITED;

DECLARE
    -- state before the test (used to prove the ROLLBACK in G18)
    v_start          TIMESTAMP;
    v_last_audit_id  NUMBER;
    v_enr_before     NUMBER;
    v_stu_before     NUMBER;
    v_max115_before  NUMBER;
    v_graded         NUMBER;

    -- working variables
    v_count          NUMBER;
    v_new_student    NUMBER;
    v_g5_id          NUMBER;
    v_first          students.first_name%TYPE;
    v_last           students.last_name%TYPE;
    v_email          students.email%TYPE;
    v_status         students.status%TYPE;
    v_date           DATE;
    v_score          NUMBER;
    v_grade          VARCHAR2(2);
    v_score_before   NUMBER;
    v_i              NUMBER;
    v_u              NUMBER;
    v_d              NUMBER;

    -- SQLERRM of a trigger error also contains the ORA-06512 / ORA-04088
    -- stack lines; for a PASS I only print the first line (my message)
    FUNCTION first_line(p_text IN VARCHAR2) RETURN VARCHAR2 IS
    BEGIN
        RETURN SUBSTR(p_text, 1, INSTR(p_text || CHR(10), CHR(10)) - 1);
    END first_line;
BEGIN
    v_start := SYSTIMESTAMP;
    SELECT NVL(MAX(audit_id), 0) INTO v_last_audit_id FROM enrollment_audit;
    SELECT COUNT(*) INTO v_enr_before FROM enrollments;
    SELECT COUNT(*) INTO v_stu_before FROM students;
    SELECT max_students INTO v_max115_before FROM courses WHERE course_id = 115;
    SELECT COUNT(*) INTO v_graded FROM enrollments WHERE score IS NOT NULL;

    trg_support_pkg.set_maintenance_mode(FALSE);

    DBMS_OUTPUT.PUT_LINE('==================== GO-LIVE TEST ====================');
    DBMS_OUTPUT.PUT_LINE('Before: ' || v_enr_before || ' enrollments, ' || v_stu_before
                         || ' students, course 115 has ' || v_max115_before || ' seats');

    -- G1: re-save every score, the trigger fixes every grade
    BEGIN
        UPDATE enrollments SET score = score WHERE score IS NOT NULL;
        v_count := SQL%ROWCOUNT;

        SELECT COUNT(*)
          INTO v_i
          FROM enrollments
         WHERE score IS NOT NULL
           AND NVL(grade, '-') <> CASE
                                      WHEN score >= 90 THEN 'A'
                                      WHEN score >= 80 THEN 'B'
                                      WHEN score >= 70 THEN 'C'
                                      WHEN score >= 60 THEN 'D'
                                      ELSE 'F'
                                  END;

        IF v_count = v_graded AND v_i = 0 THEN
            DBMS_OUTPUT.PUT_LINE('G1  PASS: ' || v_count || ' rows updated, grade mismatches now ' || v_i);
        ELSE
            DBMS_OUTPUT.PUT_LINE('G1  FAIL: ' || v_count || ' rows updated, grade mismatches now ' || v_i);
        END IF;
    EXCEPTION
        WHEN OTHERS THEN
            DBMS_OUTPUT.PUT_LINE('G1  FAIL: ' || SQLERRM);
    END;

    -- G2: messy student data is cleaned
    BEGIN
        INSERT INTO students (student_id, first_name, last_name, email)
        VALUES (student_seq.NEXTVAL, ' jane ', ' DOE', 'Jane.Doe@Email.com')
        RETURNING student_id INTO v_new_student;

        SELECT first_name, last_name, email, status
          INTO v_first, v_last, v_email, v_status
          FROM students
         WHERE student_id = v_new_student;

        IF v_first = 'Jane' AND v_last = 'Doe'
           AND v_email = 'jane.doe@email.com' AND v_status = 'Active' THEN
            DBMS_OUTPUT.PUT_LINE('G2  PASS: stored as ' || v_first || ' / ' || v_last || ' / '
                                 || v_email || ' / ' || v_status);
        ELSE
            DBMS_OUTPUT.PUT_LINE('G2  FAIL: stored as ' || v_first || ' / ' || v_last || ' / '
                                 || v_email || ' / ' || v_status);
        END IF;
    EXCEPTION
        WHEN OTHERS THEN
            DBMS_OUTPUT.PUT_LINE('G2  FAIL: ' || SQLERRM);
    END;

    -- G3: invalid e-mail
    BEGIN
        INSERT INTO students (student_id, first_name, last_name, email)
        VALUES (student_seq.NEXTVAL, 'Jane', 'Doe', 'jane.doe-at-email');
        DBMS_OUTPUT.PUT_LINE('G3  FAIL: no error raised');
    EXCEPTION
        WHEN OTHERS THEN
            IF SQLCODE = trg_support_pkg.c_err_invalid_student THEN
                DBMS_OUTPUT.PUT_LINE('G3  PASS: ' || first_line(SQLERRM));
            ELSE
                DBMS_OUTPUT.PUT_LINE('G3  FAIL: ' || SQLERRM);
            END IF;
    END;

    -- G4: invalid status
    BEGIN
        UPDATE students SET status = 'Expelled' WHERE student_id = 1001;
        DBMS_OUTPUT.PUT_LINE('G4  FAIL: no error raised');
    EXCEPTION
        WHEN OTHERS THEN
            IF SQLCODE = trg_support_pkg.c_err_invalid_student THEN
                DBMS_OUTPUT.PUT_LINE('G4  PASS: ' || first_line(SQLERRM));
            ELSE
                DBMS_OUTPUT.PUT_LINE('G4  FAIL: ' || SQLERRM);
            END IF;
    END;

    -- G5: enrollment without date and status
    BEGIN
        INSERT INTO enrollments (enrollment_id, student_id, course_id, enrollment_date, status)
        VALUES (enrollment_seq.NEXTVAL, 1010, 103, NULL, NULL)
        RETURNING enrollment_id INTO v_g5_id;

        SELECT enrollment_date, status
          INTO v_date, v_status
          FROM enrollments
         WHERE enrollment_id = v_g5_id;

        IF v_date = TRUNC(SYSDATE) AND v_status = 'Active' THEN
            DBMS_OUTPUT.PUT_LINE('G5  PASS: enrollment ' || v_g5_id || ' inserted on '
                                 || TO_CHAR(v_date, 'DD-MON-YYYY') || ' with status ' || v_status);
        ELSE
            DBMS_OUTPUT.PUT_LINE('G5  FAIL: date ' || v_date || ', status ' || v_status);
        END IF;
    EXCEPTION
        WHEN OTHERS THEN
            DBMS_OUTPUT.PUT_LINE('G5  FAIL: ' || SQLERRM);
    END;

    -- G6: 500-level course with a low GPA
    BEGIN
        INSERT INTO enrollments (enrollment_id, student_id, course_id)
        VALUES (enrollment_seq.NEXTVAL, 1016, 110);
        DBMS_OUTPUT.PUT_LINE('G6  FAIL: no error raised');
    EXCEPTION
        WHEN OTHERS THEN
            IF SQLCODE = trg_support_pkg.c_err_gpa_too_low THEN
                DBMS_OUTPUT.PUT_LINE('G6  PASS: ' || first_line(SQLERRM));
            ELSE
                DBMS_OUTPUT.PUT_LINE('G6  FAIL: ' || SQLERRM);
            END IF;
    END;

    -- G7: suspending a student drops the Active enrollments
    BEGIN
        UPDATE students SET status = 'Suspended' WHERE student_id = 1049;

        SELECT COUNT(*)
          INTO v_count
          FROM enrollments
         WHERE student_id = 1049
           AND status = 'Dropped';

        IF v_count = 1 THEN
            DBMS_OUTPUT.PUT_LINE('G7  PASS: ' || v_count || ' enrollment set to Dropped');
        ELSE
            DBMS_OUTPUT.PUT_LINE('G7  FAIL: ' || v_count || ' enrollment(s) set to Dropped');
        END IF;
    EXCEPTION
        WHEN OTHERS THEN
            DBMS_OUTPUT.PUT_LINE('G7  FAIL: ' || SQLERRM);
    END;

    -- G8: student who is not Active
    BEGIN
        INSERT INTO enrollments (enrollment_id, student_id, course_id)
        VALUES (enrollment_seq.NEXTVAL, 1049, 105);
        DBMS_OUTPUT.PUT_LINE('G8  FAIL: no error raised');
    EXCEPTION
        WHEN OTHERS THEN
            IF SQLCODE = trg_support_pkg.c_err_student_not_active THEN
                DBMS_OUTPUT.PUT_LINE('G8  PASS: ' || first_line(SQLERRM));
            ELSE
                DBMS_OUTPUT.PUT_LINE('G8  FAIL: ' || SQLERRM);
            END IF;
    END;

    -- G9: max_students equal to the Active enrollments is allowed
    BEGIN
        UPDATE courses SET max_students = 3 WHERE course_id = 115;
        SELECT COUNT(*) INTO v_count FROM enrollments WHERE course_id = 115 AND status = 'Active';
        DBMS_OUTPUT.PUT_LINE('G9  PASS: allowed, course 115 has ' || v_count || ' Active enrollments');
    EXCEPTION
        WHEN OTHERS THEN
            DBMS_OUTPUT.PUT_LINE('G9  FAIL: ' || SQLERRM);
    END;

    -- G10: course is full, the insert is undone
    BEGIN
        INSERT INTO enrollments (enrollment_id, student_id, course_id)
        VALUES (enrollment_seq.NEXTVAL, 1020, 115);
        DBMS_OUTPUT.PUT_LINE('G10 FAIL: no error raised');
    EXCEPTION
        WHEN OTHERS THEN
            SELECT COUNT(*) INTO v_count FROM enrollments WHERE student_id = 1020 AND course_id = 115;
            IF SQLCODE = trg_support_pkg.c_err_course_full AND v_count = 0 THEN
                DBMS_OUTPUT.PUT_LINE('G10 PASS: ' || first_line(SQLERRM) || ' (rows left: ' || v_count || ')');
            ELSE
                DBMS_OUTPUT.PUT_LINE('G10 FAIL: ' || SQLERRM || ' (rows left: ' || v_count || ')');
            END IF;
    END;

    -- G11: max_students below the Active enrollments
    BEGIN
        UPDATE courses SET max_students = 2 WHERE course_id = 115;
        DBMS_OUTPUT.PUT_LINE('G11 FAIL: no error raised');
    EXCEPTION
        WHEN OTHERS THEN
            IF SQLCODE = trg_support_pkg.c_err_capacity_too_low THEN
                DBMS_OUTPUT.PUT_LINE('G11 PASS: ' || first_line(SQLERRM));
            ELSE
                DBMS_OUTPUT.PUT_LINE('G11 FAIL: ' || SQLERRM);
            END IF;
    END;

    -- G12: score on the G5 enrollment is rounded and graded
    BEGIN
        UPDATE enrollments SET score = 87.3 WHERE enrollment_id = v_g5_id;

        SELECT score, grade INTO v_score, v_grade FROM enrollments WHERE enrollment_id = v_g5_id;

        IF v_score = 87.5 AND v_grade = 'B' THEN
            DBMS_OUTPUT.PUT_LINE('G12 PASS: stored as ' || v_score || ', grade ' || v_grade);
        ELSE
            DBMS_OUTPUT.PUT_LINE('G12 FAIL: stored as ' || v_score || ', grade ' || v_grade);
        END IF;
    EXCEPTION
        WHEN OTHERS THEN
            DBMS_OUTPUT.PUT_LINE('G12 FAIL: ' || SQLERRM);
    END;

    -- G13: score out of range
    SELECT score INTO v_score_before FROM enrollments WHERE enrollment_id = 5;
    BEGIN
        UPDATE enrollments SET score = 105 WHERE enrollment_id = 5;
        DBMS_OUTPUT.PUT_LINE('G13 FAIL: no error raised');
    EXCEPTION
        WHEN OTHERS THEN
            IF SQLCODE = trg_support_pkg.c_err_invalid_score THEN
                DBMS_OUTPUT.PUT_LINE('G13 PASS: ' || first_line(SQLERRM));
            ELSE
                DBMS_OUTPUT.PUT_LINE('G13 FAIL: ' || SQLERRM);
            END IF;
    END;

    -- G14: grade changed on its own
    BEGIN
        UPDATE enrollments SET grade = 'A' WHERE enrollment_id = 5;
        DBMS_OUTPUT.PUT_LINE('G14 FAIL: no error raised');
    EXCEPTION
        WHEN OTHERS THEN
            IF SQLCODE = trg_support_pkg.c_err_grade_change THEN
                DBMS_OUTPUT.PUT_LINE('G14 PASS: ' || first_line(SQLERRM));
            ELSE
                DBMS_OUTPUT.PUT_LINE('G14 FAIL: ' || SQLERRM);
            END IF;
    END;

    SELECT score, grade INTO v_score, v_grade FROM enrollments WHERE enrollment_id = 5;
    DBMS_OUTPUT.PUT_LINE('    Enrollment 5 after G13/G14: score ' || v_score
                         || ' (before ' || v_score_before || '), grade ' || v_grade);

    -- G15: delete a course that has enrollments
    BEGIN
        DELETE FROM courses WHERE course_id = 101;
        DBMS_OUTPUT.PUT_LINE('G15 FAIL: no error raised');
    EXCEPTION
        WHEN OTHERS THEN
            IF SQLCODE = trg_support_pkg.c_err_course_in_use THEN
                DBMS_OUTPUT.PUT_LINE('G15 PASS: ' || first_line(SQLERRM));
            ELSE
                DBMS_OUTPUT.PUT_LINE('G15 FAIL: ' || SQLERRM);
            END IF;
    END;

    -- G16: maintenance mode blocks changes
    BEGIN
        trg_support_pkg.set_maintenance_mode(TRUE);
        DELETE FROM enrollments WHERE enrollment_id = 75;
        trg_support_pkg.set_maintenance_mode(FALSE);
        DBMS_OUTPUT.PUT_LINE('G16 FAIL: no error raised');
    EXCEPTION
        WHEN OTHERS THEN
            trg_support_pkg.set_maintenance_mode(FALSE);
            IF SQLCODE = trg_support_pkg.c_err_maintenance_mode THEN
                DBMS_OUTPUT.PUT_LINE('G16 PASS: ' || first_line(SQLERRM));
            ELSE
                DBMS_OUTPUT.PUT_LINE('G16 FAIL: ' || SQLERRM);
            END IF;
    END;

    -- G17: audit rows written by this run
    SELECT NVL(SUM(CASE WHEN action = 'I' THEN 1 ELSE 0 END), 0),
           NVL(SUM(CASE WHEN action = 'U' THEN 1 ELSE 0 END), 0),
           NVL(SUM(CASE WHEN action = 'D' THEN 1 ELSE 0 END), 0)
      INTO v_i, v_u, v_d
      FROM enrollment_audit
     WHERE audit_id > v_last_audit_id;

    -- expected: 1 insert (G5), all graded rows (G1) + G7 + G12 updates, 0 deletes
    IF v_i = 1 AND v_u = v_graded + 2 AND v_d = 0 THEN
        DBMS_OUTPUT.PUT_LINE('G17 PASS: I = ' || v_i || ', U = ' || v_u || ', D = ' || v_d);
    ELSE
        DBMS_OUTPUT.PUT_LINE('G17 FAIL: I = ' || v_i || ', U = ' || v_u || ', D = ' || v_d);
    END IF;

    -- audit report of this run
    report_pkg.audit_report(v_start);

    -- undo the whole test
    ROLLBACK;

    -- G18: data is back to its original state
    SELECT COUNT(*) INTO v_enr_before FROM enrollments;
    SELECT COUNT(*) INTO v_count FROM students;
    SELECT max_students INTO v_score FROM courses WHERE course_id = 115;
    SELECT COUNT(*) INTO v_i FROM enrollment_audit WHERE audit_id > v_last_audit_id;

    IF v_count = v_stu_before AND v_score = v_max115_before AND v_i = 0 THEN
        DBMS_OUTPUT.PUT_LINE('G18 PASS: ' || v_enr_before || ' enrollments, ' || v_count
                             || ' students, course 115 has ' || v_score || ' seats, '
                             || v_i || ' audit rows from the test');
    ELSE
        DBMS_OUTPUT.PUT_LINE('G18 FAIL: ' || v_enr_before || ' enrollments, ' || v_count
                             || ' students, course 115 has ' || v_score || ' seats, '
                             || v_i || ' audit rows from the test');
    END IF;
    DBMS_OUTPUT.PUT_LINE('======================================================');
END;
/

-- ============================================================================
-- G18 again with plain SQL
-- ============================================================================
SELECT COUNT(*) AS enrollments FROM enrollments;
SELECT COUNT(*) AS students FROM students;
SELECT course_id, max_students FROM courses WHERE course_id = 115;
SELECT COUNT(*) AS audit_rows FROM enrollment_audit;
SELECT student_id, status FROM students WHERE student_id = 1049;
