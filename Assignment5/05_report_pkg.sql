-- ============================================================================
-- SCRIPT  : 05_report_pkg.sql
-- PURPOSE : Phase 4 - Reporting & Tuition Package (Cursors, Loops, SQL Tuition)
-- MODULE  : Registrar Module 2.0
-- ============================================================================
-- ============================================================================
-- PACKAGE : report_pkg
-- Purpose : Computes student tuition (SQL-callable) and generates formatted
--           student transcripts and department course reports (R6, R7, R9, R10).
-- Public  : tuition_for_credits, tuition_for_student,
--           student_transcript, course_report
-- Rules   : R3, R6, R7, R9, R10
-- Author  : Diane Iradukunda  ID: 20251SEN123
-- ============================================================================
CREATE OR REPLACE PACKAGE report_pkg IS

    -- Pure function: applies tuition rate constant to a credit count (Rule R10)
    FUNCTION tuition_for_credits(p_credits IN NUMBER) RETURN NUMBER;

    -- Pure function: calculates Active enrollment tuition for a student (Rule R10)
    FUNCTION tuition_for_student(p_student_id IN NUMBER) RETURN NUMBER;

    -- Prints full course transcript, GPA, credits, and formatted RWF tuition
    PROCEDURE student_transcript(p_student_id IN NUMBER);

    -- Prints course capacity and grade breakdown for one or all departments
    PROCEDURE course_report(p_department IN VARCHAR2 DEFAULT NULL);

END report_pkg;
/

