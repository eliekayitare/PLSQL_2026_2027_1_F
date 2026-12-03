-- ===========================================
-- 06_go_live_test.sql | Phase 5.1 Go-Live test
-- Plain SQL only, one transaction, ROLLBACK at the end.
-- Author : Henriette Uwamariya | ID: 29585
-- ===========================================
SET SERVEROUTPUT ON SIZE UNLIMITED

-- start from a clean transaction (removes leftovers from earlier runs)
ROLLBACK;

DECLARE
    v_sid students.student_id%TYPE;
    v_eid enrollments.enrollment_id%TYPE;   -- enrollment created in G5
    v_nid enrollments.enrollment_id%TYPE;   -- next free enrollment id
    v_cnt NUMBER;  v_i NUMBER;  v_u NUMBER;  v_d NUMBER;
    v_f students.first_name%TYPE;  v_l students.last_name%TYPE;
    v_e students.email%TYPE;       v_s students.status%TYPE;
    v_date enrollments.enrollment_date%TYPE;
    v_status enrollments.status%TYPE;
    v_score enrollments.score%TYPE;
    v_grade enrollments.grade%TYPE;
    v_pass PLS_INTEGER := 0;  v_fail PLS_INTEGER := 0;

    -- prints PASS/FAIL for a test that expects a result
    PROCEDURE res(p_test VARCHAR2, p_ok BOOLEAN, p_txt VARCHAR2) IS
    BEGIN
        IF p_ok THEN v_pass := v_pass + 1; ELSE v_fail := v_fail + 1; END IF;
        DBMS_OUTPUT.PUT_LINE(p_test || ': ' || CASE WHEN p_ok THEN 'PASS' ELSE 'FAIL' END
                             || ' - ' || p_txt);
    END;

    -- used in WHEN OTHERS: compares SQLCODE with the package constant
    PROCEDURE err(p_test VARCHAR2, p_expected PLS_INTEGER, p_code PLS_INTEGER, p_msg VARCHAR2) IS
    BEGIN
        IF p_code = p_expected THEN
            v_pass := v_pass + 1;
            DBMS_OUTPUT.PUT_LINE(p_test || ': PASS (' || p_code || ') ' || p_msg);
        ELSE
            v_fail := v_fail + 1;
            DBMS_OUTPUT.PUT_LINE(p_test || ': FAIL - expected ' || p_expected
                                 || ', got ' || p_code || ' ' || p_msg);
        END IF;
    END;
