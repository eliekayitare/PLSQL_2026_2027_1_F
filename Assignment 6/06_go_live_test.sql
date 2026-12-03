SET SERVEROUTPUT ON SIZE UNLIMITED

-- ============================================================================
-- Phase 5.1: Go-Live Test (G1 - G18) using plain SQL in one transaction
-- ============================================================================

DECLARE
    v_course_101_id NUMBER;
    v_course_103_id NUMBER;
    v_course_105_id NUMBER;
    v_course_110_id NUMBER;
    v_course_115_id NUMBER;
    v_g5_enr_id     NUMBER;
    v_g16_enr_id    NUMBER;
    v_cnt           NUMBER;
    v_ins_cnt       NUMBER := 0;
    v_upd_cnt       NUMBER := 0;
    v_del_cnt       NUMBER := 0;

    PROCEDURE run_test(
        p_code   IN VARCHAR2,
        p_ok     IN BOOLEAN,
        p_detail IN VARCHAR2 DEFAULT NULL
    ) IS
    BEGIN
        DBMS_OUTPUT.PUT_LINE(
            p_code || ' -> ' ||
            CASE WHEN p_ok THEN 'PASS' ELSE 'FAIL' END ||
            CASE WHEN p_detail IS NOT NULL THEN ' | ' || p_detail ELSE '' END
        );
    END run_test;

    FUNCTION find_course_id(
        p_id   IN NUMBER,
        p_code IN VARCHAR2 DEFAULT NULL
    ) RETURN NUMBER IS
        v_id NUMBER;
    BEGIN
        SELECT course_id
          INTO v_id
          FROM courses
         WHERE course_id = p_id
           AND ROWNUM = 1;
        RETURN v_id;
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            IF p_code IS NOT NULL THEN
                BEGIN
                    SELECT course_id
                      INTO v_id
                      FROM courses
                     WHERE UPPER(course_code) = UPPER(p_code)
                       AND ROWNUM = 1;
                    RETURN v_id;
                EXCEPTION
                    WHEN NO_DATA_FOUND THEN
                        NULL;
                END;
            END IF;
            RETURN p_id;
    END find_course_id;
