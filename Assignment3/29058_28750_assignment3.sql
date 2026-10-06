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