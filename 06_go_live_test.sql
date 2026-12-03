
-- =================================================
-- PHASE 5: Go-Live Test and Trigger Management
-- =================================================

-- Go-Live test (06_go_live_test.sql)
-- =================================================
set serveroutput on;

------------G1:Correct all existing grades-----------------
update enrollments
set score = score
where score is not null;

------------G2:Insert a student with incorrect formatting-------------
insert into students (
    student_id,
    first_name,
    last_name,
    email
)
values (
    2001,
    '   jane ',
    ' DOE',
    'Jane.Doe@Email.com'
);

------------G3:Insert a student with an invalid email-------------
begin
    insert into students (
        student_id,
        first_name,
        last_name,
        email
    )
    values (
        2002,
        'jane',
        'doe',
        'jane.doe-at-email'
    );

exception
    when others then
        if sqlcode = trg_support_pkg.c_err_invalid_student then
            dbms_output.put_line('PASS');
        else
            dbms_output.put_line('FAIL: ' || sqlerrm);
        end if;
end;
/
------------G4:Give a student an invalid status-------------
begin
    update students
    set status = 'Expelled'
    where student_id = 1001;

exception
    when others then
        if sqlcode = trg_support_pkg.c_err_invalid_student then
            dbms_output.put_line('PASS');
        else
            dbms_output.put_line('FAIL: ' || sqlerrm);
        end if;
end;
/
------------G5:Insert an enrollment without date or status--------------
insert into enrollments (
    enrollment_id,
    student_id,
    course_id
)
values (
    2001,
    1010,
    103
);

------------G6:Enroll a student with a low GPA in a 500-level course----------------
begin
    insert into enrollments (
        enrollment_id,
        student_id,
        course_id
    )
    values (
        2002,
        1016,
        110
    );

exception
    when others then
        if sqlcode = trg_support_pkg.c_err_gpa_too_low then
            dbms_output.put_line('PASS');
        else
            dbms_output.put_line('FAIL: ' || sqlerrm);
        end if;
end;
/

------------G7:Change student 1049 to Suspended---------------
update students
set status = 'Suspended'
where student_id = 1049;

------------G8:Try enrolling an inactive student-------------
begin

    insert into enrollments (
        enrollment_id,
        student_id,
        course_id
    )
    values (
        2003,
        1049,
        105
    );

exception
    when others then
        if sqlcode = trg_support_pkg.c_err_student_not_active then
            dbms_output.put_line('PASS');
        else
            dbms_output.put_line('FAIL: ' || sqlerrm);
        end if;

end;
/

------------G9:Reduce course 115 capacity to 3---------------
update courses
set max_students = 3
where course_id = 115;

------------G10:Try adding another student to course 115----------------
begin
    insert into enrollments (
        enrollment_id,
        student_id,
        course_id
    )
    values (
        2004,
        1020,
        115
    );

exception
    when others then
        if sqlcode = trg_support_pkg.c_err_course_full then
            dbms_output.put_line('PASS');
        else
            dbms_output.put_line('FAIL: ' || sqlerrm);
        end if;
end;
/

------------G11:Reduce course capacity below active enrollments--------------
begin

    update courses
    set max_students = 2
    where course_id = 115;

exception
    when others then
        if sqlcode = trg_support_pkg.c_err_capacity_too_low then
            dbms_output.put_line('PASS');
        else
            dbms_output.put_line('FAIL: ' || sqlerrm);
        end if;

end;
/

------------G12:Enter a score of 87.3-------------
update enrollments
set score = 87.3
where enrollment_id = (
    select max(enrollment_id)
    from enrollments
    where student_id = 1010
    and course_id = 103
);
------------G13:Enter an invalid score------------
begin

    update enrollments
    set score = 105
    where enrollment_id = 5;

exception
    when others then
        if sqlcode = trg_support_pkg.c_err_invalid_score then
            dbms_output.put_line('PASS');
        else
            dbms_output.put_line('FAIL: ' || sqlerrm);
        end if;

end;
/

------------G14:Try changing a grade directly------------
begin

    update enrollments
    set grade = 'A'
    where enrollment_id = 5;

exception
    when others then
        if sqlcode = trg_support_pkg.c_err_grade_change then
            dbms_output.put_line('PASS');
        else
            dbms_output.put_line('FAIL: ' || sqlerrm);
        end if;

end;
/

------------G15:Try deleting a course with enrollments---------------
begin

    delete from courses
    where course_id = 101;

exception
    when others then
        if sqlcode = trg_support_pkg.c_err_course_in_use then
            dbms_output.put_line('PASS');
        else
            dbms_output.put_line('FAIL: ' || sqlerrm);
        end if;

end;
/
------------G16:Test maintenance mode--------------
begin

    trg_support_pkg.set_maintenance_mode(true);

    begin

        delete from enrollments
        where enrollment_id = 75;

    exception
        when others then
            if sqlcode = trg_support_pkg.c_err_maintenance_mode then
                dbms_output.put_line('PASS');
            else
                dbms_output.put_line('FAIL: ' || sqlerrm);
            end if;

    end;

    trg_support_pkg.set_maintenance_mode(false);

end;
/

------------G17:Count audit records---------------
select
    action,
    count(*) as total
from enrollment_audit
group by action
order by action;

-------------G18:Rollback and verify original data--------------
rollback;

----------CHECKING-----------
select count(*) as total_enrollments
from enrollments;

select count(*) as total_students
from students;

select max_students
from courses
where course_id = 115;

select count(*) as total_audit_rows
from enrollment_audit;