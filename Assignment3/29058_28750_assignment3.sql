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


-- ===========================================
-- Section E:  Cursor Variables
-- Student 1: Elysee HIRWA | ID: 29058
-- Student 2: Mark RWABUNEZA | ID: 28750
-- =========================================== 


-- E1
declare
    type ref_cursor is record (
        student_id students.student_id%type,
        full_name varchar2(100),
        gpa students.gpa%type,
        enrollment_date students.enrollment_date%type
    );
    v_cursor sys_refcursor;
    v_record ref_cursor;
    v_report varchar2(30):= 'HONOURS';
begin
    if v_report = 'HONOURS' then
        open v_cursor for
            select
                student_id,
                first_name || ' ' || last_name as full_name,
                gpa,
                enrollment_date
            from students
            where gpa >= 3.7
            order by gpa desc;
    elsif v_report = 'PROBATION' then
        open v_cursor for
            select
                student_id,
                first_name || ' ' || last_name as full_name,
                gpa,
                enrollment_date
            from students
            where gpa < 3.0
            order by gpa asc;
    elsif v_report = 'NEW_INTAKE' then
        open v_cursor for
            select
                student_id,
                first_name || ' ' || last_name as full_name,
                gpa,
                enrollment_date
            from students
            where enrollment_date >= date '2024-09-01'
            order by enrollment_date desc;
    else
        dbms_output.put_line('Unknown report type.');
    end if;

    if v_cursor%isopen then
        dbms_output.put_line('======================================================================');
        dbms_output.put_line('REPORT: ' || v_report);
        dbms_output.put_line('======================================================================');
        loop
            fetch v_cursor into v_record;
            exit when v_cursor%notfound;
            dbms_output.put_line(v_record.student_id || ' | ' || v_record.full_name || 
                                 ' | GPA: ' || to_char(v_record.gpa, 'FM990.00') || 
                                 ' | Enrollment Date: ' || to_char(v_record.enrollment_date, 'YYYY-MM-DD'));
        end loop;
        dbms_output.put_line('----------------------------------------------------------------------');
        dbms_output.put_line('Total Rows Processed (%ROWCOUNT): ' || v_cursor%rowcount);
        close v_cursor;
    end if;
end;
/


-- ===========================================
-- Section G:  Combined challenge
-- Student 1: Elysee HIRWA | ID: 29058
-- Student 2: Mark RWABUNEZA | ID: 28750
-- =========================================== 

-- G1
declare
    -- Outer explicit cursor over Computer Science courses
    cursor c_cs_courses is
        select course_id, course_code, course_name, instructor, max_students
        from courses
        where department = 'Computer Science'
        order by course_code asc;

    -- Inner parameterized cursor
    cursor c_enrollments (p_course_id courses.course_id%type) is
        select s.first_name || ' ' || s.last_name as student_name, e.score
        from enrollments e, students s
        where e.student_id = s.student_id
          and e.course_id = p_course_id;

    v_course c_cs_courses%rowtype;

    type t_student_score is record (
        student_name varchar2(100),
        score number
    );
    type t_student_list is table of t_student_score index by pls_integer;
    v_students t_student_list;

    -- Per-course counters
    v_total_enrolled number;
    v_graded_count number;
    v_sum_score number;
    v_min_score number;
    v_max_score number;
    v_avg_score number;
    v_perf_label varchar2(30);

    -- global department counts
    v_courses_processed number := 0;
    v_highest_avg_score number := -1;
    v_top_course_code courses.course_code%type;
    v_top_course_name courses.course_name%type;
    v_total_below_avg number := 0;
