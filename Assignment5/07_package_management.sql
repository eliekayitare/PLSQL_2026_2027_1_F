-- =====================================================================
-- 07_package_management.sql  --  PHASE 5.2: package management (DBA)
-- Run order: last. Safe to run more than once.
-- Author  : Benjamin Mpano | ID: 20251SEN283
-- =====================================================================

set serveroutput on;

-- ===========================================
-- STEP 1: the four packages (spec and body), status and source lines
-- Author  : Benjamin Mpano | ID: 20251SEN283
-- ===========================================
select o.object_name,
       o.object_type,
       o.status,
       (select count(*)
        from   user_source s
        where  s.name = o.object_name
        and    s.type = o.object_type)  as source_lines
from user_objects o
where o.object_name in ('REG_CONSTANTS_PKG', 'REG_UTIL_PKG',
                        'REGISTRAR_PKG', 'REPORT_PKG')
order by o.object_name, o.object_type;

-- ===========================================
-- STEP 2: which objects depend on reg_constants_pkg and reg_util_pkg
-- (TYPE shows whether the spec or only the body uses them)
-- ===========================================
select referenced_name as used_package,
       name            as used_by,
       type            as used_by_type
from user_dependencies
where referenced_name in ('REG_CONSTANTS_PKG', 'REG_UTIL_PKG')
order by referenced_name, name, type;

-- ===========================================
-- STEP 3: recompile only the body of registrar_pkg and show it is
-- still VALID (the spec, and so its callers, are not touched)
-- ===========================================
select object_type, status, to_char(last_ddl_time, 'YYYY-MM-DD HH24:MI:SS') as last_ddl_time
from user_objects
where object_name = 'REGISTRAR_PKG'
order by object_type;

alter package registrar_pkg compile body;

select object_type, status, to_char(last_ddl_time, 'YYYY-MM-DD HH24:MI:SS') as last_ddl_time
from user_objects
where object_name = 'REGISTRAR_PKG'
order by object_type;

-- ===========================================
-- STEP 4: retire the old standalone Assignment 4 objects
-- ===========================================

-- 4a. Who still uses them? Only the old objects themselves may appear
--     (they call each other); no package may be in this list.
select name            as used_by,
       type            as used_by_type,
       referenced_name as old_object
from user_dependencies
where referenced_name in ('FN_CAN_ENROLL', 'FN_LETTER_GRADE', 'FN_SEATS_LEFT',
                          'FN_STUDENT_AVERAGE', 'FN_STUDENT_NAME',
                          'PR_COURSE_REPORT', 'PR_ENROLL_STUDENT', 'PR_LOG_ACTION',
                          'PR_RECALCULATE_ALL_GPAS', 'PR_RECALCULATE_GPA',
                          'PR_RECORD_SCORE', 'PR_ROUND_SCORE')
order by referenced_name, name;

-- 4b. Proof: the number of packages that use them must be 0
select count(*) as packages_using_old_objects
from user_dependencies
where referenced_name in ('FN_CAN_ENROLL', 'FN_LETTER_GRADE', 'FN_SEATS_LEFT',
                          'FN_STUDENT_AVERAGE', 'FN_STUDENT_NAME',
                          'PR_COURSE_REPORT', 'PR_ENROLL_STUDENT', 'PR_LOG_ACTION',
                          'PR_RECALCULATE_ALL_GPAS', 'PR_RECALCULATE_GPA',
                          'PR_RECORD_SCORE', 'PR_ROUND_SCORE')
and type in ('PACKAGE', 'PACKAGE BODY');

-- 4c. DROP them. A loop over USER_OBJECTS drops only what exists, so
--     the script also runs without error on a fresh database.
--     Class exercises (FUNC_*, PROC_*, SIMPLE_CALC...) are not part of
--     the Registrar Module and are left alone.
begin
    for r in (select object_name, object_type
              from   user_objects
              where  object_type in ('FUNCTION', 'PROCEDURE')
              and    object_name in ('FN_CAN_ENROLL', 'FN_LETTER_GRADE', 'FN_SEATS_LEFT',
                                     'FN_STUDENT_AVERAGE', 'FN_STUDENT_NAME',
                                     'PR_COURSE_REPORT', 'PR_ENROLL_STUDENT', 'PR_LOG_ACTION',
                                     'PR_RECALCULATE_ALL_GPAS', 'PR_RECALCULATE_GPA',
                                     'PR_RECORD_SCORE', 'PR_ROUND_SCORE')
              order  by object_type, object_name)
    loop
        execute immediate 'drop ' || r.object_type || ' ' || r.object_name;
        dbms_output.put_line('Dropped ' || lower(r.object_type) || ' ' || r.object_name);
    end loop;
end;
/

-- 4d. USER_OBJECTS again: the module is now the four packages only
select object_name, object_type, status
from user_objects
where object_type in ('FUNCTION', 'PROCEDURE', 'PACKAGE', 'PACKAGE BODY')
order by object_type, object_name;

-- 4e. The packages still work after the cleanup
select reg_util_pkg.letter_grade(87.5)         as grade,
       reg_util_pkg.seats_left('CS202')         as seats_cs202,
       report_pkg.tuition_for_student(1001)     as tuition_1001
from dual;