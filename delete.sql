-- Students are never deleted once they have academic records: instructors
-- must still find former students' records years later.
-- Archive the student instead (DELETE FROM Students is blocked by
-- trigger trg_students_keep_records with ORA-20101).
UPDATE Students
SET enrollment_status = 'Inactive'
WHERE student_id = 5;
-- Remove a course record only if no student ever took it
-- (grades and enrollments are permanent records)
DELETE FROM Courses c
WHERE c.course_id = 5
AND NOT EXISTS (SELECT 1 FROM Enrollments e WHERE e.course_id = c.course_id)
AND NOT EXISTS (SELECT 1 FROM Grades g WHERE g.course_id = c.course_id);
-- Delete an enrollment record
DELETE FROM Enrollments
WHERE enrollment_id = 3;
-- Delete a grade record
DELETE FROM Grades
WHERE grade_id = 4;
-- Remove a course-instructor relationship
DELETE FROM Courses_Instructors
WHERE course_instructor_id = 2;
-- Remove a department
DELETE FROM Department
WHERE department_id = 5;