CREATE OR REPLACE PACKAGE BODY report_pkg IS

    -- ========================================================================
    -- PUBLIC FUNCTION: tuition_for_credits
    -- Purpose : Multiplies credit count by reg_constants_pkg.c_tuition_per_credit
    -- Params  : p_credits IN NUMBER
    -- Rules   : R9, R10
    -- ========================================================================
    FUNCTION tuition_for_credits(p_credits IN NUMBER) RETURN NUMBER IS
    BEGIN
        RETURN NVL(p_credits, 0) * reg_constants_pkg.c_tuition_per_credit;
    END tuition_for_credits;

    -- ========================================================================
    -- PUBLIC FUNCTION: tuition_for_student
    -- Purpose : Sums credits of Active enrollments for p_student_id and calls
    --           tuition_for_credits (Rule R10). SQL-callable.
    -- Params  : p_student_id IN NUMBER
    -- Rules   : R9, R10
    -- ========================================================================
    FUNCTION tuition_for_student(p_student_id IN NUMBER) RETURN NUMBER IS
        v_total_credits NUMBER := 0;
    BEGIN
        SELECT NVL(SUM(c.credits), 0)
        INTO v_total_credits
        FROM enrollments e
        JOIN courses c ON e.course_id = c.course_id
        WHERE e.student_id = p_student_id
          AND e.status = reg_constants_pkg.c_status_active;

        RETURN tuition_for_credits(v_total_credits);
    END tuition_for_student;

    -- ========================================================================
    -- PUBLIC PROCEDURE: student_transcript
    -- Purpose : Uses a cursor FOR loop to print each enrolled course, score,
    --           letter grade, GPA, total Active credits, and formatted tuition.
    -- Params  : p_student_id IN NUMBER
    -- Rules   : R6, R7, R9, R10
    -- ========================================================================
    PROCEDURE student_transcript(p_student_id IN NUMBER) IS
        v_stu_name       VARCHAR2(120);
        v_gpa            students.gpa%TYPE;
        v_status         students.status%TYPE;
        v_active_credits NUMBER := 0;
        v_course_count   NUMBER := 0;
        v_score_text     VARCHAR2(20);
        v_grade_text     VARCHAR2(5);

        CURSOR c_transcript IS
            SELECT c.course_code,
                   c.course_name,
                   c.credits,
                   e.status AS enr_status,
                   e.score
            FROM enrollments e
            JOIN courses c ON e.course_id = c.course_id
            WHERE e.student_id = p_student_id
            ORDER BY c.course_code;
    BEGIN
        -- Verify student exists
        SELECT reg_util_pkg.student_name(student_id), gpa, status
        INTO v_stu_name, v_gpa, v_status
        FROM students
        WHERE student_id = p_student_id;

        DBMS_OUTPUT.PUT_LINE('====================================================================');
        DBMS_OUTPUT.PUT_LINE('ACADEMIC TRANSCRIPT: ' || v_stu_name || ' (ID: ' || p_student_id || ')');
        DBMS_OUTPUT.PUT_LINE('Status: ' || v_status || ' | Cumulative GPA: ' || TO_CHAR(NVL(v_gpa, 0), 'FM0.00'));
        DBMS_OUTPUT.PUT_LINE('--------------------------------------------------------------------');
        DBMS_OUTPUT.PUT_LINE(RPAD('CODE', 9) || RPAD('COURSE TITLE', 32) || RPAD('CR', 4) || RPAD('SCORE', 13) || 'GRADE');
        DBMS_OUTPUT.PUT_LINE('--------------------------------------------------------------------');

        -- Cursor FOR loop over student's enrollments
        FOR rec IN c_transcript LOOP
            v_course_count := v_course_count + 1;

            IF rec.enr_status = reg_constants_pkg.c_status_active THEN
                v_active_credits := v_active_credits + NVL(rec.credits, 0);
            END IF;

            IF rec.score IS NULL THEN
                v_score_text := 'Not graded';
                v_grade_text := '-';
            ELSE
                v_score_text := TO_CHAR(rec.score, 'FM990.0');
                v_grade_text := NVL(reg_util_pkg.letter_grade(rec.score), '-');
            END IF;

            DBMS_OUTPUT.PUT_LINE(
                RPAD(rec.course_code, 9) ||
                RPAD(SUBSTR(rec.course_name, 1, 30), 32) ||
                RPAD(rec.credits, 4) ||
                RPAD(v_score_text, 13) ||
                v_grade_text
            );
        END LOOP;

        IF v_course_count = 0 THEN
            DBMS_OUTPUT.PUT_LINE('No enrollments found for this student.');
        END IF;

        DBMS_OUTPUT.PUT_LINE('--------------------------------------------------------------------');
        DBMS_OUTPUT.PUT_LINE('GPA             : ' || TO_CHAR(NVL(v_gpa, 0), 'FM0.00'));
        DBMS_OUTPUT.PUT_LINE('Active Credits  : ' || v_active_credits);
        DBMS_OUTPUT.PUT_LINE('Total Tuition   : ' || reg_util_pkg.format_rwf(tuition_for_student(p_student_id)));
        DBMS_OUTPUT.PUT_LINE('====================================================================');
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            DBMS_OUTPUT.PUT_LINE('Transcript Error: Student ID ' || p_student_id || ' not found.');
    END student_transcript;

    -- ========================================================================
    -- PUBLIC PROCEDURE: course_report
    -- Purpose : Explicit outer cursor (OPEN/FETCH/CLOSE) over courses in a
    --           department (or all departments if NULL) and inner parameterized
    --           cursor over each course's enrollments.
    -- Params  : p_department IN VARCHAR2 DEFAULT NULL
    -- Rules   : R3, R6, R9
    -- ========================================================================
    PROCEDURE course_report(p_department IN VARCHAR2 DEFAULT NULL) IS
        -- Explicit outer cursor over courses
        CURSOR c_courses IS
            SELECT course_id, course_code, course_name, department, max_students
            FROM courses
            WHERE p_department IS NULL
               OR UPPER(department) = UPPER(TRIM(p_department))
            ORDER BY department, course_code;

        -- Inner parameterized cursor over a single course's enrollments
        CURSOR c_enr(cp_course_id NUMBER) IS
            SELECT score, status
            FROM enrollments
            WHERE course_id = cp_course_id;

        v_course      c_courses%ROWTYPE;
        v_seats_left  NUMBER;
        v_cnt_a       NUMBER;
        v_cnt_b       NUMBER;
        v_cnt_c       NUMBER;
        v_cnt_d       NUMBER;
        v_cnt_f       NUMBER;
        v_cnt_ungr    NUMBER;
        v_grade       VARCHAR2(2);
    BEGIN
        DBMS_OUTPUT.PUT_LINE('================================================================================');
        DBMS_OUTPUT.PUT_LINE('COURSE CAPACITY & GRADE DISTRIBUTION REPORT (' || NVL(p_department, 'ALL DEPARTMENTS') || ')');
        DBMS_OUTPUT.PUT_LINE('================================================================================');

        OPEN c_courses;
        LOOP
            FETCH c_courses INTO v_course;
            EXIT WHEN c_courses%NOTFOUND;

            v_cnt_a    := 0;
            v_cnt_b    := 0;
            v_cnt_c    := 0;
            v_cnt_d    := 0;
            v_cnt_f    := 0;
            v_cnt_ungr := 0;

            -- Process each enrollment in this course using inner parameterized cursor
            FOR e_rec IN c_enr(v_course.course_id) LOOP
                IF e_rec.score IS NULL THEN
                    v_cnt_ungr := v_cnt_ungr + 1;
                ELSE
                    v_grade := reg_util_pkg.letter_grade(e_rec.score);
                    CASE v_grade
                        WHEN 'A' THEN v_cnt_a := v_cnt_a + 1;
                        WHEN 'B' THEN v_cnt_b := v_cnt_b + 1;
                        WHEN 'C' THEN v_cnt_c := v_cnt_c + 1;
                        WHEN 'D' THEN v_cnt_d := v_cnt_d + 1;
                        ELSE          v_cnt_f := v_cnt_f + 1;
                    END CASE;
                END IF;
            END LOOP;

            v_seats_left := reg_util_pkg.seats_left(v_course.course_id);

            DBMS_OUTPUT.PUT_LINE(
                RPAD(v_course.course_code, 8) || ' | ' ||
                RPAD(SUBSTR(v_course.course_name, 1, 26), 26) || ' | ' ||
                'Seats Left: ' || LPAD(v_seats_left, 2) || '/' || LPAD(v_course.max_students, 2) || ' | ' ||
                'A:' || v_cnt_a || ' B:' || v_cnt_b || ' C:' || v_cnt_c ||
                ' D:' || v_cnt_d || ' F:' || v_cnt_f || ' Ungraded:' || v_cnt_ungr
            );
        END LOOP;
        CLOSE c_courses;

        DBMS_OUTPUT.PUT_LINE('================================================================================');
    END course_report;

END report_pkg;
/

-- ----------------------------------------------------------------------------
-- VERIFICATION 4.1: SQL Tuition Query (Students 1001 to 1010)
-- Compare directly against Phase 0 Tuition Baseline Query 1
-- ----------------------------------------------------------------------------
SELECT 
    s.student_id,
    reg_util_pkg.student_name(s.student_id) AS student_name,
    report_pkg.tuition_for_student(s.student_id) AS tuition_numeric,
    reg_util_pkg.format_rwf(report_pkg.tuition_for_student(s.student_id)) AS tuition_formatted
FROM students s
WHERE s.student_id BETWEEN 1001 AND 1010
ORDER BY s.student_id;

-- ----------------------------------------------------------------------------
-- VERIFICATION 4.2 & 4.3: Student Transcript & Computer Science Course Report
-- Compare Computer Science output directly against Phase 0 Grade Distribution
-- ----------------------------------------------------------------------------
SET SERVEROUTPUT ON;
BEGIN
    report_pkg.student_transcript(1001);
    DBMS_OUTPUT.PUT_LINE('');
    report_pkg.course_report('Computer Science');
END;
/