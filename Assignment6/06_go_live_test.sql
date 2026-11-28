SET SERVEROUTPUT ON SIZE UNLIMITED

-- ===========================================
-- SCRIPT  : 06_go_live_test.sql (Phase 5.1)
-- Purpose : attacks the tables with plain INSERT / UPDATE / DELETE
--           statements (no registrar_pkg) to prove the triggers hold.
--           Everything runs in ONE transaction, the audit report is
--           printed, then ROLLBACK and a proof that the data is back
-- Params  : none
-- Returns : none
-- Rules   : R1 to R11
-- Author  : Kalisa Jedidia | ID: 29565
-- ===========================================
DECLARE
    v_start      TIMESTAMP := SYSTIMESTAMP;

    -- the state before the test (used by G18 after the ROLLBACK)
    v_enr_before NUMBER;
    v_stu_before NUMBER;
    v_max_before courses.max_students%TYPE;

    -- shared by several tests
    v_count      NUMBER;
    v_graded     NUMBER;       -- graded rows: counted in G1, reused in G17
    v_bad        NUMBER;       -- grade mismatches (G1)

    -- G2 and G5
    v_student_id students.student_id%TYPE;
    v_first      students.first_name%TYPE;
    v_last       students.last_name%TYPE;
    v_email      students.email%TYPE;
    v_status     students.status%TYPE;
    v_g5_id      enrollments.enrollment_id%TYPE;
    v_date       enrollments.enrollment_date%TYPE;

    -- G12
    v_score      enrollments.score%TYPE;
    v_grade      enrollments.grade%TYPE;

    -- G17 (audit rows by action) and G18 (state after the ROLLBACK)
    v_ins        NUMBER;
    v_upd        NUMBER;
    v_del        NUMBER;
    v_enr_after  NUMBER;
    v_stu_after  NUMBER;
    v_max_after  courses.max_students%TYPE;
    v_audit_rows NUMBER;
