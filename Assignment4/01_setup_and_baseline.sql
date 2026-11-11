
-- =====================================================
-- ASSIGNMENT 4: AUCA REGISTRAR MODULE
-- PHASE 0: SETUP AND SQL BASELINE
-- Author: Muyango Hirwa Herve
-- Student ID: 29276
-- =====================================================

-- 0.1 CREATE REGISTRAR_LOG TABLE

CREATE TABLE registrar_log (
    log_id NUMBER PRIMARY KEY,
    action VARCHAR2(30) NOT NULL,
    student_id NUMBER,
    course_id NUMBER,
    details VARCHAR2(400),
    logged_by VARCHAR2(30) DEFAULT USER,
    logged_at DATE DEFAULT SYSDATE,

    CONSTRAINT registrar_log_action_ck
    CHECK (
        action IN (
            'ENROLL',
            'ENROLL_REJECTED',
            'SCORE',
            'SCORE_REJECTED',
            'GPA_UPDATE'
        )
    )
);

-- CREATE SEQUENCE

CREATE SEQUENCE registrar_log_seq
START WITH 1
INCREMENT BY 1
NOCACHE
NOCYCLE;


-- =====================================================
-- 0.2 (A) CAPACITY OVERVIEW
-- =====================================================

SELECT
    c.course_code,
    c.course_name,
    c.max_students,

    COUNT(e.enrollment_id) AS active_enrollments,

    c.max_students - COUNT(e.enrollment_id) AS seats_left,

    ROUND(
        COUNT(e.enrollment_id) / NULLIF(c.max_students, 0) * 100,
        1
    ) AS fill_rate_percent

FROM courses c

LEFT JOIN enrollments e
    ON c.course_id = e.course_id
    AND e.status = 'Active'

GROUP BY
    c.course_id,
    c.course_code,
    c.course_name,
    c.max_students

ORDER BY fill_rate_percent DESC NULLS LAST;


-- =====================================================
-- 0.2 (B) GPA CHECK
-- =====================================================

WITH calculated_gpas AS (
    SELECT
        student_id,
        ROUND(LEAST(AVG(score) / 25, 4), 2) AS calculated_gpa
    FROM enrollments
    WHERE score IS NOT NULL
    GROUP BY student_id
)

SELECT
    s.student_id,
    s.first_name,
    s.last_name,
    s.gpa AS stored_gpa,
    g.calculated_gpa,
    ROUND(ABS(s.gpa - g.calculated_gpa), 2) AS difference

FROM students s

JOIN calculated_gpas g
    ON s.student_id = g.student_id

WHERE s.gpa IS NOT NULL
  AND ABS(s.gpa - g.calculated_gpa) > 0.5

ORDER BY difference DESC;


-- =====================================================
-- 0.2 (C) STUDENTS WAITING FOR GRADES
-- =====================================================

SELECT
    s.student_id,
    s.first_name,
    s.last_name,

    (
        SELECT COUNT(*)
        FROM enrollments e
        WHERE e.student_id = s.student_id
          AND e.score IS NULL
    ) AS ungraded_courses

FROM students s

WHERE EXISTS (
    SELECT 1
    FROM enrollments e
    WHERE e.student_id = s.student_id
      AND e.score IS NULL
)

ORDER BY ungraded_courses DESC;