begin
    dbms_output.put_line('================================================================================');
    dbms_output.put_line('           COMPUTER SCIENCE DEPARTMENT - COURSE PERFORMANCE REPORT              ');
    dbms_output.put_line('================================================================================');

    open c_cs_courses;
    loop
        fetch c_cs_courses into v_course;
        exit when c_cs_courses%notfound;

        v_courses_processed := v_courses_processed + 1;
        v_total_enrolled    := 0;
        v_graded_count      := 0;
        v_sum_score         := 0;
        v_min_score         := null;
        v_max_score         := null;
        v_avg_score         := null;
        v_students.delete;  -- Clear previous course's student list

        -- loop through course enrollments
        for rec in c_enrollments(v_course.course_id) loop
            v_total_enrolled := v_total_enrolled + 1;
            v_students(v_total_enrolled).student_name := rec.student_name;
            v_students(v_total_enrolled).score        := rec.score;

            if rec.score is not null then
                v_graded_count := v_graded_count + 1;
                v_sum_score    := v_sum_score + rec.score;

                if v_min_score is null or rec.score < v_min_score then
                    v_min_score := rec.score;
                end if;

                if v_max_score is null or rec.score > v_max_score then
                    v_max_score := rec.score;
                end if;
            end if;
        end LOOP;

        -- Evaluate course performance label based on average score
        if v_graded_count > 0 then
            v_avg_score := round(v_sum_score / v_graded_count, 2);

            case 
                when v_avg_score >= 85.0 then
                    v_perf_label := 'Strong';
                when v_avg_score >= 75.0 then
                    v_perf_label := 'Satisfactory';
                else
                    v_perf_label := 'Needs Attention';
            end case;

            if v_avg_score > v_highest_avg_score then
                v_highest_avg_score := v_avg_score;
                v_top_course_code   := v_course.course_code;
                v_top_course_name   := v_course.course_name;
            end if;
        else
            v_perf_label := 'No results yet';
        end if;

        -- Print course details
        dbms_output.put_line('Course: ' || v_course.course_code || ' - ' || v_course.course_name);
        dbms_output.put_line('Instructor: ' || v_course.instructor);
        dbms_output.put_line('Enrollment: ' || v_total_enrolled || '/' || v_course.max_students || 
                             ' | Graded: ' || v_graded_count);
        
        if v_graded_count > 0 then
            dbms_output.put_line('Score Stats -> Min: ' || to_char(v_min_score, 'FM990.0') || 
                                 ' | Max: ' || to_char(v_max_score, 'FM990.0') || 
                                 ' | Avg: ' || to_char(v_avg_score, 'FM990.00'));
            dbms_output.put_line('Performance Rating: ' || v_perf_label);

            dbms_output.put_line('Students scoring below course average (' || to_char(v_avg_score, 'FM990.00') || '):');
            declare
                v_has_below boolean := false;
            begin
                for idx in 1..v_students.count loop
                    if v_students(idx).score is not null and v_students(idx).score < v_avg_score then
                        v_has_below := true;
                        v_total_below_avg := v_total_below_avg + 1;
                        dbms_output.put_line('   * ' || rpad(v_students(idx).student_name, 22) || 
                                             ' | Score: ' || to_char(v_students(idx).score, 'FM990.0'));
                    end if;
                end loop;

                if not v_has_below then
                    dbms_output.put_line('   (None - all graded students scored at or above average)');
                end if;
            end;
        else
            dbms_output.put_line('Performance Rating: ' || v_perf_label || ' (No graded data available)');
        end if;

        dbms_output.put_line('--------------------------------------------------------------------------------');
    end loop;
    close c_cs_courses;

    -- Final department summary
    dbms_output.put_line('DEPARTMENT SUMMARY');
    dbms_output.put_line('Total CS Courses Processed:       ' || v_courses_processed);
    if v_highest_avg_score >= 0 then
        dbms_output.put_line('Highest Average Score Course:     ' || v_top_course_code || ' (' || 
                             v_top_course_name || ') with Avg: ' || to_char(v_highest_avg_score, 'FM990.00'));
    else
        dbms_output.put_line('Highest Average Score Course:     None graded');
    end if;
    dbms_output.put_line('Total Below-Average Students:     ' || v_total_below_avg);
    dbms_output.put_line('================================================================================');
end;
/