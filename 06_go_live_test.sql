
-- =================================================
-- PHASE 5: Go-Live Test and Trigger Management
-- =================================================

-- Go-Live test (06_go_live_test.sql)
-- ============================================
SET SERVEROUTPUT ON;

------------Correct all existing grades-----------------


------------Insert a student with incorrect formatting-------------


------------Insert a student with an invalid email-------------


------------Give a student an invalid status-------------



------------Insert an enrollment without date or status--------------


------------Enroll a student with a low GPA in a 500-level course----------------


------------Change student 1049 to Suspended---------------


------------Try enrolling an inactive student-------------


------------Reduce course 115 capacity to 3---------------


------------Try adding another student to course 115----------------


------------Reduce course capacity below active enrollments--------------


------------Enter a score of 87.3-------------


------------Enter an invalid score------------


------------Try changing a grade directly------------


------------Try deleting a course with enrollments---------------


-------------Test maintenance mode--------------


-------------Count audit records---------------


-------------Rollback and verify original data--------------


----------CHECKING-----------