BEGIN
    SELECT MAX(student_id) + 1 INTO v_sid FROM students;

    -- G1: re-save all scores, expect 71 rows and 0 grade mismatches
    BEGIN
        UPDATE enrollments SET score = score WHERE score IS NOT NULL;
        v_cnt := SQL%ROWCOUNT;
        SELECT COUNT(*) INTO v_i FROM enrollments e
        WHERE  e.score IS NOT NULL
        AND    NVL(e.grade,'~') <> CASE WHEN e.score >= 90 THEN 'A' WHEN e.score >= 80 THEN 'B'
                                        WHEN e.score >= 70 THEN 'C' WHEN e.score >= 60 THEN 'D'
                                        ELSE 'F' END;
        res('G1', v_cnt = 71 AND v_i = 0, v_cnt || ' rows updated, mismatches = ' || v_i);
    EXCEPTION WHEN OTHERS THEN res('G1', FALSE, SQLERRM);
    END;

    -- G2: name/e-mail cleanup and default status
    BEGIN
        INSERT INTO students (student_id, first_name, last_name, email)
        VALUES (v_sid, ' jane ', ' DOE', 'Jane.Doe@Email.com');
        SELECT first_name, last_name, email, status INTO v_f, v_l, v_e, v_s
        FROM students WHERE student_id = v_sid;
        res('G2', v_f='Jane' AND v_l='Doe' AND v_e='jane.doe@email.com' AND v_s='Active',
            v_f || ' / ' || v_l || ' / ' || v_e || ' / ' || v_s);
    EXCEPTION WHEN OTHERS THEN res('G2', FALSE, SQLERRM);
    END;

    -- G3: invalid e-mail -> -20101
    BEGIN
        INSERT INTO students (student_id, first_name, last_name, email)
        VALUES (v_sid + 1, 'Bad', 'Mail', 'jane.doe-at-email');
        res('G3', FALSE, 'no error raised');
    EXCEPTION WHEN OTHERS THEN err('G3', trg_support_pkg.c_err_invalid_student, SQLCODE, SQLERRM);
    END;

    -- G4: invalid status -> -20101
    BEGIN
        UPDATE students SET status = 'Expelled' WHERE student_id = 1001;
        res('G4', FALSE, 'no error raised');
    EXCEPTION WHEN OTHERS THEN err('G4', trg_support_pkg.c_err_invalid_student, SQLCODE, SQLERRM);
    END;

    -- G5: default date and status; enrollment_id has no default, so it is generated with SQL
    BEGIN
        SELECT MAX(enrollment_id) + 1 INTO v_eid FROM enrollments;
        INSERT INTO enrollments (enrollment_id, student_id, course_id)
        VALUES (v_eid, 1010, 103);
        SELECT enrollment_date, status INTO v_date, v_status
        FROM   enrollments WHERE enrollment_id = v_eid;
        res('G5', TRUNC(v_date) = TRUNC(SYSDATE) AND v_status = 'Active',
            'enrollment ' || v_eid || ', ' || TO_CHAR(v_date,'YYYY-MM-DD') || ', ' || v_status);
    EXCEPTION WHEN OTHERS THEN res('G5', FALSE, SQLERRM);
    END;

    -- G6: GPA too low for 500-level course -> -20109
    BEGIN
        SELECT MAX(enrollment_id) + 1 INTO v_nid FROM enrollments;
        INSERT INTO enrollments (enrollment_id, student_id, course_id)
        VALUES (v_nid, 1016, 110);
        res('G6', FALSE, 'no error raised');
    EXCEPTION WHEN OTHERS THEN err('G6', trg_support_pkg.c_err_gpa_too_low, SQLCODE, SQLERRM);
    END;

    -- G7 (R8): suspending a student drops the Active enrollment
    BEGIN
        UPDATE students SET status = 'Suspended' WHERE student_id = 1049;
        SELECT COUNT(*) INTO v_cnt FROM enrollments
        WHERE  student_id = 1049 AND status = 'Dropped';
        res('G7', v_cnt = 1, v_cnt || ' enrollment(s) Dropped');
    EXCEPTION WHEN OTHERS THEN res('G7', FALSE, SQLERRM);
    END;

    -- G8: suspended student cannot enrol -> -20102
    BEGIN
        SELECT MAX(enrollment_id) + 1 INTO v_nid FROM enrollments;
        INSERT INTO enrollments (enrollment_id, student_id, course_id)
        VALUES (v_nid, 1049, 105);
        res('G8', FALSE, 'no error raised');
    EXCEPTION WHEN OTHERS THEN err('G8', trg_support_pkg.c_err_student_not_active, SQLCODE, SQLERRM);
    END;

    -- G9: max_students = 3 allowed (3 Active enrollments)
    BEGIN
        UPDATE courses SET max_students = 3 WHERE course_id = 115;
        res('G9', SQL%ROWCOUNT = 1, 'update allowed');
    EXCEPTION WHEN OTHERS THEN res('G9', FALSE, SQLERRM);
    END;

    -- G10: course 115 full -> -20103, insert undone
    BEGIN
        SELECT MAX(enrollment_id) + 1 INTO v_nid FROM enrollments;
        INSERT INTO enrollments (enrollment_id, student_id, course_id)
        VALUES (v_nid, 1020, 115);
        res('G10', FALSE, 'no error raised');
    EXCEPTION WHEN OTHERS THEN
        err('G10', trg_support_pkg.c_err_course_full, SQLCODE, SQLERRM);
        SELECT COUNT(*) INTO v_cnt FROM enrollments
        WHERE  student_id = 1020 AND course_id = 115;
        DBMS_OUTPUT.PUT_LINE('G10: rows for 1020/115 after error = ' || v_cnt);
    END;

    -- G11: max_students = 2 -> -20107
    BEGIN
        UPDATE courses SET max_students = 2 WHERE course_id = 115;
        res('G11', FALSE, 'no error raised');
    EXCEPTION WHEN OTHERS THEN err('G11', trg_support_pkg.c_err_capacity_too_low, SQLCODE, SQLERRM);
    END;

    -- G12: score 87.3 -> 87.5, grade B
    BEGIN
        UPDATE enrollments SET score = 87.3 WHERE enrollment_id = v_eid;
        SELECT score, grade INTO v_score, v_grade FROM enrollments WHERE enrollment_id = v_eid;
        res('G12', v_score = 87.5 AND v_grade = 'B', 'score ' || v_score || ', grade ' || v_grade);
    EXCEPTION WHEN OTHERS THEN res('G12', FALSE, SQLERRM);
    END;

    -- G13: score 105 -> -20104
    BEGIN
        UPDATE enrollments SET score = 105 WHERE enrollment_id = 5;
        res('G13', FALSE, 'no error raised');
    EXCEPTION WHEN OTHERS THEN err('G13', trg_support_pkg.c_err_invalid_score, SQLCODE, SQLERRM);
    END;

    -- G14: grade changed alone -> -20105
    BEGIN
        UPDATE enrollments SET grade = 'A' WHERE enrollment_id = 5;
        res('G14', FALSE, 'no error raised');
    EXCEPTION WHEN OTHERS THEN err('G14', trg_support_pkg.c_err_grade_change, SQLCODE, SQLERRM);
    END;

    -- G15: delete course with enrollments -> -20106
    BEGIN
        DELETE FROM courses WHERE course_id = 101;
        res('G15', FALSE, 'no error raised');
    EXCEPTION WHEN OTHERS THEN err('G15', trg_support_pkg.c_err_course_in_use, SQLCODE, SQLERRM);
    END;

    -- G16: maintenance mode ON, delete -> -20108; always switched off again
    BEGIN
        trg_support_pkg.set_maintenance_mode(TRUE);
        DELETE FROM enrollments WHERE enrollment_id = 75;
        trg_support_pkg.set_maintenance_mode(FALSE);
        res('G16', FALSE, 'no error raised');
    EXCEPTION WHEN OTHERS THEN
        trg_support_pkg.set_maintenance_mode(FALSE);
        err('G16', trg_support_pkg.c_err_maintenance_mode, SQLCODE, SQLERRM);
    END;

    -- G17: audit rows by action, expect I=1, U=73, D=0
    BEGIN
        SELECT NVL(SUM(CASE WHEN action='I' THEN 1 END),0),
               NVL(SUM(CASE WHEN action='U' THEN 1 END),0),
               NVL(SUM(CASE WHEN action='D' THEN 1 END),0)
        INTO   v_i, v_u, v_d FROM enrollment_audit;
        res('G17', v_i = 1 AND v_u = 73 AND v_d = 0, 'I=' || v_i || ' U=' || v_u || ' D=' || v_d);
    EXCEPTION WHEN OTHERS THEN res('G17', FALSE, SQLERRM);
    END;

    -- Audit report before the end of the transaction
    report_pkg.audit_report(TRUNC(SYSTIMESTAMP));

    ROLLBACK;

    -- G18: data back to original state
    BEGIN
        SELECT COUNT(*) INTO v_i FROM enrollments;
        SELECT COUNT(*) INTO v_u FROM students;
        SELECT max_students INTO v_d FROM courses WHERE course_id = 115;
        SELECT COUNT(*) INTO v_cnt FROM enrollment_audit;
        res('G18', v_i = 75 AND v_u = 50 AND v_d = 35 AND v_cnt = 0,
            v_i || ' enrollments, ' || v_u || ' students, course 115 seats ' || v_d
            || ', audit rows ' || v_cnt);
    EXCEPTION WHEN OTHERS THEN res('G18', FALSE, SQLERRM);
    END;

    DBMS_OUTPUT.PUT_LINE('TOTAL: ' || v_pass || ' PASS, ' || v_fail || ' FAIL');
END;
/

-- G18 proof with plain 
SELECT (SELECT COUNT(*) FROM enrollments)  AS enrollments,
       (SELECT COUNT(*) FROM students)     AS students,
       (SELECT max_students FROM courses WHERE course_id = 115) AS seats_115,
       (SELECT COUNT(*) FROM enrollment_audit) AS audit_rows
FROM dual;