BEGIN
    SELECT COUNT(*) INTO v_enr_before FROM enrollments;
    SELECT COUNT(*) INTO v_stu_before FROM students;
    SELECT max_students INTO v_max_before FROM courses WHERE course_id = 115;

    -- ---------------------------------------
    -- G1: touching every graded score fixes every grade
    -- ---------------------------------------
    BEGIN
        SELECT COUNT(*) INTO v_graded FROM enrollments WHERE score IS NOT NULL;

        UPDATE enrollments SET score = score WHERE score IS NOT NULL;
        v_count := SQL%ROWCOUNT;

        -- the Phase 0 mismatch query, as a count
        SELECT COUNT(*)
        INTO   v_bad
        FROM   enrollments e
        WHERE  e.score IS NOT NULL
        AND    NVL(e.grade, '?') <> CASE
                                        WHEN e.score >= 90 THEN 'A'
                                        WHEN e.score >= 80 THEN 'B'
                                        WHEN e.score >= 70 THEN 'C'
                                        WHEN e.score >= 60 THEN 'D'
                                        ELSE 'F'
                                    END;

        IF v_count = v_graded AND v_bad = 0 THEN
            DBMS_OUTPUT.PUT_LINE('G1  PASS: ' || v_count || ' rows updated, grade mismatches now ' || v_bad);
        ELSE
            DBMS_OUTPUT.PUT_LINE('G1  FAIL: ' || v_count || ' rows updated, grade mismatches now ' || v_bad);
        END IF;
    EXCEPTION
        WHEN OTHERS THEN
            DBMS_OUTPUT.PUT_LINE('G1  FAIL: ' || SQLERRM);
    END;

    -- ---------------------------------------
    -- G2: a messy student is cleaned (no status given)
    -- ---------------------------------------
    BEGIN
        INSERT INTO students (student_id, first_name, last_name, email)
        VALUES (student_seq.NEXTVAL, '  jane ', ' DOE', 'Jane.Doe@Email.com')
        RETURNING student_id INTO v_student_id;

        SELECT first_name, last_name, email, status
        INTO   v_first, v_last, v_email, v_status
        FROM   students
        WHERE  student_id = v_student_id;

        IF v_first = 'Jane' AND v_last = 'Doe'
           AND v_email = 'jane.doe@email.com' AND v_status = 'Active' THEN
            DBMS_OUTPUT.PUT_LINE('G2  PASS: stored as ' || v_first || ' / ' || v_last
                                 || ' / ' || v_email || ' / ' || v_status);
        ELSE
            DBMS_OUTPUT.PUT_LINE('G2  FAIL: stored as ' || v_first || ' / ' || v_last
                                 || ' / ' || v_email || ' / ' || v_status);
        END IF;
    EXCEPTION
        WHEN OTHERS THEN
            DBMS_OUTPUT.PUT_LINE('G2  FAIL: ' || SQLERRM);
    END;

    -- ---------------------------------------
    -- G3: invalid e-mail
    -- ---------------------------------------
    BEGIN
        INSERT INTO students (student_id, first_name, last_name, email)
        VALUES (student_seq.NEXTVAL, 'Jane', 'Doe', 'jane.doe-at-email');
        DBMS_OUTPUT.PUT_LINE('G3  FAIL: no error was raised');
    EXCEPTION
        WHEN OTHERS THEN
            IF SQLCODE = trg_support_pkg.c_err_invalid_student THEN
                DBMS_OUTPUT.PUT_LINE('G3  PASS: ' || SQLERRM);
            ELSE
                DBMS_OUTPUT.PUT_LINE('G3  FAIL: ' || SQLERRM);
            END IF;
    END;

    -- ---------------------------------------
    -- G4: invalid status
    -- ---------------------------------------
    BEGIN
        UPDATE students SET status = 'Expelled' WHERE student_id = 1001;
        DBMS_OUTPUT.PUT_LINE('G4  FAIL: no error was raised');
    EXCEPTION
        WHEN OTHERS THEN
            IF SQLCODE = trg_support_pkg.c_err_invalid_student THEN
                DBMS_OUTPUT.PUT_LINE('G4  PASS: ' || SQLERRM);
            ELSE
                DBMS_OUTPUT.PUT_LINE('G4  FAIL: ' || SQLERRM);
            END IF;
    END;

    -- ---------------------------------------
    -- G5: enrollment with no date and no status
    -- ---------------------------------------
    BEGIN
        INSERT INTO enrollments (enrollment_id, student_id, course_id)
        VALUES (enrollment_seq.NEXTVAL, 1010, 103);

        -- the new enrollment is found with SQL
        SELECT enrollment_id, enrollment_date, status
        INTO   v_g5_id, v_date, v_status
        FROM   enrollments
        WHERE  student_id = 1010
        AND    course_id  = 103;

        IF TRUNC(v_date) = TRUNC(SYSDATE) AND v_status = 'Active' THEN
            DBMS_OUTPUT.PUT_LINE('G5  PASS: enrollment ' || v_g5_id || ' on '
                                 || TO_CHAR(v_date, 'YYYY-MM-DD') || ', ' || v_status);
        ELSE
            DBMS_OUTPUT.PUT_LINE('G5  FAIL: ' || TO_CHAR(v_date, 'YYYY-MM-DD') || ', ' || v_status);
        END IF;
    EXCEPTION
        WHEN OTHERS THEN
            DBMS_OUTPUT.PUT_LINE('G5  FAIL: ' || SQLERRM);
    END;

    -- ---------------------------------------
    -- G6: 500-level course, GPA too low
    -- ---------------------------------------
    BEGIN
        INSERT INTO enrollments (enrollment_id, student_id, course_id)
        VALUES (enrollment_seq.NEXTVAL, 1016, 110);
        DBMS_OUTPUT.PUT_LINE('G6  FAIL: no error was raised');
    EXCEPTION
        WHEN OTHERS THEN
            IF SQLCODE = trg_support_pkg.c_err_gpa_too_low THEN
                DBMS_OUTPUT.PUT_LINE('G6  PASS: ' || SQLERRM);
            ELSE
                DBMS_OUTPUT.PUT_LINE('G6  FAIL: ' || SQLERRM);
            END IF;
    END;

    -- ---------------------------------------
    -- G7: a student stops being Active, the enrollment is dropped
    -- ---------------------------------------
    BEGIN
        UPDATE students SET status = 'Suspended' WHERE student_id = 1049;

        SELECT COUNT(*)
        INTO   v_count
        FROM   enrollments
        WHERE  student_id = 1049
        AND    status     = 'Dropped';

        IF v_count = 1 THEN
            DBMS_OUTPUT.PUT_LINE('G7  PASS: ' || v_count || ' enrollment set to Dropped');
        ELSE
            DBMS_OUTPUT.PUT_LINE('G7  FAIL: ' || v_count || ' enrollment(s) Dropped');
        END IF;
    EXCEPTION
        WHEN OTHERS THEN
            DBMS_OUTPUT.PUT_LINE('G7  FAIL: ' || SQLERRM);
    END;

    -- ---------------------------------------
    -- G8: a Suspended student cannot be enrolled
    -- ---------------------------------------
    BEGIN
        INSERT INTO enrollments (enrollment_id, student_id, course_id)
        VALUES (enrollment_seq.NEXTVAL, 1049, 105);
        DBMS_OUTPUT.PUT_LINE('G8  FAIL: no error was raised');
    EXCEPTION
        WHEN OTHERS THEN
            IF SQLCODE = trg_support_pkg.c_err_student_not_active THEN
                DBMS_OUTPUT.PUT_LINE('G8  PASS: ' || SQLERRM);
            ELSE
                DBMS_OUTPUT.PUT_LINE('G8  FAIL: ' || SQLERRM);
            END IF;
    END;

    -- ---------------------------------------
    -- G9: capacity equal to the Active enrollments is allowed
    -- ---------------------------------------
    BEGIN
        UPDATE courses SET max_students = 3 WHERE course_id = 115;

        SELECT COUNT(*)
        INTO   v_count
        FROM   enrollments
        WHERE  course_id = 115
        AND    status    = 'Active';

        DBMS_OUTPUT.PUT_LINE('G9  PASS: allowed, course 115 has ' || v_count || ' Active enrollments');
    EXCEPTION
        WHEN OTHERS THEN
            DBMS_OUTPUT.PUT_LINE('G9  FAIL: ' || SQLERRM);
    END;

    -- ---------------------------------------
    -- G10: the course is now full, the insert is undone
    -- ---------------------------------------
    BEGIN
        INSERT INTO enrollments (enrollment_id, student_id, course_id)
        VALUES (enrollment_seq.NEXTVAL, 1020, 115);
        DBMS_OUTPUT.PUT_LINE('G10 FAIL: no error was raised');
    EXCEPTION
        WHEN OTHERS THEN
            IF SQLCODE = trg_support_pkg.c_err_course_full THEN
                SELECT COUNT(*)
                INTO   v_count
                FROM   enrollments
                WHERE  student_id = 1020
                AND    course_id  = 115;
                DBMS_OUTPUT.PUT_LINE('G10 PASS: ' || SQLERRM || ' (rows left behind: ' || v_count || ')');
            ELSE
                DBMS_OUTPUT.PUT_LINE('G10 FAIL: ' || SQLERRM);
            END IF;
    END;

    -- ---------------------------------------
    -- G11: capacity below the Active enrollments
    -- ---------------------------------------
    BEGIN
        UPDATE courses SET max_students = 2 WHERE course_id = 115;
        DBMS_OUTPUT.PUT_LINE('G11 FAIL: no error was raised');
    EXCEPTION
        WHEN OTHERS THEN
            IF SQLCODE = trg_support_pkg.c_err_capacity_too_low THEN
                DBMS_OUTPUT.PUT_LINE('G11 PASS: ' || SQLERRM);
            ELSE
                DBMS_OUTPUT.PUT_LINE('G11 FAIL: ' || SQLERRM);
            END IF;
    END;

    -- ---------------------------------------
    -- G12: the score is rounded and the grade follows it
    -- ---------------------------------------
    BEGIN
        UPDATE enrollments
        SET    score = 87.3
        WHERE  enrollment_id = (SELECT enrollment_id
                                FROM   enrollments
                                WHERE  student_id = 1010
                                AND    course_id  = 103);

        SELECT score, grade
        INTO   v_score, v_grade
        FROM   enrollments
        WHERE  student_id = 1010
        AND    course_id  = 103;

        IF v_score = 87.5 AND v_grade = 'B' THEN
            DBMS_OUTPUT.PUT_LINE('G12 PASS: stored as ' || v_score || ', grade ' || v_grade);
        ELSE
            DBMS_OUTPUT.PUT_LINE('G12 FAIL: stored as ' || v_score || ', grade ' || v_grade);
        END IF;
    EXCEPTION
        WHEN OTHERS THEN
            DBMS_OUTPUT.PUT_LINE('G12 FAIL: ' || SQLERRM);
    END;

    -- ---------------------------------------
    -- G13: score out of range
    -- ---------------------------------------
    BEGIN
        UPDATE enrollments SET score = 105 WHERE enrollment_id = 5;
        DBMS_OUTPUT.PUT_LINE('G13 FAIL: no error was raised');
    EXCEPTION
        WHEN OTHERS THEN
            IF SQLCODE = trg_support_pkg.c_err_invalid_score THEN
                DBMS_OUTPUT.PUT_LINE('G13 PASS: ' || SQLERRM);
            ELSE
                DBMS_OUTPUT.PUT_LINE('G13 FAIL: ' || SQLERRM);
            END IF;
    END;

    -- ---------------------------------------
    -- G14: grade changed on its own
    -- ---------------------------------------
    BEGIN
        UPDATE enrollments SET grade = 'A' WHERE enrollment_id = 5;
        DBMS_OUTPUT.PUT_LINE('G14 FAIL: no error was raised');
    EXCEPTION
        WHEN OTHERS THEN
            IF SQLCODE = trg_support_pkg.c_err_grade_change THEN
                DBMS_OUTPUT.PUT_LINE('G14 PASS: ' || SQLERRM);
            ELSE
                DBMS_OUTPUT.PUT_LINE('G14 FAIL: ' || SQLERRM);
            END IF;
    END;

    -- ---------------------------------------
    -- G15: a course that is in use cannot be deleted
    -- ---------------------------------------
    BEGIN
        DELETE FROM courses WHERE course_id = 101;
        DBMS_OUTPUT.PUT_LINE('G15 FAIL: no error was raised');
    EXCEPTION
        WHEN OTHERS THEN
            IF SQLCODE = trg_support_pkg.c_err_course_in_use THEN
                DBMS_OUTPUT.PUT_LINE('G15 PASS: ' || SQLERRM);
            ELSE
                DBMS_OUTPUT.PUT_LINE('G15 FAIL: ' || SQLERRM);
            END IF;
    END;

    -- ---------------------------------------
    -- G16: maintenance mode on, delete refused, mode off again
    -- ---------------------------------------
    trg_support_pkg.set_maintenance_mode(TRUE);
    BEGIN
        DELETE FROM enrollments WHERE enrollment_id = 75;
        DBMS_OUTPUT.PUT_LINE('G16 FAIL: no error was raised');
    EXCEPTION
        WHEN OTHERS THEN
            IF SQLCODE = trg_support_pkg.c_err_maintenance_mode THEN
                DBMS_OUTPUT.PUT_LINE('G16 PASS: ' || SQLERRM);
            ELSE
                DBMS_OUTPUT.PUT_LINE('G16 FAIL: ' || SQLERRM);
            END IF;
    END;
    trg_support_pkg.set_maintenance_mode(FALSE);

    -- ---------------------------------------
    -- G17: audit rows of this run, by action
    -- ---------------------------------------
    BEGIN
        SELECT NVL(SUM(CASE WHEN action = 'I' THEN 1 ELSE 0 END), 0),
               NVL(SUM(CASE WHEN action = 'U' THEN 1 ELSE 0 END), 0),
               NVL(SUM(CASE WHEN action = 'D' THEN 1 ELSE 0 END), 0)
        INTO   v_ins, v_upd, v_del
        FROM   enrollment_audit
        WHERE  changed_at >= v_start;

        -- expected: 1 insert (G5), no delete, and the updates of
        -- G1 (one per graded row) + G7 (1 dropped enrollment) + G12 (1 score)
        IF v_ins = 1 AND v_upd = v_graded + 2 AND v_del = 0 THEN
            DBMS_OUTPUT.PUT_LINE('G17 PASS: I = ' || v_ins || ', U = ' || v_upd || ', D = ' || v_del);
        ELSE
            DBMS_OUTPUT.PUT_LINE('G17 FAIL: I = ' || v_ins || ', U = ' || v_upd || ', D = ' || v_del);
        END IF;
    EXCEPTION
        WHEN OTHERS THEN
            DBMS_OUTPUT.PUT_LINE('G17 FAIL: ' || SQLERRM);
    END;

    -- ---------------------------------------
    -- The audit report, before the end of the transaction
    -- ---------------------------------------
    DBMS_OUTPUT.PUT_LINE('--------- audit report of this run ---------');
    report_pkg.audit_report(v_start);

    -- ---------------------------------------
    -- ROLLBACK, then G18: the data is back as it was
    -- ---------------------------------------
    ROLLBACK;

    BEGIN
        SELECT COUNT(*) INTO v_enr_after  FROM enrollments;
        SELECT COUNT(*) INTO v_stu_after  FROM students;
        SELECT max_students INTO v_max_after FROM courses WHERE course_id = 115;
        SELECT COUNT(*) INTO v_audit_rows FROM enrollment_audit;

        IF v_enr_after = v_enr_before AND v_stu_after = v_stu_before
           AND v_max_after = v_max_before AND v_audit_rows = 0 THEN
            DBMS_OUTPUT.PUT_LINE('G18 PASS: ' || v_enr_after || ' enrollments, ' || v_stu_after
                                 || ' students, course 115 has ' || v_max_after
                                 || ' seats, ' || v_audit_rows || ' audit rows');
        ELSE
            DBMS_OUTPUT.PUT_LINE('G18 FAIL: ' || v_enr_after || ' enrollments, ' || v_stu_after
                                 || ' students, course 115 has ' || v_max_after
                                 || ' seats, ' || v_audit_rows || ' audit rows');
        END IF;
    END;
END;
/

-- G18 proof with plain SQL, after the ROLLBACK
SELECT (SELECT COUNT(*) FROM enrollments)        AS enrollments,
       (SELECT COUNT(*) FROM students)           AS students,
       (SELECT max_students FROM courses
        WHERE  course_id = 115)                  AS course_115_seats,
       (SELECT COUNT(*) FROM enrollment_audit)   AS audit_rows
FROM   dual;

-- The Phase 0 grade mismatch query as a count: G1 fixed the grades inside the
-- transaction, so after the ROLLBACK it is back to the Phase 0 number.
SELECT COUNT(*) AS grade_mismatches_after_rollback
FROM   enrollments e
WHERE  e.score IS NOT NULL
AND    NVL(e.grade, '?') <> CASE
                                WHEN e.score >= 90 THEN 'A'
                                WHEN e.score >= 80 THEN 'B'
                                WHEN e.score >= 70 THEN 'C'
                                WHEN e.score >= 60 THEN 'D'
                                ELSE 'F'
                            END;