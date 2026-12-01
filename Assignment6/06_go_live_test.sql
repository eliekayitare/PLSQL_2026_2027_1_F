
SET SERVEROUTPUT ON SIZE UNLIMITED;

DECLARE
    v_run_since          TIMESTAMP;
    v_g5_enrollment_id   NUMBER;

    v_rows               NUMBER;
    v_mismatches         NUMBER;
    v_found              NUMBER;

    v_insert_count       NUMBER;
    v_update_count       NUMBER;
    v_delete_count       NUMBER;

    v_student_count      NUMBER;
    v_enrollment_count   NUMBER;
    v_course_capacity    NUMBER;
    v_audit_count        NUMBER;

BEGIN
    v_run_since := SYSTIMESTAMP;

    DBMS_OUTPUT.PUT_LINE('============================================');
    DBMS_OUTPUT.PUT_LINE('ASSIGNMENT 6 - PHASE 5 GO-LIVE TEST');
    DBMS_OUTPUT.PUT_LINE('============================================');

    ----------------------------------------------------------------
    -- G1: Recalculate grades for existing scored enrollments
    ----------------------------------------------------------------
    DBMS_OUTPUT.PUT_LINE(CHR(10) || 'G1: Grade recalculation');

    BEGIN
        UPDATE enrollments
        SET score = score
        WHERE score IS NOT NULL;

        v_rows := SQL%ROWCOUNT;

        SELECT COUNT(*)
        INTO v_mismatches
        FROM enrollments
        WHERE score IS NOT NULL
          AND NVL(grade, '?') <>
              NVL(reg_util_pkg.letter_grade(score), '?');

        IF v_rows = 71 AND v_mismatches = 0 THEN
            DBMS_OUTPUT.PUT_LINE('G1 PASS: 71 rows updated; 0 grade mismatches.');
        ELSE
            DBMS_OUTPUT.PUT_LINE(
                'G1 FAIL: Rows updated=' || v_rows ||
                ', grade mismatches=' || v_mismatches
            );
        END IF;
    END;


    ----------------------------------------------------------------
    -- G2: Insert student with unformatted values
    ----------------------------------------------------------------
    DBMS_OUTPUT.PUT_LINE(CHR(10) || 'G2: Student data formatting');

    BEGIN
        INSERT INTO students (
            student_id,
            first_name,
            last_name,
            email
        )
        VALUES (
            student_seq.NEXTVAL,
            'jane ',
            ' DOE',
            'Jane.Doe@Email.com'
        );

        SELECT COUNT(*)
        INTO v_found
        FROM students
        WHERE first_name = 'Jane'
          AND last_name = 'Doe'
          AND email = 'jane.doe@email.com'
          AND status = 'Active';

        IF v_found = 1 THEN
            DBMS_OUTPUT.PUT_LINE(
                'G2 PASS: Student names, email and status normalized.'
            );
        ELSE
            DBMS_OUTPUT.PUT_LINE('G2 FAIL: Student formatting was incorrect.');
        END IF;
    END;


    ----------------------------------------------------------------
    -- G3: Invalid student email
    ----------------------------------------------------------------
    DBMS_OUTPUT.PUT_LINE(CHR(10) || 'G3: Invalid email test');

    BEGIN
        INSERT INTO students (
            student_id,
            first_name,
            last_name,
            email
        )
        VALUES (
            student_seq.NEXTVAL,
            'Jane',
            'Doe',
            'jane.doe-at-email'
        );

        DBMS_OUTPUT.PUT_LINE(
            'G3 FAIL: Invalid email was accepted.'
        );

    EXCEPTION
        WHEN OTHERS THEN
            IF SQLCODE = trg_support_pkg.c_err_invalid_student THEN
                DBMS_OUTPUT.PUT_LINE(
                    'G3 PASS: Invalid student email rejected.'
                );
            ELSE
                DBMS_OUTPUT.PUT_LINE(
                    'G3 FAIL: Unexpected error: ' || SQLERRM
                );
            END IF;
    END;


    ----------------------------------------------------------------
    -- G4: Invalid student status
    ----------------------------------------------------------------
    DBMS_OUTPUT.PUT_LINE(CHR(10) || 'G4: Invalid student status test');

    BEGIN
        UPDATE students
        SET status = 'Expelled'
        WHERE student_id = 1001;

        IF SQL%ROWCOUNT = 0 THEN
            DBMS_OUTPUT.PUT_LINE(
                'G4 FAIL: Student 1001 was not found.'
            );
        ELSE
            DBMS_OUTPUT.PUT_LINE(
                'G4 FAIL: Invalid status was accepted.'
            );
        END IF;

    EXCEPTION
        WHEN OTHERS THEN
            IF SQLCODE = trg_support_pkg.c_err_invalid_student THEN
                DBMS_OUTPUT.PUT_LINE(
                    'G4 PASS: Invalid student status rejected.'
                );
            ELSE
                DBMS_OUTPUT.PUT_LINE(
                    'G4 FAIL: Unexpected error: ' || SQLERRM
                );
            END IF;
    END;


    ----------------------------------------------------------------
    -- G5: Insert enrollment with default date and status
    ----------------------------------------------------------------
    DBMS_OUTPUT.PUT_LINE(CHR(10) || 'G5: Enrollment defaults');

    BEGIN
        v_g5_enrollment_id := enrollment_seq.NEXTVAL;

        INSERT INTO enrollments (
            enrollment_id,
            student_id,
            course_id
        )
        VALUES (
            v_g5_enrollment_id,
            1010,
            103
        );

        SELECT COUNT(*)
        INTO v_found
        FROM enrollments
        WHERE enrollment_id = v_g5_enrollment_id
          AND status = 'Active'
          AND TRUNC(enrollment_date) = TRUNC(SYSDATE);

        IF v_found = 1 THEN
            DBMS_OUTPUT.PUT_LINE(
                'G5 PASS: Enrollment created with today''s date and Active status.'
            );
            DBMS_OUTPUT.PUT_LINE(
                'New enrollment ID: ' || v_g5_enrollment_id
            );
        ELSE
            DBMS_OUTPUT.PUT_LINE(
                'G5 FAIL: Enrollment defaults were incorrect.'
            );
        END IF;
    END;


    ----------------------------------------------------------------
    -- G6: GPA restriction for 500-level course
    ----------------------------------------------------------------
    DBMS_OUTPUT.PUT_LINE(CHR(10) || 'G6: GPA restriction');

    BEGIN
        INSERT INTO enrollments (
            enrollment_id,
            student_id,
            course_id
        )
        VALUES (
            enrollment_seq.NEXTVAL,
            1016,
            110
        );

        DBMS_OUTPUT.PUT_LINE(
            'G6 FAIL: Student with low GPA was allowed to enroll.'
        );

    EXCEPTION
        WHEN OTHERS THEN
            IF SQLCODE = trg_support_pkg.c_err_gpa_too_low THEN
                DBMS_OUTPUT.PUT_LINE(
                    'G6 PASS: Enrollment rejected because GPA was too low.'
                );
            ELSE
                DBMS_OUTPUT.PUT_LINE(
                    'G6 FAIL: Unexpected error: ' || SQLERRM
                );
            END IF;
    END;


    ----------------------------------------------------------------
    -- G7: Student status change cascades to enrollments
    ----------------------------------------------------------------
    DBMS_OUTPUT.PUT_LINE(CHR(10) || 'G7: Student status cascade');

    BEGIN
        UPDATE students
        SET status = 'Suspended'
        WHERE student_id = 1049;

        SELECT COUNT(*)
        INTO v_found
        FROM enrollments
        WHERE student_id = 1049
          AND status = 'Dropped';

        IF SQL%ROWCOUNT = 1 AND v_found = 1 THEN
            DBMS_OUTPUT.PUT_LINE(
                'G7 PASS: Student suspended and 1 enrollment set to Dropped.'
            );
        ELSE
            DBMS_OUTPUT.PUT_LINE(
                'G7 FAIL: Check student update and dropped enrollment count.'
            );
        END IF;
    END;


    ----------------------------------------------------------------
    -- G8: Inactive student cannot enroll
    ----------------------------------------------------------------
    DBMS_OUTPUT.PUT_LINE(CHR(10) || 'G8: Inactive student enrollment');

    BEGIN
        INSERT INTO enrollments (
            enrollment_id,
            student_id,
            course_id
        )
        VALUES (
            enrollment_seq.NEXTVAL,
            1049,
            105
        );

        DBMS_OUTPUT.PUT_LINE(
            'G8 FAIL: Suspended student was allowed to enroll.'
        );

    EXCEPTION
        WHEN OTHERS THEN
            IF SQLCODE = trg_support_pkg.c_err_student_not_active THEN
                DBMS_OUTPUT.PUT_LINE(
                    'G8 PASS: Suspended student enrollment rejected.'
                );
            ELSE
                DBMS_OUTPUT.PUT_LINE(
                    'G8 FAIL: Unexpected error: ' || SQLERRM
                );
            END IF;
    END;


    ----------------------------------------------------------------
    -- G9: Capacity can be reduced to current active enrollment count
    ----------------------------------------------------------------
    DBMS_OUTPUT.PUT_LINE(CHR(10) || 'G9: Course capacity allowed');

    BEGIN
        UPDATE courses
        SET max_students = 3
        WHERE course_id = 115;

        IF SQL%ROWCOUNT = 1 THEN
            DBMS_OUTPUT.PUT_LINE(
                'G9 PASS: Course 115 capacity changed to 3.'
            );
        ELSE
            DBMS_OUTPUT.PUT_LINE(
                'G9 FAIL: Course 115 was not found.'
            );
        END IF;
    END;


    ----------------------------------------------------------------
    -- G10: Course full restriction
    ----------------------------------------------------------------
    DBMS_OUTPUT.PUT_LINE(CHR(10) || 'G10: Full course restriction');

    BEGIN
        INSERT INTO enrollments (
            enrollment_id,
            student_id,
            course_id
        )
        VALUES (
            enrollment_seq.NEXTVAL,
            1020,
            115
        );

        DBMS_OUTPUT.PUT_LINE(
            'G10 FAIL: Enrollment was accepted into a full course.'
        );

    EXCEPTION
        WHEN OTHERS THEN
            IF SQLCODE = trg_support_pkg.c_err_course_full THEN
                DBMS_OUTPUT.PUT_LINE(
                    'G10 PASS: Enrollment rejected because course is full.'
                );
            ELSE
                DBMS_OUTPUT.PUT_LINE(
                    'G10 FAIL: Unexpected error: ' || SQLERRM
                );
            END IF;
    END;


    ----------------------------------------------------------------
    -- G11: Capacity cannot be reduced below active enrollments
    ----------------------------------------------------------------
    DBMS_OUTPUT.PUT_LINE(CHR(10) || 'G11: Capacity protection');

    BEGIN
        UPDATE courses
        SET max_students = 2
        WHERE course_id = 115;

        DBMS_OUTPUT.PUT_LINE(
            'G11 FAIL: Capacity was reduced below active enrollment count.'
        );

    EXCEPTION
        WHEN OTHERS THEN
            IF SQLCODE = trg_support_pkg.c_err_capacity_too_low THEN
                DBMS_OUTPUT.PUT_LINE(
                    'G11 PASS: Capacity reduction rejected.'
                );
            ELSE
                DBMS_OUTPUT.PUT_LINE(
                    'G11 FAIL: Unexpected error: ' || SQLERRM
                );
            END IF;
    END;


    ----------------------------------------------------------------
    -- G12: Score rounding and automatic grade calculation
    ----------------------------------------------------------------
    DBMS_OUTPUT.PUT_LINE(CHR(10) || 'G12: Score rounding');

    BEGIN
        UPDATE enrollments
        SET score = 87.3
        WHERE enrollment_id = v_g5_enrollment_id;

        SELECT COUNT(*)
        INTO v_found
        FROM enrollments
        WHERE enrollment_id = v_g5_enrollment_id
          AND score = 87.5
          AND grade = 'B';

        IF v_found = 1 THEN
            DBMS_OUTPUT.PUT_LINE(
                'G12 PASS: Score rounded to 87.5 and grade set to B.'
            );
        ELSE
            DBMS_OUTPUT.PUT_LINE(
                'G12 FAIL: Score or grade was not calculated correctly.'
            );
        END IF;
    END;


    ----------------------------------------------------------------
    -- G13: Invalid score
    ----------------------------------------------------------------
    DBMS_OUTPUT.PUT_LINE(CHR(10) || 'G13: Invalid score test');

    BEGIN
        UPDATE enrollments
        SET score = 105
        WHERE enrollment_id = 5;

        DBMS_OUTPUT.PUT_LINE(
            'G13 FAIL: Invalid score was accepted.'
        );

    EXCEPTION
        WHEN OTHERS THEN
            IF SQLCODE = trg_support_pkg.c_err_invalid_score THEN
                DBMS_OUTPUT.PUT_LINE(
                    'G13 PASS: Score above 100 rejected.'
                );
            ELSE
                DBMS_OUTPUT.PUT_LINE(
                    'G13 FAIL: Unexpected error: ' || SQLERRM
                );
            END IF;
    END;


    ----------------------------------------------------------------
    -- G14: Grade cannot be changed directly
    ----------------------------------------------------------------
    DBMS_OUTPUT.PUT_LINE(CHR(10) || 'G14: Direct grade change');

    BEGIN
        UPDATE enrollments
        SET grade = 'A'
        WHERE enrollment_id = 5;

        DBMS_OUTPUT.PUT_LINE(
            'G14 FAIL: Direct grade change was accepted.'
        );

    EXCEPTION
        WHEN OTHERS THEN
            IF SQLCODE = trg_support_pkg.c_err_grade_change THEN
                DBMS_OUTPUT.PUT_LINE(
                    'G14 PASS: Direct grade change rejected.'
                );
            ELSE
                DBMS_OUTPUT.PUT_LINE(
                    'G14 FAIL: Unexpected error: ' || SQLERRM
                );
            END IF;
    END;


    ----------------------------------------------------------------
    -- G15: Course with enrollments cannot be deleted
    ----------------------------------------------------------------
    DBMS_OUTPUT.PUT_LINE(CHR(10) || 'G15: Course deletion protection');

    BEGIN
        DELETE FROM courses
        WHERE course_id = 101;

        DBMS_OUTPUT.PUT_LINE(
            'G15 FAIL: Course with enrollments was deleted.'
        );

    EXCEPTION
        WHEN OTHERS THEN
            IF SQLCODE = trg_support_pkg.c_err_course_in_use THEN
                DBMS_OUTPUT.PUT_LINE(
                    'G15 PASS: Course deletion rejected.'
                );
            ELSE
                DBMS_OUTPUT.PUT_LINE(
                    'G15 FAIL: Unexpected error: ' || SQLERRM
                );
            END IF;
    END;


    ----------------------------------------------------------------
    -- G16: Maintenance mode prevents enrollment deletion
    ----------------------------------------------------------------
    DBMS_OUTPUT.PUT_LINE(CHR(10) || 'G16: Maintenance mode');

    BEGIN
        trg_support_pkg.set_maintenance_mode(TRUE);

        BEGIN
            DELETE FROM enrollments
            WHERE enrollment_id = 75;

            DBMS_OUTPUT.PUT_LINE(
                'G16 FAIL: Delete was allowed during maintenance mode.'
            );

        EXCEPTION
            WHEN OTHERS THEN
                IF SQLCODE = trg_support_pkg.c_err_maintenance_mode THEN
                    DBMS_OUTPUT.PUT_LINE(
                        'G16 PASS: Delete rejected during maintenance mode.'
                    );
                ELSE
                    DBMS_OUTPUT.PUT_LINE(
                        'G16 FAIL: Unexpected error: ' || SQLERRM
                    );
                END IF;
        END;

        trg_support_pkg.set_maintenance_mode(FALSE);

    EXCEPTION
        WHEN OTHERS THEN
            trg_support_pkg.set_maintenance_mode(FALSE);
            DBMS_OUTPUT.PUT_LINE(
                'G16 FAIL: Maintenance test error: ' || SQLERRM
            );
    END;


    ----------------------------------------------------------------
    -- G17: Audit counts for this test run
    ----------------------------------------------------------------
    DBMS_OUTPUT.PUT_LINE(CHR(10) || 'G17: Audit record counts');

    BEGIN
        SELECT COUNT(CASE WHEN action = 'I' THEN 1 END),
               COUNT(CASE WHEN action = 'U' THEN 1 END),
               COUNT(CASE WHEN action = 'D' THEN 1 END)
        INTO v_insert_count,
             v_update_count,
             v_delete_count
        FROM enrollment_audit
        WHERE changed_at >= v_run_since;

        DBMS_OUTPUT.PUT_LINE(
            'Audit inserts: ' || v_insert_count
        );
        DBMS_OUTPUT.PUT_LINE(
            'Audit updates: ' || v_update_count
        );
        DBMS_OUTPUT.PUT_LINE(
            'Audit deletes: ' || v_delete_count
        );

        IF v_insert_count = 1
           AND v_update_count = 73
           AND v_delete_count = 0 THEN
            DBMS_OUTPUT.PUT_LINE(
                'G17 PASS: Expected audit counts recorded.'
            );
        ELSE
            DBMS_OUTPUT.PUT_LINE(
                'G17 FAIL: Audit counts differ from expected I=1, U=73, D=0.'
            );
        END IF;
    END;


    ----------------------------------------------------------------
    -- Display audit report before rollback
    ----------------------------------------------------------------
    DBMS_OUTPUT.PUT_LINE(CHR(10) || 'AUDIT REPORT BEFORE ROLLBACK');

    report_pkg.audit_report(v_run_since);


    ----------------------------------------------------------------
    -- G18: Rollback and verify original data is restored
    ----------------------------------------------------------------
    DBMS_OUTPUT.PUT_LINE(CHR(10) || 'G18: Rollback verification');

    ROLLBACK;

    SELECT COUNT(*)
    INTO v_enrollment_count
    FROM enrollments;

    SELECT COUNT(*)
    INTO v_student_count
    FROM students;

    SELECT max_students
    INTO v_course_capacity
    FROM courses
    WHERE course_id = 115;

    SELECT COUNT(*)
    INTO v_audit_count
    FROM enrollment_audit;

    DBMS_OUTPUT.PUT_LINE(
        'Enrollments after rollback: ' || v_enrollment_count
    );
    DBMS_OUTPUT.PUT_LINE(
        'Students after rollback: ' || v_student_count
    );
    DBMS_OUTPUT.PUT_LINE(
        'Course 115 capacity after rollback: ' || v_course_capacity
    );
    DBMS_OUTPUT.PUT_LINE(
        'Audit rows after rollback: ' || v_audit_count
    );

    IF v_enrollment_count = 75
       AND v_student_count = 50
       AND v_course_capacity = 35
       AND v_audit_count = 0 THEN
        DBMS_OUTPUT.PUT_LINE(
            'G18 PASS: Original database data successfully restored.'
        );
    ELSE
        DBMS_OUTPUT.PUT_LINE(
            'G18 FAIL: One or more baseline values differ.'
        );
    END IF;

    DBMS_OUTPUT.PUT_LINE(CHR(10) || '============================================');
    DBMS_OUTPUT.PUT_LINE('END OF GO-LIVE TEST');
    DBMS_OUTPUT.PUT_LINE('============================================');

EXCEPTION
    WHEN OTHERS THEN
        ROLLBACK;
        trg_support_pkg.set_maintenance_mode(FALSE);
        DBMS_OUTPUT.PUT_LINE(
            'FATAL TEST ERROR: ' || SQLERRM
        );
        DBMS_OUTPUT.PUT_LINE(
            'Transaction rolled back.'
        );
END;
/
