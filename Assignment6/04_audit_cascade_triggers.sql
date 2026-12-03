-- ===========================================================
-- Author : HABYARIMANA NSHUTI Remy | ID: 20252SEN075
-- Course : INSY 8311 - Database Development with PL/SQL
-- Project: Assignment 6 - Guarding the Registrar Data (Triggers)
-- ===========================================================

-- PHASE 3: AUDIT, CASCADE AND STATEMENT-LEVEL TRIGGERS

-- TRIGGER: trg_enrollments_audit | Table: ENROLLMENTS
-- Timing: AFTER | Level: ROW | Events: INSERT OR UPDATE OR DELETE | Rules: R7
-- Author: HABYARIMANA NSHUTI Remy | ID: 20252SEN075
CREATE OR REPLACE TRIGGER trg_enrollments_audit
AFTER INSERT OR UPDATE OR DELETE ON enrollments FOR EACH ROW
BEGIN
  IF INSERTING THEN
    INSERT INTO enrollment_audit(audit_id,enrollment_id,student_id,course_id,action,
      old_status,new_status,old_score,new_score,old_grade,new_grade,changed_by,changed_at)
    VALUES(enrollment_audit_seq.NEXTVAL,:NEW.enrollment_id,:NEW.student_id,:NEW.course_id,'I',
      NULL,:NEW.status,NULL,:NEW.score,NULL,:NEW.grade,USER,SYSTIMESTAMP);
  ELSIF UPDATING THEN
    INSERT INTO enrollment_audit(audit_id,enrollment_id,student_id,course_id,action,
      old_status,new_status,old_score,new_score,old_grade,new_grade,changed_by,changed_at)
    VALUES(enrollment_audit_seq.NEXTVAL,:NEW.enrollment_id,:NEW.student_id,:NEW.course_id,'U',
      :OLD.status,:NEW.status,:OLD.score,:NEW.score,:OLD.grade,:NEW.grade,USER,SYSTIMESTAMP);
  ELSIF DELETING THEN
    INSERT INTO enrollment_audit(audit_id,enrollment_id,student_id,course_id,action,
      old_status,new_status,old_score,new_score,old_grade,new_grade,changed_by,changed_at)
    VALUES(enrollment_audit_seq.NEXTVAL,:OLD.enrollment_id,:OLD.student_id,:OLD.course_id,'D',
      :OLD.status,NULL,:OLD.score,NULL,:OLD.grade,NULL,USER,SYSTIMESTAMP);
  END IF;
END;
/

-- TRIGGER: trg_students_status_cascade | Table: STUDENTS
-- Timing: AFTER | Level: ROW | Events: UPDATE OF status | Rules: R8
-- Author: HABYARIMANA NSHUTI Remy | ID: 20252SEN075
CREATE OR REPLACE TRIGGER trg_students_status_cascade
AFTER UPDATE OF status ON students FOR EACH ROW
WHEN (OLD.status='Active' AND NEW.status<>'Active')
BEGIN
  UPDATE enrollments SET status='Dropped'
   WHERE student_id=:NEW.student_id AND status='Active';
  DBMS_OUTPUT.PUT_LINE(SQL%ROWCOUNT||' enrollment(s) set to Dropped');
END;
/

-- TRIGGER: trg_enrollments_capacity | Table: ENROLLMENTS
-- Timing: AFTER | Level: STATEMENT | Events: INSERT OR UPDATE OF status | Rules: R4
-- Author: HABYARIMANA NSHUTI Remy | ID: 20252SEN075
CREATE OR REPLACE TRIGGER trg_enrollments_capacity
AFTER INSERT OR UPDATE OF status ON enrollments
DECLARE l_code courses.course_code%TYPE; l_count NUMBER; l_max courses.max_students%TYPE;
BEGIN
  -- Statement-level avoids ORA-04091: a row trigger cannot query its mutating table.
  BEGIN
    SELECT course_code,active_count,max_students INTO l_code,l_count,l_max
    FROM (
      SELECT c.course_code,COUNT(e.enrollment_id) active_count,c.max_students
      FROM courses c JOIN enrollments e ON e.course_id=c.course_id
      WHERE e.status='Active'
      GROUP BY c.course_id,c.course_code,c.max_students
      HAVING COUNT(e.enrollment_id)>c.max_students
      ORDER BY c.course_code
    ) WHERE ROWNUM=1;
    trg_support_pkg.raise_error(trg_support_pkg.c_err_course_full,
      l_code||' has '||l_count||' active enrollments; capacity '||l_max);
  EXCEPTION WHEN NO_DATA_FOUND THEN NULL;
  END;
END;
/

-- TRIGGER: trg_enrollments_maintenance | Table: ENROLLMENTS
-- Timing: BEFORE | Level: STATEMENT | Events: INSERT OR UPDATE OR DELETE | Rules: R10
-- Author: HABYARIMANA NSHUTI Remy | ID: 20252SEN075
CREATE OR REPLACE TRIGGER trg_enrollments_maintenance
BEFORE INSERT OR UPDATE OR DELETE ON enrollments
BEGIN
  -- Statement-level blocks the entire DML statement before rows are processed.
  IF trg_support_pkg.is_maintenance_mode THEN
    trg_support_pkg.raise_error(trg_support_pkg.c_err_maintenance_mode,'ENROLLMENTS locked');
  END IF;
END;
/
