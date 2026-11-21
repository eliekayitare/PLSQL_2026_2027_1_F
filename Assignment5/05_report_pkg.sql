/*
PACKAGE: report_pkg
Purpose: Tuition calculation, student transcripts, and department course reports (R6, R10)
Public : tuition_for_student, tuition_for_credits, student_transcript, course_report
Author : Cynthia Uwase  ID: 29582
*/
CREATE OR REPLACE PACKAGE report_pkg AS
    FUNCTION tuition_for_credits(p_credits IN NUMBER) RETURN NUMBER;

    FUNCTION tuition_for_student(p_student_id IN NUMBER) RETURN NUMBER;

    PROCEDURE student_transcript(p_student_id IN NUMBER);

    PROCEDURE course_report(p_department IN VARCHAR2 DEFAULT NULL);
END report_pkg;
/

CREATE OR REPLACE PACKAGE BODY report_pkg AS
    -- Routine: tuition_for_credits
    -- Purpose: Calculates tuition amount for a given number of credits
    -- Params : p_credits (IN NUMBER)
    -- Rules  : R10
    FUNCTION tuition_for_credits(p_credits IN NUMBER) RETURN NUMBER IS
    BEGIN
        RETURN NVL(p_credits, 0) * reg_constants_pkg.c_tuition_per_credit;
    END tuition_for_credits;

    -- Routine: tuition_for_student
    -- Purpose: Sums credits over Active enrollments and delegates to tuition_for_credits
    -- Params : p_student_id (IN NUMBER)
    -- Rules  : R10
    FUNCTION tuition_for_student(p_student_id IN NUMBER) RETURN NUMBER IS
        v_total_credits NUMBER := 0;
    BEGIN
        SELECT NVL(SUM(c.credits), 0)
          INTO v_total_credits
          FROM enrollments e
          JOIN courses c ON c.course_id = e.course_id
         WHERE e.student_id = p_student_id
           AND e.status = reg_constants_pkg.c_status_active;

        RETURN tuition_for_credits(v_total_credits);
    END tuition_for_student;

    -- Routine: student_transcript
    -- Purpose: Prints courses, GPA, total credits, and formatted tuition for a student
    -- Params : p_student_id (IN NUMBER)
    -- Rules  : R6, R10
    PROCEDURE student_transcript(p_student_id IN NUMBER) IS
        v_gpa           students.gpa%TYPE;
        v_total_credits NUMBER := 0;
        v_tuition       NUMBER := 0;

        CURSOR c_enrollments IS
            SELECT c.course_code,
                   c.course_name,
                   NVL(c.credits, 0) AS credits,
                   e.score,
                   e.status,
                   reg_util_pkg.letter_grade(e.score) AS calc_grade
              FROM enrollments e
              JOIN courses c ON c.course_id = e.course_id
             WHERE e.student_id = p_student_id
             ORDER BY c.course_code;
    BEGIN
        SELECT gpa
          INTO v_gpa
          FROM students
         WHERE student_id = p_student_id;

        DBMS_OUTPUT.PUT_LINE('============================================================');
        DBMS_OUTPUT.PUT_LINE('TRANSCRIPT: ' || reg_util_pkg.student_name(p_student_id)
                             || ' (ID: ' || p_student_id || ')');
        DBMS_OUTPUT.PUT_LINE('------------------------------------------------------------');

        FOR r_rec IN c_enrollments LOOP
            DBMS_OUTPUT.PUT_LINE(
                r_rec.course_code || ' | ' ||
                r_rec.course_name || ' | Credits: ' || r_rec.credits || ' | ' ||
                CASE
                    WHEN r_rec.score IS NULL THEN 'Not graded'
                    ELSE 'Score: ' || TO_CHAR(r_rec.score, 'FM990.0')
                END || ' | Grade: ' || NVL(r_rec.calc_grade, '-')
            );

            IF r_rec.status = reg_constants_pkg.c_status_active THEN
                v_total_credits := v_total_credits + r_rec.credits;
            END IF;
        END LOOP;

        v_tuition := tuition_for_student(p_student_id);

        DBMS_OUTPUT.PUT_LINE('------------------------------------------------------------');
        DBMS_OUTPUT.PUT_LINE('GPA          : ' || TO_CHAR(NVL(v_gpa, 0), 'FM0.00'));
        DBMS_OUTPUT.PUT_LINE('Total Credits: ' || v_total_credits);
        DBMS_OUTPUT.PUT_LINE('Tuition      : ' || reg_util_pkg.format_rwf(v_tuition));
        DBMS_OUTPUT.PUT_LINE('============================================================');
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            DBMS_OUTPUT.PUT_LINE('Student ID ' || p_student_id || ' not found.');
    END student_transcript;

    -- Routine: course_report
    -- Purpose: Prints course capacity and grade distribution using explicit and parameterized cursors
    -- Params : p_department (IN VARCHAR2 DEFAULT NULL)
    -- Rules  : R3, R6
    PROCEDURE course_report(p_department IN VARCHAR2 DEFAULT NULL) IS
        CURSOR c_courses (p_dept VARCHAR2) IS
            SELECT course_id,
                   course_code,
                   course_name,
                   department,
                   max_students
              FROM courses
             WHERE p_dept IS NULL
                OR UPPER(department) = UPPER(TRIM(p_dept))
             ORDER BY course_code;

        CURSOR c_course_scores (p_cid NUMBER) IS
            SELECT score
              FROM enrollments
             WHERE course_id = p_cid;

        v_course c_courses%ROWTYPE;
        v_grade  VARCHAR2(5);
        v_cnt_a  NUMBER;
        v_cnt_b  NUMBER;
        v_cnt_c  NUMBER;
        v_cnt_d  NUMBER;
        v_cnt_f  NUMBER;
        v_cnt_ng NUMBER;
    BEGIN
        OPEN c_courses(p_department);
        LOOP
            FETCH c_courses INTO v_course;
            EXIT WHEN c_courses%NOTFOUND;

            v_cnt_a  := 0;
            v_cnt_b  := 0;
            v_cnt_c  := 0;
            v_cnt_d  := 0;
            v_cnt_f  := 0;
            v_cnt_ng := 0;

            FOR r_sc IN c_course_scores(v_course.course_id) LOOP
                IF r_sc.score IS NULL THEN
                    v_cnt_ng := v_cnt_ng + 1;
                ELSE
                    v_grade := reg_util_pkg.letter_grade(r_sc.score);
                    CASE v_grade
                        WHEN 'A' THEN v_cnt_a := v_cnt_a + 1;
                        WHEN 'B' THEN v_cnt_b := v_cnt_b + 1;
                        WHEN 'C' THEN v_cnt_c := v_cnt_c + 1;
                        WHEN 'D' THEN v_cnt_d := v_cnt_d + 1;
                        ELSE v_cnt_f := v_cnt_f + 1;
                    END CASE;
                END IF;
            END LOOP;

            DBMS_OUTPUT.PUT_LINE(
                v_course.course_code || ' (' || NVL(v_course.department, 'N/A') || ')' ||
                ' | Seats left: ' || NVL(TO_CHAR(reg_util_pkg.seats_left(v_course.course_id)), 'N/A') ||
                ' | A:' || v_cnt_a ||
                ' B:' || v_cnt_b ||
                ' C:' || v_cnt_c ||
                ' D:' || v_cnt_d ||
                ' F:' || v_cnt_f ||
                ' Ungraded:' || v_cnt_ng
            );
        END LOOP;
        CLOSE c_courses;
    END course_report;
END report_pkg;
/

-- Compare tuition_for_student (1001..1010) with Phase 0 baseline
SELECT s.student_id,
       reg_util_pkg.student_name(s.student_id) AS full_name,
       reg_util_pkg.format_rwf(report_pkg.tuition_for_student(s.student_id)) AS tuition_formatted
  FROM students s
 WHERE s.student_id BETWEEN 1001 AND 1010
 ORDER BY s.student_id;