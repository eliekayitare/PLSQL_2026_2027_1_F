-- ===========================================
-- Section A: Recap of Previous Chapters
-- Student 1: Elysee HIRWA | ID: 29058
-- Student 2: Mark RWABUNEZA | ID: 28750
-- =========================================== 

-- A1
select
    s.first_name || ' ' || s.last_name as full_name,
    count(e.score) as graded_courses,
    round(avg(e.score), 1) as average_score,
    max(e.score) as highest_score,
    rank() over (order by round(avg(e.score), 1) desc) as student_rank
from students s
join enrollments e on s.student_id = e.student_id
where e.score is not null
group by
    s.student_id,
    s.first_name,
    s.last_name
having avg(e.score) >= 85
order by student_rank asc;


-- A2
declare
    v_course_code courses.course_code%type;
    v_credits courses.credits%type;
    v_number_of_students number;
    v_max_students courses.max_students%type;
    v_fill_rate number;
    v_demand_label varchar2(20);
    v_low_demand number := 0;
    v_moderate_demand number := 0;
    v_high_demand number := 0;
begin
    for id in 101..115 loop
        select
            course_code,
            credits,
            max_students
        into
            v_course_code,
            v_credits,
            v_max_students
        from courses
        where course_id = id;

        select count(*)
        into v_number_of_students
        from enrollments
        where course_id = id;

        v_fill_rate := (v_number_of_students / v_max_students) * 100;

        case
            when v_fill_rate <20 then
                v_demand_label := 'Low Demand';
            when v_fill_rate >= 20 and v_fill_rate < 50 then
                v_demand_label := 'Moderate Demand';
            when v_fill_rate >= 50 then
                v_demand_label := 'High Demand';
        end case;

        if v_demand_label = 'Low Demand' then
            v_low_demand := v_low_demand + 1;
        elsif v_demand_label = 'Moderate Demand' then
            v_moderate_demand := v_moderate_demand + 1;
        elsif v_demand_label = 'High Demand' then
            v_high_demand := v_high_demand + 1;
        end if;

        dbms_output.put_line('Course: ' || rpad(v_course_code, 10) || 
         ' | Credits: ' || v_credits || 
         ' | Enrolled: ' || lpad(v_number_of_students, 2) || '/' || v_max_students || 
         ' | Fill Rate: ' || lpad(to_char(v_fill_rate, 'FM990.0'), 5) || '%' || 
         ' | Demand: ' || v_demand_label);
    end loop;
        dbms_output.put_line('----------------------------------------------------');
        dbms_output.put_line('Low Demand Courses (<20%):       ' || v_low_demand);
        dbms_output.put_line('Moderate Demand Courses (20-49%): ' || v_moderate_demand);
        dbms_output.put_line('High Demand Courses (>=50%):     ' || v_high_demand);
end;
/


-- ===========================================
-- Section C:  Explicit Cursors and Cursor Attributes
-- Student 1: Elysee HIRWA | ID: 29058
-- Student 2: Mark RWABUNEZA | ID: 28750
-- =========================================== 

-- C1
declare
    cursor v_cursor is
        select
            student_id,
            first_name || ' ' || last_name as full_name,
            email,
            gpa
        from students
        where enrollment_date = date '2024-09-01'
        order by gpa desc;
    
    v_rec v_cursor%rowtype;
    v_total_students number:= 0;
    v_avg_gpa number:= 0;
begin
    open v_cursor;
    loop
        fetch v_cursor into v_rec;
        exit when v_cursor%notfound;
        v_total_students := v_total_students + 1;
        v_avg_gpa := v_avg_gpa + v_rec.gpa;
        dbms_output.put_line(v_total_students || '. ' || v_rec.full_name || ' (' || v_rec.student_id || ') | ' || 
                             v_rec.email || ' | GPA ' || to_char(v_rec.gpa, 'FM990.00'));
    end loop;
    close v_cursor;
    if v_total_students > 0 then
        v_avg_gpa := v_avg_gpa / v_total_students;
        dbms_output.put_line('----------------------------------------------------');
        dbms_output.put_line('Total Students in Cohort: ' || v_total_students);
        dbms_output.put_line('Cohort Average GPA:       ' || to_char(v_avg_gpa, 'FM990.00'));
    end if;
end;
/


-- C2
declare
    cursor v_cursor is
        select *
        from employees
        order by salary desc;
    v_rec v_cursor%rowtype;
begin
    if v_cursor%isopen then
        dbms_output.put_line('Cursor is OPEN');
    else
        dbms_output.put_line('Cursor is CLOSED');
    end if;

    open v_cursor;

    if v_cursor%isopen then
        dbms_output.put_line('Cursor is OPEN');
    else
        dbms_output.put_line('Cursor is CLOSED');
    end if;

    loop
        fetch v_cursor into v_rec;
        exit when v_cursor%notfound;
        if v_cursor%rowcount <= 5 then
            dbms_output.put_line('Highest Paid Employee: ' || v_rec.first_name || ' ' || v_rec.last_name || 
                                 ' | Salary: ' || to_char(v_rec.salary, 'FM$999,999.00'));
        end if;
    end loop;
    dbms_output.put_line('Row Count: ' || v_cursor%rowcount);
    close v_cursor;

    if v_cursor%isopen then
        dbms_output.put_line('Cursor is OPEN');
    else
        dbms_output.put_line('Cursor is CLOSED');
    end if;
end;
/