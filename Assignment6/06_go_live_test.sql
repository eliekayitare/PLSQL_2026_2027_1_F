-- ===========================================
-- SCRIPT  : 06_go_live_test.sql
-- Phase   : 5 - Go-Live test (G1-G18)
-- Purpose : proves R1-R11 with plain SQL against the triggers, in one
--           transaction, then rolls the whole run back
-- Objects : none created; uses STUDENTS, COURSES, ENROLLMENTS,
--           ENROLLMENT_AUDIT and TRG_SUPPORT_PKG
-- Rules   : R1-R11
-- Author  : GIRUMUGISHA UWURUKUNDO Leonce | ID: 20251SEN473
-- ===========================================
-- Run AFTER 01-05, in the same schema.
--
-- Each test sits in its own inner block so an expected error cannot
-- stop the harness. Expected errors are compared with the
-- TRG_SUPPORT_PKG constants; a different SQLCODE prints FAIL with
-- SQLERRM, which is how a mutating-table error or a missing trigger
-- would show up. The single ROLLBACK at G18 belongs to the harness,
-- never to a package or a trigger (R9).
--
-- The statements use the lecturer's ids on purpose (student 1001,
-- 1010, 1016, 1020, 1049; courses 101, 110, 115; enrollments 5, 75;
-- 71 graded rows). The pre-flight block prints what your database
-- actually contains. If a line says WARN, substitute an equivalent
-- id here and explain the difference in H14 of the report.
--
-- G2 and G5 insert only the columns the rules touch. If the DESC at
-- the end of the pre-flight shows another NOT NULL column without a
-- default, add it to those two INSERT statements and say so in H4.
-- ===========================================

SET ECHO ON
SET SERVEROUTPUT ON SIZE UNLIMITED
SET SQLBLANKLINES ON
SET DEFINE OFF
SET LINESIZE 220
SET PAGESIZE 500
SET FEEDBACK ON
SET VERIFY OFF

COLUMN column_name  FORMAT A22 HEADING 'COLUMN'
COLUMN data_type    FORMAT A18 HEADING 'TYPE'
COLUMN nullable     FORMAT A4  HEADING 'NULL'
COLUMN data_default FORMAT A26 HEADING 'DEFAULT'


PROMPT
PROMPT ===========================================================
PROMPT 0. PRE-FLIGHT - what this script assumes about the data
PROMPT ===========================================================

DECLARE
    v_n      NUMBER;
    v_status students.status%TYPE;
    v_gpa    students.gpa%TYPE;
    v_code   courses.course_code%TYPE;
    v_max    courses.max_students%TYPE;
    v_active NUMBER;

    PROCEDURE note (
        p_label  IN VARCHAR2,
        p_ok     IN BOOLEAN,
        p_detail IN VARCHAR2
    ) IS
    BEGIN
        DBMS_OUTPUT.PUT_LINE(
            RPAD(p_label, 44) ||
            CASE WHEN p_ok THEN 'OK    ' ELSE 'WARN  ' END ||
            p_detail);
    END note;
