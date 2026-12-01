set serveroutput on;

select o.object_name, o.object_type, o.status, count(s.line) as source_lines
from user_objects o
left join user_source s on s.name = o.object_name and s.type = o.object_type
where o.object_name in ('REG_CONSTANTS_PKG', 'REG_UTIL_PKG', 'REGISTRAR_PKG', 'REPORT_PKG')
  and o.object_type in ('PACKAGE', 'PACKAGE BODY')
group by o.object_name, o.object_type, o.status
order by o.object_name, o.object_type;

select name, type, referenced_name, referenced_type
from user_dependencies
where name in ('REG_UTIL_PKG', 'REGISTRAR_PKG', 'REPORT_PKG')
  and referenced_name in ('REG_CONSTANTS_PKG', 'REG_UTIL_PKG')
order by name, referenced_name;

alter package registrar_pkg compile body;

select object_name, object_type, status from user_objects
where object_name = 'REGISTRAR_PKG'
order by object_type;

select name, type, referenced_name, referenced_type
from user_dependencies
where referenced_name in (
    'FN_LETTER_GRADE', 'FN_STUDENT_NAME', 'FN_SEATS_LEFT',
    'FN_STUDENT_AVERAGE', 'FN_CAN_ENROLL', 'PR_LOG_ACTION',
    'PR_ROUND_SCORE', 'PR_ENROLL_STUDENT', 'PR_RECORD_SCORE',
    'PR_RECALCULATE_GPA', 'PR_RECALCULATE_ALL_GPAS', 'PR_COURSE_REPORT'
)
order by referenced_name, name;

-- Run the drop block only after confirming no package depends on old objects.
-- This removes the old standalone routines, not the new packages.
declare
    v_dependencies number;
begin
    select count(*) into v_dependencies
    from user_dependencies
    where type in ('PACKAGE', 'PACKAGE BODY')
      and referenced_name in (
          'FN_LETTER_GRADE', 'FN_STUDENT_NAME', 'FN_SEATS_LEFT',
          'FN_STUDENT_AVERAGE', 'FN_CAN_ENROLL', 'PR_LOG_ACTION',
          'PR_ROUND_SCORE', 'PR_ENROLL_STUDENT', 'PR_RECORD_SCORE',
          'PR_RECALCULATE_GPA', 'PR_RECALCULATE_ALL_GPAS', 'PR_COURSE_REPORT'
      );
    if v_dependencies > 0 then
        raise_application_error(-20001, 'Old routines are still used by packages');
    end if;
    for r in (
        select object_name, object_type from user_objects
        where (object_name in ('FN_LETTER_GRADE', 'FN_STUDENT_NAME', 'FN_SEATS_LEFT',
                               'FN_STUDENT_AVERAGE', 'FN_CAN_ENROLL') and object_type = 'FUNCTION')
           or (object_name in ('PR_LOG_ACTION', 'PR_ROUND_SCORE', 'PR_ENROLL_STUDENT',
                               'PR_RECORD_SCORE', 'PR_RECALCULATE_GPA',
                               'PR_RECALCULATE_ALL_GPAS', 'PR_COURSE_REPORT') and object_type = 'PROCEDURE')
    ) loop
        execute immediate 'drop ' || r.object_type || ' ' || r.object_name;
        dbms_output.put_line('Dropped: ' || r.object_name);
    end loop;
end;
/

select object_name, object_type, status
from user_objects
where object_type in ('FUNCTION', 'PROCEDURE', 'PACKAGE', 'PACKAGE BODY')
order by object_type, object_name;
