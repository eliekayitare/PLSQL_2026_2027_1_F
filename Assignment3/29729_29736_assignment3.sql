SET SERVEROUTPUT ON;

-- =========================================================================
-- SECTION A: Recap of Previous Chapters
-- =========================================================================

-- ==========================================
-- TASK A1: SQL Query with Ranking
-- Student: Elissa & Marvin ID: 29729 & 29736
-- ==========================================
SELECT s.first_name || ' ' || s.last_name AS full_name,
       COUNT(e.score) AS graded_courses,
       ROUND(AVG(e.score), 1) AS avg_score,
       MAX(e.score) AS highest_score,
       RANK() OVER (ORDER BY AVG(e.score) DESC) AS rnk
FROM students s 
JOIN enrollments e ON s.student_id = e.student_id
WHERE e.score IS NOT NULL
GROUP BY s.student_id, s.first_name, s.last_name
HAVING AVG(e.score) >= 85
ORDER BY rnk;