BEGIN
    DBMS_OUTPUT.PUT_LINE('--- Row counts ---');

    SELECT COUNT(*) INTO v_n FROM students;
    note('students', v_n > 0, v_n || ' row(s); brief expects 50');

    SELECT COUNT(*) INTO v_n FROM enrollments;
    note('enrollments', v_n > 0, v_n || ' row(s); brief expects 75');

    SELECT COUNT(*) INTO v_n FROM enrollments WHERE score IS NOT NULL;
    note('graded enrollments (G1 row count)', v_n > 0,
         v_n || ' row(s); brief expects 71');

    SELECT COUNT(*) INTO v_n FROM enrollment_audit;
    note('audit rows before the run', v_n = 0,
         v_n || ' row(s); G18 expects 0 after rollback');

    SELECT COUNT(*) INTO v_n
    FROM   user_sequences
    WHERE  sequence_name = 'ENROLLMENT_SEQ';
    note('sequence ENROLLMENT_SEQ exists', v_n = 1, v_n || ' match(es)');

    SELECT COUNT(*) INTO v_n
    FROM   user_sequences
    WHERE  sequence_name = 'ENROLLMENT_AUDIT_SEQ';
    note('sequence ENROLLMENT_AUDIT_SEQ exists', v_n = 1, v_n || ' match(es)');

    DBMS_OUTPUT.PUT_LINE('--- Students the tests name ---');

    FOR r IN (SELECT 1001 AS id, 'G4 invalid status'   AS role FROM dual
              UNION ALL
              SELECT 1010, 'G5 defaults'               FROM dual
              UNION ALL
              SELECT 1016, 'G6 GPA below 3.0'          FROM dual
              UNION ALL
              SELECT 1020, 'G10 course full'           FROM dual
              UNION ALL
              SELECT 1049, 'G7 cascade / G8 not Active' FROM dual
             )
    LOOP
        BEGIN
            SELECT status, gpa
            INTO   v_status, v_gpa
            FROM   students
            WHERE  student_id = r.id;

            note('student ' || r.id || ' (' || r.role || ')', TRUE,
                 'status=' || NVL(v_status, 'NULL') ||
                 ' gpa=' || NVL(TO_CHAR(v_gpa), 'NULL'));
        EXCEPTION
            WHEN NO_DATA_FOUND THEN
                note('student ' || r.id || ' (' || r.role || ')',
                     FALSE, 'NOT FOUND');
        END;
    END LOOP;

    -- G6 needs 1016 Active with GPA below 3.0
    SELECT COUNT(*) INTO v_n
    FROM   students
    WHERE  student_id = 1016
    AND    UPPER(NVL(status, 'X')) = 'ACTIVE'
    AND    (gpa IS NULL OR gpa < 3.00);
    note('1016 is Active with GPA < 3.0', v_n = 1, v_n || ' match(es)');

    -- G7 expects exactly one Active enrollment to cascade
    SELECT COUNT(*) INTO v_n
    FROM   enrollments
    WHERE  student_id = 1049
    AND    UPPER(status) = 'ACTIVE';
    note('1049 Active enrollments before G7', v_n = 1,
         v_n || ' row(s); G7 expects 1');

    DBMS_OUTPUT.PUT_LINE('--- Courses the tests name ---');

    FOR r IN (SELECT 101 AS id, 'G15 delete protected' AS role FROM dual
              UNION ALL
              SELECT 110, 'G6 500-level target'        FROM dual
              UNION ALL
              SELECT 115, 'G9-G11 capacity boundary'   FROM dual
             )
    LOOP
        BEGIN
            SELECT course_code, max_students
            INTO   v_code, v_max
            FROM   courses
            WHERE  course_id = r.id;

            SELECT COUNT(*) INTO v_active
            FROM   enrollments
            WHERE  course_id = r.id
            AND    UPPER(status) = 'ACTIVE';

            note('course ' || r.id || ' (' || r.role || ')', TRUE,
                 'code=' || v_code || ' max=' || v_max ||
                 ' active=' || v_active ||
                 ' advanced=' ||
                 CASE WHEN REGEXP_SUBSTR(v_code, '[0-9]') = '5'
                      THEN 'YES' ELSE 'no' END);
        EXCEPTION
            WHEN NO_DATA_FOUND THEN
                note('course ' || r.id || ' (' || r.role || ')',
                     FALSE, 'NOT FOUND');
        END;
    END LOOP;

    -- G15 needs course 101 to own at least one enrollment
    SELECT COUNT(*) INTO v_n
    FROM   enrollments
    WHERE  course_id = 101;
    note('course 101 has enrollments', v_n > 0, v_n || ' row(s)');

    -- G9/G11 assume course 115 is exactly full at 3 Active
    SELECT COUNT(*) INTO v_n
    FROM   enrollments
    WHERE  course_id = 115
    AND    UPPER(status) = 'ACTIVE';
    note('course 115 Active count before G9', v_n = 3,
         v_n || ' row(s); G9 sets max_students = 3');

    DBMS_OUTPUT.PUT_LINE('--- Enrollments the tests name ---');

    FOR r IN (SELECT 5  AS id, 'G13 score / G14 grade' AS role FROM dual
              UNION ALL
              SELECT 75, 'G16 maintenance'             FROM dual
             )
    LOOP
        SELECT COUNT(*) INTO v_n
        FROM   enrollments
        WHERE  enrollment_id = r.id;
        note('enrollment ' || r.id || ' (' || r.role || ')', v_n = 1,
             v_n || ' row(s)');
    END LOOP;

    DBMS_OUTPUT.PUT_LINE('');
    DBMS_OUTPUT.PUT_LINE('If every line above is OK, G1-G18 should all pass.');
    DBMS_OUTPUT.PUT_LINE('A WARN line means that test needs a different id:');
    DBMS_OUTPUT.PUT_LINE('change it in this file and record the change in H14.');