BEGIN
    v_course_101_id := find_course_id(101, 'CS101');
    v_course_103_id := find_course_id(103, 'CS103');
    v_course_105_id := find_course_id(105, 'CS105');
    v_course_115_id := find_course_id(115);

    -- Find a 500-level course for G6 (defaulting to ID 110 if none matches)
    BEGIN
        SELECT course_id
          INTO v_course_110_id
          FROM courses
         WHERE course_id = 110
            OR REGEXP_LIKE(course_code, '5[0-9]{2}')
         ORDER BY CASE WHEN course_id = 110 THEN 0 ELSE 1 END, course_id
         FETCH FIRST 1 ROW ONLY;
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            v_course_110_id := 110;
    END;

    -- G1: UPDATE enrollments SET score = score WHERE score IS NOT NULL
    BEGIN
        UPDATE enrollments
           SET score = score
         WHERE score IS NOT NULL;

        SELECT COUNT(*)
          INTO v_cnt
          FROM enrollments e
          JOIN students s ON s.student_id = e.student_id
          JOIN courses c  ON c.course_id = e.course_id
         WHERE e.score IS NOT NULL
           AND NVL(e.grade, '##') <> CASE
                 WHEN e.score >= 90 THEN 'A'
                 WHEN e.score >= 80 THEN 'B'
                 WHEN e.score >= 70 THEN 'C'
                 WHEN e.score >= 60 THEN 'D'
                 ELSE 'F'
               END;

        run_test('G1', SQL%ROWCOUNT = 71 AND v_cnt = 0, 'Rows updated: ' || SQL%ROWCOUNT || ', mismatches left: ' || v_cnt);
    EXCEPTION
        WHEN OTHERS THEN
            run_test('G1', FALSE, SQLERRM);
    END;

    -- G2: INSERT student jane / DOE / Jane.Doe@Email.com, no status
    BEGIN
        INSERT INTO students (student_id, first_name, last_name, email)
        VALUES (
            (SELECT NVL(MAX(student_id), 0) + 1 FROM students),
            'jane',
            'DOE',
            'Jane.Doe@Email.com'
        );

        SELECT COUNT(*)
          INTO v_cnt
          FROM students
         WHERE email = 'jane.doe@email.com'
           AND first_name = 'Jane'
           AND last_name = 'Doe'
           AND status = 'Active';

        run_test('G2', v_cnt = 1, 'Jane / Doe / jane.doe@email.com / Active verified');
    EXCEPTION
        WHEN OTHERS THEN
            run_test('G2', FALSE, SQLERRM);
    END;

    -- G3: INSERT student with email 'jane.doe-at-email' -> -20101
    BEGIN
        INSERT INTO students (student_id, first_name, last_name, email)
        VALUES (
            (SELECT NVL(MAX(student_id), 0) + 1 FROM students),
            'Jane',
            'Doe',
            'jane.doe-at-email'
        );
        run_test('G3', FALSE, 'Expected -20101 but succeeded');
    EXCEPTION
        WHEN OTHERS THEN
            IF SQLCODE = trg_support_pkg.c_err_invalid_student THEN
                run_test('G3', TRUE, SQLERRM);
            ELSE
                run_test('G3', FALSE, SQLERRM);
            END IF;
    END;

    -- G4: UPDATE student 1001 SET status = 'Expelled' -> -20101
    BEGIN
        UPDATE students
           SET status = 'Expelled'
         WHERE student_id = 1001;
        run_test('G4', FALSE, 'Expected -20101 but succeeded');
    EXCEPTION
        WHEN OTHERS THEN
            IF SQLCODE = trg_support_pkg.c_err_invalid_student THEN
                run_test('G4', TRUE, SQLERRM);
            ELSE
                run_test('G4', FALSE, SQLERRM);
            END IF;
    END;

    -- G5: INSERT enrollment student 1010, course 103, no date or status
    BEGIN
        SELECT NVL(MAX(enrollment_id), 0) + 1 INTO v_g5_enr_id FROM enrollments;

        INSERT INTO enrollments (enrollment_id, student_id, course_id)
        VALUES (v_g5_enr_id, 1010, v_course_103_id);

        SELECT COUNT(*)
          INTO v_cnt
          FROM enrollments
         WHERE enrollment_id = v_g5_enr_id
           AND TRUNC(enrollment_date) = TRUNC(SYSDATE)
           AND status = 'Active';

        run_test('G5', v_cnt = 1, 'Enrollment ' || v_g5_enr_id || ' inserted with today and Active');
    EXCEPTION
        WHEN OTHERS THEN
            run_test('G5', FALSE, SQLERRM);
    END;

    -- G6: INSERT enrollment student 1016, course 110 -> -20109
    BEGIN
        INSERT INTO enrollments (enrollment_id, student_id, course_id)
        VALUES (
            (SELECT NVL(MAX(enrollment_id), 0) + 1 FROM enrollments),
            1016,
            v_course_110_id
        );
        run_test('G6', FALSE, 'Expected -20109 but succeeded');
    EXCEPTION
        WHEN OTHERS THEN
            IF SQLCODE = trg_support_pkg.c_err_gpa_too_low THEN
                run_test('G6', TRUE, SQLERRM);
            ELSE
                run_test('G6', FALSE, SQLERRM);
            END IF;
    END;

    -- G7: UPDATE student 1049 SET status = 'Suspended' -> 1 enrollment set to Dropped
    BEGIN
        UPDATE students
           SET status = 'Suspended'
         WHERE student_id = 1049;

        SELECT COUNT(*)
          INTO v_cnt
          FROM enrollments
         WHERE student_id = 1049
           AND status = 'Dropped';

        run_test('G7', v_cnt = 1, 'Dropped count for student 1049: ' || v_cnt);
    EXCEPTION
        WHEN OTHERS THEN
            run_test('G7', FALSE, SQLERRM);
    END;

    -- G8: INSERT enrollment student 1049, course 105 -> -20102
    BEGIN
        INSERT INTO enrollments (enrollment_id, student_id, course_id)
        VALUES (
            (SELECT NVL(MAX(enrollment_id), 0) + 1 FROM enrollments),
            1049,
            v_course_105_id
        );
        run_test('G8', FALSE, 'Expected -20102 but succeeded');
    EXCEPTION
        WHEN OTHERS THEN
            IF SQLCODE = trg_support_pkg.c_err_student_not_active THEN
                run_test('G8', TRUE, SQLERRM);
            ELSE
                run_test('G8', FALSE, SQLERRM);
            END IF;
    END;

    -- G9: UPDATE course 115 SET max_students = 3 -> Allowed
    BEGIN
        UPDATE courses
           SET max_students = 3
         WHERE course_id = v_course_115_id;

        SELECT COUNT(*)
          INTO v_cnt
          FROM enrollments
         WHERE course_id = v_course_115_id
           AND status = 'Active';

        run_test('G9', SQL%ROWCOUNT = 1 AND v_cnt = 3, 'Course 115 max_students=3, Active=' || v_cnt);
    EXCEPTION
        WHEN OTHERS THEN
            run_test('G9', FALSE, SQLERRM);
    END;

    -- G10: INSERT enrollment student 1020, course 115 -> -20103
    BEGIN
        INSERT INTO enrollments (enrollment_id, student_id, course_id)
        VALUES (
            (SELECT NVL(MAX(enrollment_id), 0) + 1 FROM enrollments),
            1020,
            v_course_115_id
        );
        run_test('G10', FALSE, 'Expected -20103 but succeeded');
    EXCEPTION
        WHEN OTHERS THEN
            IF SQLCODE = trg_support_pkg.c_err_course_full THEN
                run_test('G10', TRUE, SQLERRM);
            ELSE
                run_test('G10', FALSE, SQLERRM);
            END IF;
    END;

    -- G11: UPDATE course 115 SET max_students = 2 -> -20107
    BEGIN
        UPDATE courses
           SET max_students = 2
         WHERE course_id = v_course_115_id;
        run_test('G11', FALSE, 'Expected -20107 but succeeded');
    EXCEPTION
        WHEN OTHERS THEN
            IF SQLCODE = trg_support_pkg.c_err_capacity_too_low THEN
                run_test('G11', TRUE, SQLERRM);
            ELSE
                run_test('G11', FALSE, SQLERRM);
            END IF;
    END;

    -- G12: UPDATE G5 enrollment SET score = 87.3 -> stored as 87.5, grade B
    BEGIN
        UPDATE enrollments
           SET score = 87.3
         WHERE enrollment_id = v_g5_enr_id;

        SELECT COUNT(*)
          INTO v_cnt
          FROM enrollments
         WHERE enrollment_id = v_g5_enr_id
           AND score = 87.5
           AND grade = 'B';

        run_test('G12', v_cnt = 1, 'Enrollment ' || v_g5_enr_id || ' stored as 87.5, grade B');
    EXCEPTION
        WHEN OTHERS THEN
            run_test('G12', FALSE, SQLERRM);
    END;

    -- G13: UPDATE enrollment 5 SET score = 105 -> -20104
    BEGIN
        UPDATE enrollments
           SET score = 105
         WHERE enrollment_id = 5;
        run_test('G13', FALSE, 'Expected -20104 but succeeded');
    EXCEPTION
        WHEN OTHERS THEN
            IF SQLCODE = trg_support_pkg.c_err_invalid_score THEN
                run_test('G13', TRUE, SQLERRM);
            ELSE
                run_test('G13', FALSE, SQLERRM);
            END IF;
    END;

    -- G14: UPDATE enrollment 5 SET grade = 'A' -> -20105
    BEGIN
        UPDATE enrollments
           SET grade = 'A'
         WHERE enrollment_id = 5;
        run_test('G14', FALSE, 'Expected -20105 but succeeded');
    EXCEPTION
        WHEN OTHERS THEN
            IF SQLCODE = trg_support_pkg.c_err_grade_change THEN
                run_test('G14', TRUE, SQLERRM);
            ELSE
                run_test('G14', FALSE, SQLERRM);
            END IF;
    END;

    -- G15: DELETE course 101 -> -20106
    BEGIN
        DELETE FROM courses
         WHERE course_id = v_course_101_id;
        run_test('G15', FALSE, 'Expected -20106 but succeeded');
    EXCEPTION
        WHEN OTHERS THEN
            IF SQLCODE = trg_support_pkg.c_err_course_in_use THEN
                run_test('G15', TRUE, SQLERRM);
            ELSE
                run_test('G15', FALSE, SQLERRM);
            END IF;
    END;

    -- G16: Maintenance mode ON, DELETE enrollment 75 -> -20108, maintenance mode OFF
    BEGIN
        SELECT MIN(enrollment_id) INTO v_g16_enr_id FROM enrollments WHERE enrollment_id = 75;
        IF v_g16_enr_id IS NULL THEN
            SELECT MIN(enrollment_id) INTO v_g16_enr_id FROM enrollments;
        END IF;

        trg_support_pkg.set_maintenance_mode(TRUE);
        BEGIN
            DELETE FROM enrollments
             WHERE enrollment_id = v_g16_enr_id;
            run_test('G16', FALSE, 'Expected -20108 but succeeded');
        EXCEPTION
            WHEN OTHERS THEN
                IF SQLCODE = trg_support_pkg.c_err_maintenance_mode THEN
                    run_test('G16', TRUE, SQLERRM);
                ELSE
                    run_test('G16', FALSE, SQLERRM);
                END IF;
        END;
        trg_support_pkg.set_maintenance_mode(FALSE);
    END;

    -- G17: Count ENROLLMENT_AUDIT rows by action for this run
    SELECT COUNT(*) INTO v_ins_cnt FROM enrollment_audit WHERE action = 'I';
    SELECT COUNT(*) INTO v_upd_cnt FROM enrollment_audit WHERE action = 'U';
    SELECT COUNT(*) INTO v_del_cnt FROM enrollment_audit WHERE action = 'D';
    DBMS_OUTPUT.PUT_LINE('G17 Audit Counts -> I=' || v_ins_cnt || ', U=' || v_upd_cnt || ', D=' || v_del_cnt);

    -- Audit report before ROLLBACK
    report_pkg.audit_report(TRUNC(SYSTIMESTAMP));
END;
/

-- G18: ROLLBACK and verify original state
ROLLBACK;

SELECT
    (SELECT COUNT(*) FROM enrollments)     AS enrollments_cnt,
    (SELECT COUNT(*) FROM students)        AS students_cnt,
    (SELECT max_students FROM courses WHERE course_id = 115 AND ROWNUM = 1) AS course_115_max_students,
    (SELECT COUNT(*) FROM enrollment_audit) AS audit_rows_cnt
FROM dual;