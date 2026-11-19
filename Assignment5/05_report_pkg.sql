SET SERVEROUTPUT ON;

-- ============================================================================
-- PACKAGE: report_pkg
-- Purpose: Tuition calculation and student/course reports using cursors
--          and loops (Rules R6, R7, R10).
-- Public : tuition_for_credits, tuition_for_student,
--          student_transcript, course_report
-- Author : IRIBAGIZA Benitha Laura | ID: 29594
-- ============================================================================
CREATE OR REPLACE PACKAGE report_pkg IS
    FUNCTION tuition_for_credits(p_credits IN NUMBER) RETURN NUMBER;

    FUNCTION tuition_for_student(p_student_id IN NUMBER) RETURN NUMBER;

    PROCEDURE student_transcript(p_student_id IN NUMBER);

    PROCEDURE course_report(p_department IN VARCHAR2 DEFAULT NULL);
END report_pkg;
/

CREATE OR REPLACE PACKAGE BODY report_pkg IS
    -- ========================================================================
    -- Routine: tuition_for_credits
    -- Purpose: Calculate tuition amount for a given number of credits using
    --          the tuition rate constant from reg_constants_pkg.
    -- Params : p_credits (IN NUMBER) - credit count
    -- Rules  : R10 (credits * c_tuition_per_credit; 0 if NULL/non-positive)
    -- ========================================================================
    FUNCTION tuition_for_credits(p_credits IN NUMBER) RETURN NUMBER IS
    BEGIN
        IF p_credits IS NULL OR p_credits <= 0 THEN
            RETURN 0;
        END IF;

        RETURN p_credits * reg_constants_pkg.c_tuition_per_credit;
    END tuition_for_credits;

    -- ========================================================================
    -- Routine: tuition_for_student
    -- Purpose: Calculate total tuition for a student over Active enrollments
    --          by summing active credits and delegating to tuition_for_credits.
    -- Params : p_student_id (IN NUMBER) - student primary key
    -- Rules  : R10 (counts Active enrollments; calls tuition_for_credits)
    -- ========================================================================
    FUNCTION tuition_for_student(p_student_id IN NUMBER) RETURN NUMBER IS
        v_total_credits NUMBER := 0;
    BEGIN
        SELECT NVL(SUM(c.credits), 0)
          INTO v_total_credits
          FROM enrollments e
          JOIN courses c
            ON e.course_id = c.course_id
         WHERE e.student_id = p_student_id
           AND e.status = reg_constants_pkg.c_status_active;

        RETURN tuition_for_credits(v_total_credits);
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            RETURN tuition_for_credits(0);
    END tuition_for_student;

    -- ========================================================================
    -- Routine: student_transcript
    -- Purpose: Print a student's course enrollments using a cursor FOR loop,
    --          followed by GPA, total credits, and formatted tuition.
    -- Params : p_student_id (IN NUMBER) - student primary key
    -- Rules  : R6, R7, R10
    -- ========================================================================
    PROCEDURE student_transcript(p_student_id IN NUMBER) IS
        v_stu_name      VARCHAR2(200);
        v_gpa           students.gpa%TYPE;
        v_total_credits NUMBER := 0;
        v_tuition       NUMBER := 0;
        v_row_count     NUMBER := 0;
        v_grade_disp    VARCHAR2(10);
        v_score_disp    VARCHAR2(20);
    BEGIN
        BEGIN
            SELECT reg_util_pkg.student_name(student_id), NVL(gpa, 0)
              INTO v_stu_name, v_gpa
              FROM students
             WHERE student_id = p_student_id;
        EXCEPTION
            WHEN NO_DATA_FOUND THEN
                DBMS_OUTPUT.PUT_LINE('Student ID ' || p_student_id || ' not found.');
                RETURN;
        END;

        DBMS_OUTPUT.PUT_LINE('============================================================');
        DBMS_OUTPUT.PUT_LINE('STUDENT TRANSCRIPT: ' || v_stu_name || ' (ID: ' || p_student_id || ')');
        DBMS_OUTPUT.PUT_LINE('============================================================');

        FOR rec IN (
            SELECT c.course_code,
                   c.course_name,
                   c.credits,
                   e.score,
                   e.status
              FROM enrollments e
              JOIN courses c
                ON e.course_id = c.course_id
             WHERE e.student_id = p_student_id
             ORDER BY c.course_code
        ) LOOP
            v_row_count := v_row_count + 1;

            IF rec.score IS NULL THEN
                v_score_disp := 'Not graded';
                v_grade_disp := 'N/A';
            ELSE
                v_score_disp := TO_CHAR(reg_util_pkg.round_score(rec.score));
                v_grade_disp := reg_util_pkg.letter_grade(reg_util_pkg.round_score(rec.score));
            END IF;

            IF rec.status = reg_constants_pkg.c_status_active THEN
                v_total_credits := v_total_credits + NVL(rec.credits, 0);
            END IF;

            DBMS_OUTPUT.PUT_LINE(
                rec.course_code || ' | ' ||
                rec.course_name || ' | Credits: ' || rec.credits ||
                ' | Score: ' || v_score_disp ||
                ' | Grade: ' || v_grade_disp
            );
        END LOOP;

        IF v_row_count = 0 THEN
            DBMS_OUTPUT.PUT_LINE('No enrollments found for this student.');
        END IF;

        v_tuition := tuition_for_student(p_student_id);

        DBMS_OUTPUT.PUT_LINE('------------------------------------------------------------');
        DBMS_OUTPUT.PUT_LINE('GPA           : ' || TO_CHAR(v_gpa, '0.00'));
        DBMS_OUTPUT.PUT_LINE('Active Credits: ' || v_total_credits);
        DBMS_OUTPUT.PUT_LINE('Tuition       : ' || reg_util_pkg.format_rwf(v_tuition));
        DBMS_OUTPUT.PUT_LINE('============================================================');
    END student_transcript;

    -- ========================================================================
    -- Routine: course_report
    -- Purpose: Print course enrollment details, remaining seats, and grade
    --          distribution using an explicit outer cursor and a parameterized
    --          inner cursor.
    -- Params : p_department (IN VARCHAR2 DEFAULT NULL) - optional department
    -- Rules  : R3, R6
    -- ========================================================================
    PROCEDURE course_report(p_department IN VARCHAR2 DEFAULT NULL) IS
        CURSOR c_courses (p_dept VARCHAR2) IS
            SELECT course_id,
                   course_code,
                   course_name,
                   department,
                   max_students
              FROM courses
             WHERE p_dept IS NULL OR department = p_dept
             ORDER BY course_code;

        CURSOR c_enrollments (p_cid NUMBER) IS
            SELECT s.student_id,
                   reg_util_pkg.student_name(s.student_id) AS full_name,
                   e.score,
                   e.status
              FROM enrollments e
              JOIN students s
                ON e.student_id = s.student_id
             WHERE e.course_id = p_cid
             ORDER BY s.student_id;

        v_course_rec c_courses%ROWTYPE;
        v_enr_rec    c_enrollments%ROWTYPE;
        v_cnt_a      NUMBER;
        v_cnt_b      NUMBER;
        v_cnt_c      NUMBER;
        v_cnt_d      NUMBER;
        v_cnt_f      NUMBER;
        v_cnt_ungr   NUMBER;
        v_grade      VARCHAR2(2);
        v_seats      NUMBER;
    BEGIN
        IF c_courses%ISOPEN THEN
            CLOSE c_courses;
        END IF;

        OPEN c_courses(p_department);
        LOOP
            FETCH c_courses INTO v_course_rec;
            EXIT WHEN c_courses%NOTFOUND;

            v_cnt_a    := 0;
            v_cnt_b    := 0;
            v_cnt_c    := 0;
            v_cnt_d    := 0;
            v_cnt_f    := 0;
            v_cnt_ungr := 0;
            v_seats    := reg_util_pkg.seats_left(v_course_rec.course_id);

            DBMS_OUTPUT.PUT_LINE('------------------------------------------------------------');
            DBMS_OUTPUT.PUT_LINE(
                'Course: ' || v_course_rec.course_code || ' - ' || v_course_rec.course_name ||
                ' (' || v_course_rec.department || ')'
            );
            DBMS_OUTPUT.PUT_LINE('Seats left: ' || NVL(TO_CHAR(v_seats), 'N/A'));

            IF c_enrollments%ISOPEN THEN
                CLOSE c_enrollments;
            END IF;

            OPEN c_enrollments(v_course_rec.course_id);
            LOOP
                FETCH c_enrollments INTO v_enr_rec;
                EXIT WHEN c_enrollments%NOTFOUND;

                IF v_enr_rec.score IS NULL THEN
                    v_cnt_ungr := v_cnt_ungr + 1;
                ELSE
                    v_grade := reg_util_pkg.letter_grade(reg_util_pkg.round_score(v_enr_rec.score));
                    IF v_grade = 'A' THEN
                        v_cnt_a := v_cnt_a + 1;
                    ELSIF v_grade = 'B' THEN
                        v_cnt_b := v_cnt_b + 1;
                    ELSIF v_grade = 'C' THEN
                        v_cnt_c := v_cnt_c + 1;
                    ELSIF v_grade = 'D' THEN
                        v_cnt_d := v_cnt_d + 1;
                    ELSE
                        v_cnt_f := v_cnt_f + 1;
                    END IF;
                END IF;
            END LOOP;
            CLOSE c_enrollments;

            DBMS_OUTPUT.PUT_LINE(
                'Grades -> A: ' || v_cnt_a ||
                ', B: ' || v_cnt_b ||
                ', C: ' || v_cnt_c ||
                ', D: ' || v_cnt_d ||
                ', F: ' || v_cnt_f ||
                ', Ungraded: ' || v_cnt_ungr
            );
        END LOOP;
        CLOSE c_courses;
    EXCEPTION
        WHEN OTHERS THEN
            IF c_enrollments%ISOPEN THEN
                CLOSE c_enrollments;
            END IF;
            IF c_courses%ISOPEN THEN
                CLOSE c_courses;
            END IF;
            RAISE;
    END course_report;
END report_pkg;
/

-- Compare tuition_for_student (1001..1010) against Phase 0 tuition baseline
SELECT s.student_id,
       reg_util_pkg.student_name(s.student_id) AS full_name,
       report_pkg.tuition_for_student(s.student_id) AS tuition_num,
       reg_util_pkg.format_rwf(report_pkg.tuition_for_student(s.student_id)) AS tuition_formatted
  FROM students s
 WHERE s.student_id BETWEEN 1001 AND 1010
 ORDER BY s.student_id;