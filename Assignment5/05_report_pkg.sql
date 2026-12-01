-- ============================================================
-- PACKAGE: report_pkg
-- Purpose: Financial tuition calculations, student academic
--          transcripts, and departmental course reports
-- Public : tuition_for_credits,
--          tuition_for_student,
--          student_transcript,
--          course_report
-- Rules  : R3, R6, R9, R10
-- Author : Mark Rwabuneza | ID: 28750
-- ============================================================

CREATE OR REPLACE PACKAGE report_pkg AS

    -- Computes RWF tuition for a given credit count (Rule R10)
    FUNCTION tuition_for_credits(
        p_credits IN NUMBER
    ) RETURN NUMBER;

    -- Computes total RWF tuition for a student's Active enrollments (Rule R10)
    FUNCTION tuition_for_student(
        p_student_id IN NUMBER
    ) RETURN NUMBER;

    -- Prints a formatted academic transcript and tuition summary for a student
    PROCEDURE student_transcript(
        p_student_id IN NUMBER
    );

    -- Prints course enrollment and grade distribution report by department
    PROCEDURE course_report(
        p_department IN VARCHAR2 DEFAULT NULL
    );

END report_pkg;
/

CREATE OR REPLACE PACKAGE BODY report_pkg AS

    -- ============================================================
    -- FUNCTION: tuition_for_credits
    -- Purpose : Multiplies credit count by c_tuition_per_credit
    -- Params  : p_credits IN NUMBER
    -- Returns : NUMBER (RWF amount, 0 if NULL or <= 0)
    -- Rules   : R10
    -- ============================================================
    FUNCTION tuition_for_credits(
        p_credits IN NUMBER
    ) RETURN NUMBER IS
    BEGIN
        IF p_credits IS NULL OR p_credits <= 0 THEN
            RETURN 0;
        END IF;

        RETURN p_credits * reg_constants_pkg.c_tuition_per_credit;
    END tuition_for_credits;

    -- ============================================================
    -- FUNCTION: tuition_for_student
    -- Purpose : Sums credits of Active enrollments and delegates to
    --           tuition_for_credits
    -- Params  : p_student_id IN NUMBER
    -- Returns : NUMBER (Total tuition in RWF, 0 if no enrollments)
    -- Rules   : R10
    -- ============================================================
    FUNCTION tuition_for_student(
        p_student_id IN NUMBER
    ) RETURN NUMBER IS
        v_total_credits NUMBER := 0;
    BEGIN
        SELECT NVL(SUM(c.credits), 0)
        INTO v_total_credits
        FROM enrollments e
        JOIN courses c ON e.course_id = c.course_id
        WHERE e.student_id = p_student_id
          AND e.status = reg_constants_pkg.c_status_active;

        -- Delegate multiplication to tuition_for_credits
        RETURN tuition_for_credits(v_total_credits);
    END tuition_for_student;

    -- ============================================================
    -- PROCEDURE: student_transcript
    -- Purpose : Prints all enrolled courses, scores, grades, GPA,
    --           credits, and formatted tuition for a student
    -- Params  : p_student_id IN NUMBER
    -- Rules   : R6, R10
    -- ============================================================
    PROCEDURE student_transcript(
        p_student_id IN NUMBER
    ) IS
        v_stud_name     VARCHAR2(101);
        v_gpa           students.gpa%TYPE;
        v_status        students.status%TYPE;
        v_total_credits NUMBER := 0;
        v_tuition       NUMBER := 0;
        v_course_count  NUMBER := 0;

        CURSOR c_transcript IS
            SELECT 
                c.course_code,
                c.course_name,
                c.credits,
                e.score,
                e.status AS enr_status
            FROM 
                enrollments e
            JOIN 
                courses c ON e.course_id = c.course_id
            WHERE 
                e.student_id = p_student_id
            ORDER BY 
                c.course_code;
    BEGIN
        -- Fetch student header details
        BEGIN
            SELECT reg_util_pkg.student_name(student_id), gpa, status
            INTO v_stud_name, v_gpa, v_status
            FROM students
            WHERE student_id = p_student_id;
        EXCEPTION
            WHEN NO_DATA_FOUND THEN
                DBMS_OUTPUT.PUT_LINE('Student ID ' || p_student_id || ' not found.');
                RETURN;
        END;

        DBMS_OUTPUT.PUT_LINE('================================================================================');
        DBMS_OUTPUT.PUT_LINE('OFFICIAL ACADEMIC TRANSCRIPT');
        DBMS_OUTPUT.PUT_LINE('Student : ' || v_stud_name || ' (ID: ' || p_student_id || ') | Status: ' || v_status);
        DBMS_OUTPUT.PUT_LINE('--------------------------------------------------------------------------------');
        DBMS_OUTPUT.PUT_LINE(
            RPAD('CODE', 9) || ' | ' ||
            RPAD('COURSE NAME', 30) || ' | ' ||
            RPAD('CREDITS', 7) || ' | ' ||
            RPAD('SCORE', 11) || ' | ' ||
            'GRADE'
        );
        DBMS_OUTPUT.PUT_LINE('--------------------------------------------------------------------------------');

        FOR r_item IN c_transcript LOOP
            v_course_count := v_course_count + 1;

            IF r_item.enr_status = reg_constants_pkg.c_status_active THEN
                v_total_credits := v_total_credits + r_item.credits;
            END IF;

            DBMS_OUTPUT.PUT_LINE(
                RPAD(r_item.course_code, 9) || ' | ' ||
                RPAD(SUBSTR(r_item.course_name, 1, 30), 30) || ' | ' ||
                LPAD(TO_CHAR(r_item.credits), 7) || ' | ' ||
                RPAD(NVL(TO_CHAR(r_item.score, 'FM990.0'), 'Not graded'), 11) || ' | ' ||
                NVL(reg_util_pkg.letter_grade(r_item.score), '-')
            );
        END LOOP;

        IF v_course_count = 0 THEN
            DBMS_OUTPUT.PUT_LINE('No enrollments recorded.');
        END IF;

        v_tuition := tuition_for_student(p_student_id);

        DBMS_OUTPUT.PUT_LINE('--------------------------------------------------------------------------------');
        DBMS_OUTPUT.PUT_LINE('Cumulative GPA : ' || NVL(TO_CHAR(v_gpa, 'FM990.00'), 'N/A'));
        DBMS_OUTPUT.PUT_LINE('Active Credits : ' || v_total_credits);
        DBMS_OUTPUT.PUT_LINE('Total Tuition  : ' || reg_util_pkg.format_rwf(v_tuition));
        DBMS_OUTPUT.PUT_LINE('================================================================================' || CHR(10));
    END student_transcript;

    -- ============================================================
    -- PROCEDURE: course_report
    -- Purpose : Prints department course rosters, seats left,
    --           averages, and grade distributions via explicit cursors
    -- Params  : p_department IN VARCHAR2 DEFAULT NULL
    -- Rules   : R3, R6
    -- ============================================================
    PROCEDURE course_report(
        p_department IN VARCHAR2 DEFAULT NULL
    ) IS
        -- Explicit outer cursor over courses
        CURSOR c_courses IS
            SELECT 
                course_id,
                course_code,
                course_name,
                instructor,
                department
            FROM 
                courses
            WHERE 
                p_department IS NULL OR department = p_department
            ORDER BY 
                department, course_code;

        -- Parameterized inner cursor over enrollments
        CURSOR c_enrollments (p_course_id courses.course_id%TYPE) IS
            SELECT 
                score
            FROM 
                enrollments
            WHERE 
                course_id = p_course_id;

        v_course c_courses%ROWTYPE;

        -- Per-course metrics
        v_seats_left   NUMBER;
        v_graded_cnt   NUMBER;
        v_ungraded_cnt NUMBER;
        v_sum_score    NUMBER(10, 2);
        v_avg_score    NUMBER(5, 2);
        v_cnt_a        NUMBER;
        v_cnt_b        NUMBER;
        v_cnt_c        NUMBER;
        v_cnt_d        NUMBER;
        v_cnt_f        NUMBER;
        v_grade        VARCHAR2(2);

        -- Department totals
        v_dept_courses NUMBER := 0;
        v_dept_graded  NUMBER := 0;
        v_dept_sum     NUMBER(10, 2) := 0;
        v_dept_a       NUMBER := 0;
        v_dept_b       NUMBER := 0;
        v_dept_c       NUMBER := 0;
        v_dept_d       NUMBER := 0;
        v_dept_f       NUMBER := 0;
    BEGIN
        DBMS_OUTPUT.PUT_LINE('================================================================================');
        DBMS_OUTPUT.PUT_LINE('DEPARTMENT COURSE REPORT: ' || NVL(p_department, 'ALL DEPARTMENTS'));
        DBMS_OUTPUT.PUT_LINE('================================================================================');

        OPEN c_courses;
        LOOP
            FETCH c_courses INTO v_course;
            EXIT WHEN c_courses%NOTFOUND;

            v_dept_courses := v_dept_courses + 1;
            v_graded_cnt   := 0;
            v_ungraded_cnt := 0;
            v_sum_score    := 0;
            v_cnt_a        := 0;
            v_cnt_b        := 0;
            v_cnt_c        := 0;
            v_cnt_d        := 0;
            v_cnt_f        := 0;

            v_seats_left := reg_util_pkg.seats_left(v_course.course_id);

            FOR r_enr IN c_enrollments(v_course.course_id) LOOP
                IF r_enr.score IS NOT NULL THEN
                    v_graded_cnt := v_graded_cnt + 1;
                    v_sum_score  := v_sum_score + r_enr.score;
                    v_grade      := reg_util_pkg.letter_grade(r_enr.score);

                    CASE v_grade
                        WHEN 'A' THEN v_cnt_a := v_cnt_a + 1;
                        WHEN 'B' THEN v_cnt_b := v_cnt_b + 1;
                        WHEN 'C' THEN v_cnt_c := v_cnt_c + 1;
                        WHEN 'D' THEN v_cnt_d := v_cnt_d + 1;
                        WHEN 'F' THEN v_cnt_f := v_cnt_f + 1;
                        ELSE NULL;
                    END CASE;
                ELSE
                    v_ungraded_cnt := v_ungraded_cnt + 1;
                END IF;
            END LOOP;

            IF v_graded_cnt > 0 THEN
                v_avg_score := ROUND(v_sum_score / v_graded_cnt, 2);
            ELSE
                v_avg_score := NULL;
            END IF;

            v_dept_graded := v_dept_graded + v_graded_cnt;
            v_dept_sum    := v_dept_sum + v_sum_score;
            v_dept_a      := v_dept_a + v_cnt_a;
            v_dept_b      := v_dept_b + v_cnt_b;
            v_dept_c      := v_dept_c + v_cnt_c;
            v_dept_d      := v_dept_d + v_cnt_d;
            v_dept_f      := v_dept_f + v_cnt_f;

            DBMS_OUTPUT.PUT_LINE(
                RPAD(v_course.course_code, 8) || ' | ' ||
                RPAD(SUBSTR(v_course.course_name, 1, 22), 22) || ' | ' ||
                'Seats: ' || LPAD(TO_CHAR(v_seats_left), 2) || ' | ' ||
                'Grd/Ungrd: ' || LPAD(TO_CHAR(v_graded_cnt), 2) || '/' || v_ungraded_cnt || ' | ' ||
                'Avg: ' || LPAD(NVL(TO_CHAR(v_avg_score, 'FM990.00'), 'N/A'), 6) || ' | ' ||
                'Dist: ' || v_cnt_a || 'A ' || v_cnt_b || 'B ' || v_cnt_c || 'C ' || v_cnt_d || 'D ' || v_cnt_f || 'F'
            );
        END LOOP;
        CLOSE c_courses;

        DBMS_OUTPUT.PUT_LINE('--------------------------------------------------------------------------------');
        IF v_dept_courses > 0 THEN
            DBMS_OUTPUT.PUT_LINE(
                'DEPT TOTAL: ' || v_dept_courses || ' Courses | Graded: ' || v_dept_graded ||
                ' | Avg: ' ||
                CASE
                    WHEN v_dept_graded > 0 THEN TO_CHAR(ROUND(v_dept_sum / v_dept_graded, 2), 'FM990.00')
                    ELSE 'N/A'
                END ||
                ' | Dist: ' || v_dept_a || 'A ' || v_dept_b || 'B ' || v_dept_c || 'C ' || v_dept_d || 'D ' || v_dept_f || 'F'
            );
        ELSE
            DBMS_OUTPUT.PUT_LINE('No courses found for department.');
        END IF;
        DBMS_OUTPUT.PUT_LINE('================================================================================' || CHR(10));
    EXCEPTION
        WHEN OTHERS THEN
            IF c_courses%ISOPEN THEN
                CLOSE c_courses;
            END IF;
            RAISE;
    END course_report;

END report_pkg;
/

-- ------------------------------------------------------------
-- Verification Calls for Phase 4
-- ------------------------------------------------------------

-- 1. SQL comparison against Phase 0 Tuition Baseline (Students 1001 to 1010)
SELECT 
    student_id,
    reg_util_pkg.student_name(student_id) AS student_name,
    report_pkg.tuition_for_student(student_id) AS calculated_tuition,
    reg_util_pkg.format_rwf(report_pkg.tuition_for_student(student_id)) AS formatted_tuition
FROM 
    students
WHERE 
    student_id BETWEEN 1001 AND 1010
ORDER BY 
    student_id ASC;

-- 2. Transcript and Departmental Course Report Verification
BEGIN
    report_pkg.student_transcript(1001);
    report_pkg.course_report('Computer Science');
END;
/