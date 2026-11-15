-- ===========================================
-- Phase 0: Setup and SQL Baseline
-- Author : HABYARIMANA NSHUTI Remy 
--ID: 20252SEN075
-- ===========================================
--0.1.

CREATE TABLE REGISTRAR_LOG (
    log_id      NUMBER PRIMARY KEY,
    action      VARCHAR2(30) NOT NULL,
    student_id  NUMBER,
    course_id   NUMBER,
    details     VARCHAR2(400),
    logged_by   VARCHAR2(30) DEFAULT USER,
    logged_at   DATE DEFAULT SYSDATE,

    CONSTRAINT chk_registrar_action
    CHECK (action IN (
        'ENROLL',
        'ENROLL_REJECTED',
        'SCORE',
        'SCORE_REJECTED',
        'GPA_UPDATE'
    ))
);
--create sequence registrar_log_seqence
CREATE SEQUENCE registrar_log_seqence
START WITH 1
INCREMENT BY 1;

--0.2
-- ===========================================
-- Phase 0: Setup and SQL Baseline
-- Author : HABYARIMANA NSHUTI Remy | ID: 20252SEN075
-- ===========================================
--o.2
SELECT
    c.course_code,
    c.course_name,
    c.max_students,
    COUNT(CASE
        WHEN e.status = 'Active' THEN 1
    END) AS active_enrollments,

    c.max_students - COUNT(CASE
        WHEN e.status = 'Active' THEN 1
    END) AS seats_left,

    ROUND(
        COUNT(CASE
            WHEN e.status = 'Active' THEN 1
        END) * 100 / NULLIF(c.max_students, 0),
        1
    ) AS fill_rate

FROM courses c
LEFT JOIN enrollments e
    ON c.course_id = e.course_id

GROUP BY
    c.course_id,
    c.course_code,
    c.course_name,
    c.max_students

ORDER BY fill_rate DESC NULLS LAST;
--CHECK GPA
SELECT
    s.student_id,
    s.gpa AS stored_gpa,

    LEAST(
        4.00,
        ROUND(
            (SELECT AVG(e.score)
             FROM enrollments e
             WHERE e.student_id = s.student_id
               AND e.score IS NOT NULL) / 25,
            2
        )
    ) AS calculated_gpa

FROM students s

WHERE
    (SELECT COUNT(*)
     FROM enrollments e
     WHERE e.student_id = s.student_id
       AND e.score IS NOT NULL) > 0

AND ABS(
    s.gpa -
    LEAST(
        4.00,
        ROUND(
            (SELECT AVG(e.score)
             FROM enrollments e
             WHERE e.student_id = s.student_id
               AND e.score IS NOT NULL) / 25,
            2
        )
    )
) > 0.5;

--Waiting for grades
SELECT
    s.student_id,

    (SELECT COUNT(*)
     FROM enrollments e
     WHERE e.student_id = s.student_id
       AND e.score IS NULL) AS ungraded_courses

FROM students s

    WHERE EXISTS (
    SELECT 1
    FROM enrollments e
    WHERE e.student_id = s.student_id
      AND e.score IS NULL
);