END;
/

-- The two INSERT statements in this script list only these columns.
-- Any NOT NULL column below without a default must be added to G2
-- (STUDENTS) or G5 (ENROLLMENTS).
SELECT table_name, column_name, data_type, nullable, data_default
FROM   user_tab_columns
WHERE  table_name IN ('STUDENTS', 'ENROLLMENTS')
AND    nullable = 'N'
ORDER  BY table_name, column_id;


PROMPT
PROMPT ===========================================================
PROMPT G1-G18 - one transaction, rolled back at G18
PROMPT ===========================================================

DECLARE
    v_start            TIMESTAMP := SYSTIMESTAMP;

    v_base_students    NUMBER;
    v_base_enrollments NUMBER;
    v_base_max115      NUMBER;
    v_base_audit       NUMBER;

    v_new_student_id   NUMBER;
    v_g5_id            NUMBER;
    v_g5_rows          NUMBER := 0;

    v_g1_rows          NUMBER := 0;
    v_cascade_rows     NUMBER := 0;
    v_g12_rows         NUMBER := 0;
    v_expected_upd     NUMBER;

    v_rowcount         NUMBER;
    v_n                NUMBER;
    v_bad              NUMBER;

    v_fname            students.first_name%TYPE;
    v_lname            students.last_name%TYPE;
    v_email            students.email%TYPE;
    v_status           students.status%TYPE;
    v_max              courses.max_students%TYPE;
    v_date             enrollments.enrollment_date%TYPE;
    v_score            enrollments.score%TYPE;
    v_grade            enrollments.grade%TYPE;

    v_ins              NUMBER;
    v_upd              NUMBER;
    v_del              NUMBER;

    v_audit_before     NUMBER;
    v_audit_after      NUMBER;

    PROCEDURE report_test (
        p_test  IN VARCHAR2,
        p_ok    IN BOOLEAN,
        p_detail IN VARCHAR2
    ) IS
    BEGIN
        DBMS_OUTPUT.PUT_LINE(
            CASE WHEN p_ok THEN '  PASS  ' ELSE '  FAIL  ' END ||
            RPAD(p_test, 42) || p_detail);
    END report_test;

    PROCEDURE report_error (
        p_test     IN VARCHAR2,
        p_expected IN PLS_INTEGER,
        p_actual   IN PLS_INTEGER,
        p_message  IN VARCHAR2
    ) IS
    BEGIN
        IF p_actual = p_expected THEN
            DBMS_OUTPUT.PUT_LINE(
                '  PASS  ' || RPAD(p_test, 42) ||
                p_actual || ' ' || p_message);
        ELSE
            DBMS_OUTPUT.PUT_LINE(
                '  FAIL  ' || RPAD(p_test, 42) ||
                'expected ' || p_expected || ', got ' || p_actual ||
                ' - ' || p_message);
        END IF;
    END report_error;
