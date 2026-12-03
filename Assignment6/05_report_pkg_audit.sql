-- ==============================================================================
--  FILE    : 05_report_pkg_audit.sql
--  PHASE   : Phase 4 - Audit Report in report_pkg
--  AUTHOR  : Tuyumvire Elissa | ID: 29736
-- ==============================================================================

SET SERVEROUTPUT ON;

CREATE OR REPLACE PACKAGE report_pkg IS
    -- Existing Assignment 5 reporting routines
    PROCEDURE student_transcript(p_student_id IN NUMBER);
    PROCEDURE course_roster(p_course_id IN NUMBER);

    -- Phase 4: Audit trail report procedure
    PROCEDURE audit_report(p_since IN TIMESTAMP DEFAULT TRUNC(SYSTIMESTAMP));
END report_pkg;
/

CREATE OR REPLACE PACKAGE BODY report_pkg IS

    PROCEDURE student_transcript(p_student_id IN NUMBER) IS
        v_name students.first_name%TYPE;
        v_gpa  students.gpa%TYPE;
    BEGIN
        SELECT first_name || ' ' || last_name, gpa
        INTO v_name, v_gpa
        FROM students
        WHERE student_id = p_student_id;

        DBMS_OUTPUT.PUT_LINE('Transcript: ' || v_name || ' (GPA: ' || v_gpa || ')');
        FOR rec IN (
            SELECT c.course_code, c.course_name, e.score, e.grade, e.status
            FROM enrollments e
            JOIN courses c ON e.course_id = c.course_id
            WHERE e.student_id = p_student_id
            ORDER BY c.course_code
        ) LOOP
            DBMS_OUTPUT.PUT_LINE('  ' || rec.course_code || ' | ' || rec.course_name ||
                                 ' | Score: ' || NVL(TO_CHAR(rec.score), 'N/A') ||
                                 ' | Grade: ' || NVL(rec.grade, 'N/A') ||
                                 ' | Status: ' || rec.status);
        END LOOP;
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            DBMS_OUTPUT.PUT_LINE('Student ' || p_student_id || ' not found.');
    END student_transcript;

    PROCEDURE course_roster(p_course_id IN NUMBER) IS
        v_code courses.course_code%TYPE;
        v_name courses.course_name%TYPE;
    BEGIN
        SELECT course_code, course_name
        INTO v_code, v_name
        FROM courses
        WHERE course_id = p_course_id;

        DBMS_OUTPUT.PUT_LINE('Roster: ' || v_code || ' - ' || v_name);
        FOR rec IN (
            SELECT s.student_id, s.first_name || ' ' || s.last_name AS student_name,
                   e.status, e.score, e.grade
            FROM enrollments e
            JOIN students s ON e.student_id = s.student_id
            WHERE e.course_id = p_course_id
            ORDER BY s.student_id
        ) LOOP
            DBMS_OUTPUT.PUT_LINE('  ' || rec.student_id || ' | ' || rec.student_name ||
                                 ' | ' || rec.status ||
                                 ' | Score: ' || NVL(TO_CHAR(rec.score), 'N/A') ||
                                 ' (' || NVL(rec.grade, '-') || ')');
        END LOOP;
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            DBMS_OUTPUT.PUT_LINE('Course ' || p_course_id || ' not found.');
    END course_roster;

    PROCEDURE audit_report(p_since IN TIMESTAMP DEFAULT TRUNC(SYSTIMESTAMP)) IS
        -- Explicit outer cursor over distinct enrollments changed since p_since
        CURSOR c_enrollments IS
            SELECT DISTINCT
                   a.enrollment_id,
                   NVL(s.first_name || ' ' || s.last_name, 'Student #' || a.student_id) AS student_name,
                   NVL(c.course_code, 'Course #' || a.course_id) AS course_code
            FROM enrollment_audit a
            LEFT JOIN students s ON a.student_id = s.student_id
            LEFT JOIN courses c  ON a.course_id  = c.course_id
            WHERE a.changed_at >= p_since
            ORDER BY a.enrollment_id;

        -- Parameterized inner cursor over audit rows in chronological order
        CURSOR c_changes(p_enrollment_id IN NUMBER) IS
            SELECT action,
                   old_status,
                   new_status,
                   old_score,
                   new_score,
                   old_grade,
                   new_grade,
                   changed_by,
                   changed_at
            FROM enrollment_audit
            WHERE enrollment_id = p_enrollment_id
              AND changed_at >= p_since
            ORDER BY changed_at ASC, audit_id ASC;

        v_enr_rec   c_enrollments%ROWTYPE;
        v_ins_count NUMBER := 0;
        v_upd_count NUMBER := 0;
        v_del_count NUMBER := 0;
    BEGIN
        DBMS_OUTPUT.PUT_LINE('==========================================================');
        DBMS_OUTPUT.PUT_LINE('ENROLLMENT AUDIT REPORT (Since: ' ||
                             TO_CHAR(p_since, 'YYYY-MM-DD HH24:MI:SS') || ')');
        DBMS_OUTPUT.PUT_LINE('==========================================================');

        OPEN c_enrollments;
        LOOP
            FETCH c_enrollments INTO v_enr_rec;
            EXIT WHEN c_enrollments%NOTFOUND;

            DBMS_OUTPUT.PUT_LINE(
                'Enrollment ' || v_enr_rec.enrollment_id || ' | ' ||
                v_enr_rec.student_name || ' | ' || v_enr_rec.course_code
            );

            FOR chg IN c_changes(v_enr_rec.enrollment_id) LOOP
                DBMS_OUTPUT.PUT_LINE(
                    '  ' || chg.action ||
                    ' status ' || NVL(chg.old_status, 'NULL') || ' -> ' || NVL(chg.new_status, 'NULL') ||
                    ' score '  || NVL(TO_CHAR(chg.old_score), 'NULL') || ' -> ' || NVL(TO_CHAR(chg.new_score), 'NULL') ||
                    ' grade '  || NVL(chg.old_grade, 'NULL') || ' -> ' || NVL(chg.new_grade, 'NULL') ||
                    ' | by '   || chg.changed_by ||
                    ' at '     || TO_CHAR(chg.changed_at, 'HH24:MI:SS')
                );

                CASE chg.action
                    WHEN 'I' THEN v_ins_count := v_ins_count + 1;
                    WHEN 'U' THEN v_upd_count := v_upd_count + 1;
                    WHEN 'D' THEN v_del_count := v_del_count + 1;
                END CASE;
            END LOOP;
        END LOOP;
        CLOSE c_enrollments;

        DBMS_OUTPUT.PUT_LINE('----------------------------------------------------------');
        DBMS_OUTPUT.PUT_LINE(
            'Summary -> Inserts: ' || v_ins_count ||
            ', Updates: ' || v_upd_count ||
            ', Deletes: ' || v_del_count
        );
        DBMS_OUTPUT.PUT_LINE('==========================================================');
    EXCEPTION
        WHEN OTHERS THEN
            IF c_enrollments%ISOPEN THEN
                CLOSE c_enrollments;
            END IF;
            RAISE;
    END audit_report;

END report_pkg;
/

-- Audit report test: one update -> one audit row -> report -> undo
BEGIN
UPDATE enrollments SET score = score WHERE enrollment_id = 16;
report_pkg.audit_report;
END;
/
ROLLBACK;