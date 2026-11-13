

-- phase 0.1: registrar_log table and sequence
create table registrar_log(
    log_id number constraint registrar_log_pk primary key,
    action varchar2(30) constraint registrar_log_action not null,
    student_id number, course_id number,
    details varchar2(400),logged_by varchar2(30) default user,
    logged_at date default sysdate,
    constraint registrar_log_ck
        check(action in ('ENROLL','ENROLL_REJECTED','SCORE','SCORE_REJECTED','GPA_UPDATE'))
);
create sequence registrar_log_seq start with 1 increment by 1;


-- phase 0.2: capacity overview
select courses.course_code, courses.course_name, courses.max_students,
    count(enrollments.enrollment_id) as active_enrollments, courses.max_students - count(enrollments.enrollment_id) as seats_left,
    round(count(enrollments.enrollment_id) * 100 / courses.max_students, 1) as fill_rate
    from courses
    left join enrollments on enrollments.course_id = courses.course_id and enrollments.status = 'Active'
    group by courses.course_id,courses.course_code,courses.course_name, courses.max_students order by fill_rate desc,courses.course_code;


    -- phase 0.3: gpa check

select students.first_name || ' ' || students.last_name as full_name, students.gpa ,least(round(avg(enrollments.score)/25,2),4) as r7_gpa,
        abs(students.gpa - least(round(avg(enrollments.score)/25,2),4)) as difference
        from students join enrollments on enrollments.student_id = students.student_id
        group by students.first_name, students.last_name,students.gpa
        having abs(students.gpa - least(round(avg(enrollments.score)/25,2),4)) > 0.5;

    ----phase 0.4: waiting for grades

select first_name || ' ' || last_name as stu_names,(select count(*)  from enrollments where score is null and enrollments.student_id = students.student_id) as number_ungraded_courses  from students
    where exists (select 1 from enrollments where enrollments.student_id = students.student_id and enrollments.score is null);