BEGIN
    -- A previous aborted run could have left the flag on.
    trg_support_pkg.set_maintenance_mode(FALSE);

    SELECT COUNT(*) INTO v_base_students    FROM students;
    SELECT COUNT(*) INTO v_base_enrollments FROM enrollments;
    SELECT COUNT(*) INTO v_base_audit       FROM enrollment_audit;

    BEGIN
        SELECT max_students
        INTO   v_base_max115
        FROM   courses
        WHERE  course_id = 115;
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            v_base_max115 := NULL;
    END;

    DBMS_OUTPUT.PUT_LINE('Baseline for this run: students=' ||
        v_base_students || ' enrollments=' || v_base_enrollments ||
        ' course_115.max_students=' || NVL(TO_CHAR(v_base_max115), 'NULL') ||
        ' audit_rows=' || v_base_audit);


    -- -----------------------------------------------------------
    -- G1  R5/R7  every graded row is re-derived by the trigger
    -- -----------------------------------------------------------
    DBMS_OUTPUT.PUT_LINE('');
    DBMS_OUTPUT.PUT_LINE('G1 [SHOT 12]  UPDATE enrollments SET score = score WHERE score IS NOT NULL');
    BEGIN
        UPDATE enrollments
        SET    score = score
        WHERE  score IS NOT NULL;

        v_g1_rows := SQL%ROWCOUNT;
        DBMS_OUTPUT.PUT_LINE('  rows updated = ' || v_g1_rows ||
            '  (brief expects 71; explain any difference in H14)');

        SELECT COUNT(*)
        INTO   v_bad
        FROM   enrollments e
        WHERE  e.score IS NOT NULL
        AND    (e.grade IS NULL
                OR e.grade <> CASE
                                  WHEN e.score >= 90 THEN 'A'
                                  WHEN e.score >= 80 THEN 'B'
                                  WHEN e.score >= 70 THEN 'C'
                                  WHEN e.score >= 60 THEN 'D'
                                  ELSE 'F'
                              END);

        report_test('G1 mismatch after the update',
                    v_bad = 0,
                    v_bad || ' row(s) still disagree with the R5 CASE');
    EXCEPTION
        WHEN OTHERS THEN
            report_test('G1', FALSE, 'unexpected ' || SQLERRM);
    END;


    -- -----------------------------------------------------------
    -- G2  R1  names and e-mail are cleaned, status defaults
    -- -----------------------------------------------------------
    DBMS_OUTPUT.PUT_LINE('');
    DBMS_OUTPUT.PUT_LINE('G2 [SHOT 4]  INSERT student through the ' ||
                         'screen values (no status supplied)');
    BEGIN
        SELECT NVL(MAX(student_id), 0) + 1
        INTO   v_new_student_id
        FROM   students;

        INSERT INTO students (student_id, first_name, last_name, email)
        VALUES (v_new_student_id, ' jane ', ' DOE', 'Jane.Doe@Email.com');

        SELECT first_name, last_name, email, status
        INTO   v_fname, v_lname, v_email, v_status
        FROM   students
        WHERE  student_id = v_new_student_id;

        report_test('G2 stored values',
                    v_fname = 'Jane'
                    AND v_lname = 'Doe'
                    AND v_email = 'jane.doe@email.com'
                    AND v_status = reg_constants_pkg.c_status_active,
                    v_fname || ' / ' || v_lname || ' / ' ||
                    v_email || ' / ' || NVL(v_status, 'NULL'));
    EXCEPTION
        WHEN OTHERS THEN
            report_test('G2', FALSE, 'unexpected ' || SQLERRM);
    END;


    -- -----------------------------------------------------------
    -- G3  R1  an e-mail without @ is refused
    -- -----------------------------------------------------------
    DBMS_OUTPUT.PUT_LINE('');
    DBMS_OUTPUT.PUT_LINE('G3 [SHOT 4]  INSERT student e-mail ' ||
                         'jane.doe-at-email');
    BEGIN
        SELECT NVL(MAX(student_id), 0) + 1
        INTO   v_new_student_id
        FROM   students;

        INSERT INTO students (student_id, first_name, last_name, email)
        VALUES (v_new_student_id, 'John', 'Smith', 'jane.doe-at-email');

        report_test('G3 bad e-mail',
                    FALSE, 'INSERT accepted; expected -20101');
    EXCEPTION
        WHEN OTHERS THEN
            report_error('G3 bad e-mail',
                         trg_support_pkg.c_err_invalid_student,
                         SQLCODE, SQLERRM);
    END;


    -- -----------------------------------------------------------
    -- G4  R1  a status outside the four names is refused
    -- -----------------------------------------------------------
    DBMS_OUTPUT.PUT_LINE('');
    DBMS_OUTPUT.PUT_LINE('G4 [SHOT 5]  UPDATE student 1001 SET status = ''Expelled''');
    BEGIN
        UPDATE students
        SET    status = 'Expelled'
        WHERE  student_id = 1001;

        report_test('G4 bad status',
                    FALSE, 'UPDATE accepted; expected -20101');
    EXCEPTION
        WHEN OTHERS THEN
            report_error('G4 bad status',
                         trg_support_pkg.c_err_invalid_student,
                         SQLCODE, SQLERRM);
    END;

    SELECT COUNT(*) INTO v_n
    FROM   students
    WHERE  status = 'Expelled';
    report_test('G4 nothing stored', v_n = 0,
                v_n || ' Expelled row(s) exist');


    -- -----------------------------------------------------------
    -- G5  R2  date and status are filled in by the trigger
    -- -----------------------------------------------------------
    DBMS_OUTPUT.PUT_LINE('');
    DBMS_OUTPUT.PUT_LINE('G5 [SHOT 6]  INSERT enrollment student 1010, ' ||
                         'course 103, no date or status');
    BEGIN
        INSERT INTO enrollments (enrollment_id, student_id, course_id)
        VALUES (enrollment_seq.NEXTVAL, 1010, 103);

        v_g5_id   := enrollment_seq.CURRVAL;
        v_g5_rows := 1;

        SELECT enrollment_date, status
        INTO   v_date, v_status
        FROM   enrollments
        WHERE  enrollment_id = v_g5_id;

        DBMS_OUTPUT.PUT_LINE('  new enrollment_id = ' || v_g5_id);
        report_test('G5 defaults',
                    TRUNC(v_date) = TRUNC(SYSDATE)
                    AND UPPER(v_status) = UPPER(reg_constants_pkg.c_status_active),
                    'date=' || TO_CHAR(v_date, 'YYYY-MM-DD') ||
                    ' status=' || NVL(v_status, 'NULL'));
    EXCEPTION
        WHEN OTHERS THEN
            report_test('G5', FALSE, 'unexpected ' || SQLERRM);
    END;


    -- -----------------------------------------------------------
    -- G6  R11  a 500-level course needs GPA 3.0
    -- -----------------------------------------------------------
    DBMS_OUTPUT.PUT_LINE('');
    DBMS_OUTPUT.PUT_LINE('G6 [SHOT 6]  INSERT enrollment student 1016, ' ||
                         'course 110');
    BEGIN
        INSERT INTO enrollments (enrollment_id, student_id, course_id)
        VALUES (enrollment_seq.NEXTVAL, 1016, 110);

        report_test('G6 GPA below 3.0',
                    FALSE, 'INSERT accepted; expected -20109');
    EXCEPTION
        WHEN OTHERS THEN
            report_error('G6 GPA below 3.0',
                         trg_support_pkg.c_err_gpa_too_low,
                         SQLCODE, SQLERRM);
    END;


    -- -----------------------------------------------------------
    -- G7  R8  suspending a student drops the Active enrollments
    -- -----------------------------------------------------------
    DBMS_OUTPUT.PUT_LINE('');
    DBMS_OUTPUT.PUT_LINE('G7 [SHOT 7]  UPDATE student 1049 SET status = ''Suspended''');
    BEGIN
        SELECT COUNT(*)
        INTO   v_cascade_rows
        FROM   enrollments
        WHERE  student_id = 1049
        AND    UPPER(status) = UPPER(reg_constants_pkg.c_status_active);

        UPDATE students
        SET    status = 'Suspended'
        WHERE  student_id = 1049;

        v_rowcount := SQL%ROWCOUNT;

        SELECT COUNT(*)
        INTO   v_n
        FROM   enrollments
        WHERE  student_id = 1049
        AND    UPPER(status) = UPPER(reg_constants_pkg.c_status_active);

        report_test('G7 cascade',
                    v_rowcount = 1 AND v_n = 0,
                    v_cascade_rows || ' row(s) expected to become Dropped; ' ||
                    v_n || ' still Active');
    EXCEPTION
        WHEN OTHERS THEN
            v_cascade_rows := 0;
            report_test('G7', FALSE, 'unexpected ' || SQLERRM);
    END;


    -- -----------------------------------------------------------
    -- G8  R3  a Suspended student cannot enroll
    -- -----------------------------------------------------------
    DBMS_OUTPUT.PUT_LINE('');
    DBMS_OUTPUT.PUT_LINE('G8 [SHOT 7]  INSERT enrollment student 1049, ' ||
                         'course 105');
    BEGIN
        INSERT INTO enrollments (enrollment_id, student_id, course_id)
        VALUES (enrollment_seq.NEXTVAL, 1049, 105);

        report_test('G8 student not Active',
                    FALSE, 'INSERT accepted; expected -20102');
    EXCEPTION
        WHEN OTHERS THEN
            report_error('G8 student not Active',
                         trg_support_pkg.c_err_student_not_active,
                         SQLCODE, SQLERRM);
    END;


    -- -----------------------------------------------------------
    -- G9  R4/R9  max_students may equal the Active count
    -- -----------------------------------------------------------
    DBMS_OUTPUT.PUT_LINE('');
    DBMS_OUTPUT.PUT_LINE('G9 [SHOT 8]  UPDATE course 115 SET max_students = 3');
    BEGIN
        UPDATE courses
        SET    max_students = 3
        WHERE  course_id = 115;

        v_rowcount := SQL%ROWCOUNT;

        SELECT max_students
        INTO   v_max
        FROM   courses
        WHERE  course_id = 115;

        report_test('G9 boundary allowed',
                    v_rowcount = 1 AND v_max = 3,
                    'max_students=' || NVL(TO_CHAR(v_max), 'NULL') ||
                    ', rows=' || v_rowcount);
    EXCEPTION
        WHEN OTHERS THEN
            report_test('G9', FALSE, 'unexpected ' || SQLERRM);
    END;


    -- -----------------------------------------------------------
    -- G10  R4  the statement-level trigger refuses the 4th seat
    -- -----------------------------------------------------------
    DBMS_OUTPUT.PUT_LINE('');
    DBMS_OUTPUT.PUT_LINE('G10 [SHOT 8]  INSERT enrollment student 1020, ' ||
                         'course 115');
    BEGIN
        INSERT INTO enrollments (enrollment_id, student_id, course_id)
        VALUES (enrollment_seq.NEXTVAL, 1020, 115);

        report_test('G10 course full',
                    FALSE, 'INSERT accepted; expected -20103');
    EXCEPTION
        WHEN OTHERS THEN
            report_error('G10 course full',
                         trg_support_pkg.c_err_course_full,
                         SQLCODE, SQLERRM);
    END;

    SELECT COUNT(*) INTO v_n
    FROM   enrollments
    WHERE  course_id = 115
    AND    UPPER(status) = 'ACTIVE';
    report_test('G10 insert undone', v_n = 3,
                'course 115 still has ' || v_n || ' Active row(s)');


    -- -----------------------------------------------------------
    -- G11  R9  max_students may not drop below the Active count
    -- -----------------------------------------------------------
    DBMS_OUTPUT.PUT_LINE('');
    DBMS_OUTPUT.PUT_LINE('G11 [SHOT 8]  UPDATE course 115 SET max_students = 2');
    BEGIN
        UPDATE courses
        SET    max_students = 2
        WHERE  course_id = 115;

        report_test('G11 capacity too low',
                    FALSE, 'UPDATE accepted; expected -20107');
    EXCEPTION
        WHEN OTHERS THEN
            report_error('G11 capacity too low',
                         trg_support_pkg.c_err_capacity_too_low,
                         SQLCODE, SQLERRM);
    END;

    SELECT max_students INTO v_max
    FROM   courses
    WHERE  course_id = 115;
    report_test('G11 value unchanged', v_max = 3,
                'max_students is still ' || NVL(TO_CHAR(v_max), 'NULL'));


    -- -----------------------------------------------------------
    -- G12  R5  a score is rounded to the nearest half point
    -- -----------------------------------------------------------
    DBMS_OUTPUT.PUT_LINE('');
    DBMS_OUTPUT.PUT_LINE('G12 [SHOT 9]  UPDATE the G5 enrollment SET score = 87.3');
    IF v_g5_id IS NULL THEN
        report_test('G12 rounding', FALSE,
                    'G5 did not create an enrollment');
    ELSE
        BEGIN
            UPDATE enrollments
            SET    score = 87.3
            WHERE  enrollment_id = v_g5_id;

            v_g12_rows := SQL%ROWCOUNT;

            SELECT score, grade
            INTO   v_score, v_grade
            FROM   enrollments
            WHERE  enrollment_id = v_g5_id;

            report_test('G12 rounding',
                        v_g12_rows = 1 AND v_score = 87.5 AND v_grade = 'B',
                        'score=' || NVL(TO_CHAR(v_score), 'NULL') ||
                        ' grade=' || NVL(v_grade, 'NULL'));
        EXCEPTION
            WHEN OTHERS THEN
                v_g12_rows := 0;
                report_test('G12', FALSE, 'unexpected ' || SQLERRM);
        END;
    END IF;


    -- -----------------------------------------------------------
    -- G13  R5  a score above 100 is refused before rounding
    -- -----------------------------------------------------------
    DBMS_OUTPUT.PUT_LINE('');
    DBMS_OUTPUT.PUT_LINE('G13 [SHOT 9]  UPDATE enrollment 5 SET score = 105');
    BEGIN
        UPDATE enrollments
        SET    score = 105
        WHERE  enrollment_id = 5;

        IF SQL%ROWCOUNT = 0 THEN
            report_test('G13 invalid score', FALSE,
                        'enrollment 5 not found; nothing was tested');
        ELSE
            report_test('G13 invalid score', FALSE,
                        '105 accepted; expected -20104');
        END IF;
    EXCEPTION
        WHEN OTHERS THEN
            report_error('G13 invalid score',
                         trg_support_pkg.c_err_invalid_score,
                         SQLCODE, SQLERRM);
    END;


    -- -----------------------------------------------------------
    -- G14  R6  a grade may not change on its own
    -- -----------------------------------------------------------
    DBMS_OUTPUT.PUT_LINE('');
    DBMS_OUTPUT.PUT_LINE('G14 [SHOT 9]  UPDATE enrollment 5 SET grade = ''A''');
    BEGIN
        UPDATE enrollments
        SET    grade = 'A'
        WHERE  enrollment_id = 5;

        IF SQL%ROWCOUNT = 0 THEN
            report_test('G14 grade-only change', FALSE,
                        'enrollment 5 not found; nothing was tested');
        ELSE
            report_test('G14 grade-only change', FALSE,
                        'grade change accepted; expected -20105');
        END IF;
    EXCEPTION
        WHEN OTHERS THEN
            report_error('G14 grade-only change',
                         trg_support_pkg.c_err_grade_change,
                         SQLCODE, SQLERRM);
    END;


    -- -----------------------------------------------------------
    -- G15  R9  a course with enrollments cannot be deleted
    -- -----------------------------------------------------------
    DBMS_OUTPUT.PUT_LINE('');
    DBMS_OUTPUT.PUT_LINE('G15 [SHOT 10]  DELETE course 101');
    BEGIN
        DELETE FROM courses
        WHERE  course_id = 101;

        IF SQL%ROWCOUNT = 0 THEN
            report_test('G15 course in use', FALSE,
                        'course 101 not found; nothing was tested');
        ELSE
            report_test('G15 course in use', FALSE,
                        'course deleted; expected -20106');
        END IF;
    EXCEPTION
        WHEN OTHERS THEN
            report_error('G15 course in use',
                         trg_support_pkg.c_err_course_in_use,
                         SQLCODE, SQLERRM);
    END;


    -- -----------------------------------------------------------
    -- G16  R10  no enrollment DML while maintenance mode is on
    -- -----------------------------------------------------------
    DBMS_OUTPUT.PUT_LINE('');
    DBMS_OUTPUT.PUT_LINE('G16 [SHOT 11]  maintenance ON, DELETE enrollment 75, ' ||
                         'maintenance OFF');
    BEGIN
        trg_support_pkg.set_maintenance_mode(TRUE);
        DBMS_OUTPUT.PUT_LINE('  maintenance mode = ' ||
            CASE WHEN trg_support_pkg.is_maintenance_mode
                 THEN 'ON' ELSE 'OFF' END);

        BEGIN
            DELETE FROM enrollments
            WHERE  enrollment_id = 75;

            report_test('G16 maintenance mode',
                        FALSE, 'DELETE accepted; expected -20108');
        EXCEPTION
            WHEN OTHERS THEN
                report_error('G16 maintenance mode',
                             trg_support_pkg.c_err_maintenance_mode,
                             SQLCODE, SQLERRM);
        END;

        trg_support_pkg.set_maintenance_mode(FALSE);
        DBMS_OUTPUT.PUT_LINE('  maintenance mode = ' ||
            CASE WHEN trg_support_pkg.is_maintenance_mode
                 THEN 'ON' ELSE 'OFF' END);
        report_test('G16 mode switched off',
                    NOT trg_support_pkg.is_maintenance_mode,
                    'the flag must be OFF for the remaining tests');
    EXCEPTION
        WHEN OTHERS THEN
            trg_support_pkg.set_maintenance_mode(FALSE);
            report_test('G16', FALSE, 'harness error ' || SQLERRM);
    END;


    -- -----------------------------------------------------------
    -- G17  R7  the audit rows add up to what the tests changed
    -- -----------------------------------------------------------
    DBMS_OUTPUT.PUT_LINE('');
    DBMS_OUTPUT.PUT_LINE('G17 [SHOT 13]  ENROLLMENT_AUDIT rows for this run');

    SELECT NVL(SUM(CASE WHEN action = 'I' THEN 1 ELSE 0 END), 0),
           NVL(SUM(CASE WHEN action = 'U' THEN 1 ELSE 0 END), 0),
           NVL(SUM(CASE WHEN action = 'D' THEN 1 ELSE 0 END), 0)
    INTO   v_ins, v_upd, v_del
    FROM   enrollment_audit
    WHERE  changed_at >= v_start;

    v_expected_upd := v_g1_rows + v_cascade_rows + v_g12_rows;

    report_test('G17 audit counts',
                v_ins = v_g5_rows
                AND v_upd = v_expected_upd
                AND v_del = 0,
                'I=' || v_ins || ' (expected ' || v_g5_rows || ')  ' ||
                'U=' || v_upd || ' (expected ' || v_expected_upd || ')  ' ||
                'D=' || v_del || ' (expected 0)');
    DBMS_OUTPUT.PUT_LINE('  where: G1=' || v_g1_rows ||
        '  G7 cascade=' || v_cascade_rows ||
        '  G12=' || v_g12_rows ||
        '  G5 insert=' || v_g5_rows);
    DBMS_OUTPUT.PUT_LINE('  brief expects I=1 U=73 D=0 when G1 hits 71 rows');


    -- -----------------------------------------------------------
    -- G17b  R7  the audit report over the same window, read-only
    -- -----------------------------------------------------------
    DBMS_OUTPUT.PUT_LINE('');
    DBMS_OUTPUT.PUT_LINE('G17b [SHOT 14]  report_pkg.audit_report(v_start)');

    SELECT COUNT(*) INTO v_audit_before FROM enrollment_audit;

    report_pkg.audit_report(p_since => v_start);

    SELECT COUNT(*) INTO v_audit_after FROM enrollment_audit;

    report_test('audit_report is read-only',
                v_audit_after = v_audit_before,
                v_audit_before || ' row(s) before, ' ||
                v_audit_after || ' after');


    -- -----------------------------------------------------------
    -- G18  the harness rolls the whole run back
    -- -----------------------------------------------------------
    DBMS_OUTPUT.PUT_LINE('');
    DBMS_OUTPUT.PUT_LINE('G18 [SHOT 13]  ROLLBACK (harness, not a package)');

    ROLLBACK;

    SELECT COUNT(*) INTO v_n FROM enrollments;
    report_test('G18 enrollments restored',
                v_n = v_base_enrollments,
                v_n || ' (baseline ' || v_base_enrollments ||
                ', brief 75)');

    SELECT COUNT(*) INTO v_n FROM students;
    report_test('G18 students restored',
                v_n = v_base_students,
                v_n || ' (baseline ' || v_base_students ||
                ', brief 50)');

    IF v_base_max115 IS NULL THEN
        report_test('G18 course 115 max_students',
                    FALSE, 'course 115 was not found before the run');
    ELSE
        SELECT max_students INTO v_max
        FROM   courses
        WHERE  course_id = 115;

        report_test('G18 course 115 max_students',
                    v_max = v_base_max115,
                    NVL(TO_CHAR(v_max), 'NULL') || ' (baseline ' ||
                    v_base_max115 || ', brief 35)');

        SELECT reg_util_pkg.fn_seats_left(115)
        INTO   v_n
        FROM   dual;

        DBMS_OUTPUT.PUT_LINE('  seats left in course 115 = ' || v_n);
    END IF;

    SELECT COUNT(*) INTO v_n
    FROM   enrollment_audit
    WHERE  changed_at >= v_start;
    report_test('G18 audit rows for this run',
                v_n = 0, v_n || ' row(s) survived the rollback');

    SELECT COUNT(*) INTO v_n FROM enrollment_audit;
    report_test('G18 audit rows in the table',
                v_n = v_base_audit,
                v_n || ' (before the run ' || v_base_audit || ')');

    BEGIN
        DBMS_OUTPUT.PUT_LINE('  ENROLLMENT_AUDIT_SEQ.CURRVAL after rollback = ' ||
                             enrollment_audit_seq.CURRVAL);
        DBMS_OUTPUT.PUT_LINE('  a gap is expected: sequences do not roll back');
    EXCEPTION
        WHEN OTHERS THEN
            DBMS_OUTPUT.PUT_LINE('  ENROLLMENT_AUDIT_SEQ has no CURRVAL ' ||
                                 'in this session (no audit rows were written)');
    END;

    DBMS_OUTPUT.PUT_LINE('');
    DBMS_OUTPUT.PUT_LINE('===========================================================');
    DBMS_OUTPUT.PUT_LINE(' End of G1-G18. Every PASS line is evidence for H1-H14.');
    DBMS_OUTPUT.PUT_LINE(' A FAIL line is a real finding: keep it, explain it');
    DBMS_OUTPUT.PUT_LINE(' in H15/H16, and fix the trigger - do not hide it.');
    DBMS_OUTPUT.PUT_LINE('===========================================================');
END;
/