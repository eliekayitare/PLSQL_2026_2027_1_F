
-- Phase 3: Audit, Cascade and Statement-Level Triggers
-- Purpose: Record every INSERT, UPDATE and DELETE on ENROLLMENTS
-- R7
-- ========================================================





-- trg_students_status_cascade
--Purpose: When a student becomes inactive, automatically drop their active enrollments.
-- R8
-- ======================================




-- Trigger: trg_enrollments_capacity
-- Purpose: Stop a course from having more active enrollments than its maximum capacity.
-- R4
-- ======================================





-- Trigger: trg_enrollments_maintenance
-- Purpose: Prevent changes to enrollments when maintenance mode is ON
--  R10
-- ======================================



-------Maintenance mode ON--------------


-------Maintenance mode OFF--------------

