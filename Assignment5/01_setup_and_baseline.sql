SELECT table_name
FROM user_tables
WHERE table_name = 'REGISTRAR_LOG';

SELECT sequence_name
FROM user_sequences
WHERE sequence_name = 'REGISTRAR_LOG_SEQ';

-- Phase 0.2 – Query 1: Tuition Baseline
SELECT
    s.student_id,
    s.first_name || ' ' || s.last_name AS full_name,
    COUNT(e.enrollment_id) AS active_enrollments,
    NVL(SUM(c.credits), 0) AS total_credits,
    NVL(SUM(c.credits), 0) * 150000 AS tuition
FROM students s
LEFT JOIN enrollments e
    ON s.student_id = e.student_id
    AND e.status = 'Active'
LEFT JOIN courses c
    ON e.course_id = c.course_id
WHERE s.student_id BETWEEN 1001 AND 1010
GROUP BY
    s.student_id,
    s.first_name,
    s.last_name
ORDER BY s.student_id;

--Phase 0.2 – Query 2: Grade Distribution
SELECT
    c.course_code,

    COUNT(CASE
        WHEN e.score >= 90 THEN 1
    END) AS grade_A,

    COUNT(CASE
        WHEN e.score >= 80 AND e.score < 90 THEN 1
    END) AS grade_B,

    COUNT(CASE
        WHEN e.score >= 70 AND e.score < 80 THEN 1
    END) AS grade_C,

    COUNT(CASE
        WHEN e.score >= 60 AND e.score < 70 THEN 1
    END) AS grade_D,

    COUNT(CASE
        WHEN e.score < 60 THEN 1
    END) AS grade_F,

    COUNT(CASE
        WHEN e.score IS NULL THEN 1
    END) AS ungraded

FROM courses c
LEFT JOIN enrollments e
    ON c.course_id = e.course_id

WHERE c.department = 'Computer Science'

GROUP BY c.course_id, c.course_code

ORDER BY c.course_code;

--Query 3 – Current Objects
SELECT
    object_name,
    object_type,
    status
FROM user_objects
WHERE object_type IN ('FUNCTION', 'PROCEDURE')
ORDER BY object_type, object_name;



