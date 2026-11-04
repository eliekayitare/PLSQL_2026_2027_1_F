create or replace function fn_letter_grade(p_score number) return varchar2 is 
    v_grade varchar2(10);

    begin
        case    
            when p_score >= 90 then 
                v_grade:='A';
            when p_score >= 80 and p_score < 90 then
                v_grade:='B';
            when p_score >= 70 and p_score < 80 then   
                v_grade:='C';
            when p_score >= 60 and p_score < 70 then   
                v_grade:='D';
            when p_score < 60 then  
                v_grade:='F';
            when p_score is null then
                v_grade:= null;
        end case;

        return v_grade;
    end;
    /


create or replace function fn_student_name(p_student_id number) return varchar2 is
    v_first_name varchar2(50);
    v_last_name varchar2(50);
    begin
        select first_name,last_name into v_first_name,v_last_name from students where student_id = p_student_id;

        return v_first_name || ' ' || v_last_name;
    exception
        when no_data_found then 
            return 'Unknown student';
    end;
    /


create or replace function fn_seats_left (p_course_id in number) return number is  
    max_stu number;
    active_stu number;

    begin
        select max_students into   max_stu from courses where  course_id = p_course_id;
        select count(*) into   active_stu from   enrollments where  course_id = p_course_id and status    = 'Active';

        return max_stu - active_stu;
        exception
            when no_data_found then
                return null;
    end;
    /


create or replace function fn_student_average(p_student_id number) return number is
    v_avg number;
    begin
        select round(avg(score),2) into v_avg from enrollments where student_id = p_student_id;

        return v_avg;
    end; 
    /

create or replace function fn_can_enroll(p_student_id number, p_course_id number) return varchar2 is
     v_status students.status%type;
     v_gpa students.gpa%type;
     v_course_code courses.COURSE_CODE%TYPE;
     v_count number;

     begin
        begin
            select status ,gpa into v_status, v_gpa from students where student_id = p_student_id;
            exception 
                when no_data_found then
                    return 'STUDENT NOT FOUND';
        end;

        if v_status <> 'Active' then
            return 'STUDENT NOT ACTIVE';
        end if;

        begin
            select course_code into v_course_code from courses where course_id = p_course_id;
            exception 
                when no_data_found then
                    return 'COURSE NOT FOUND';
        end;

        if v_count > 0 then
            return 'ALREADY ENROLLED';
        end if;

        if fn_seats_left(p_course_id) <= 0 then 
            return 'COURSE FULL';
        end if;

        if substr(v_course_code, -3, 1) = '5' and nvl(v_gpa, 0) < 3.0 then
            return 'GPA TOO LOW';
        end if;

        return 'OK';
     end;
     /


select enrollments.enrollment_id, enrollments.student_id,
        fn_student_name(enrollments.student_id) as student_name, courses.course_code, enrollments.score,
        fn_letter_grade(enrollments.score) as letter_grade, fn_seats_left(enrollments.course_id) as seats_left,
        fn_student_average(enrollments.student_id) as student_average, fn_can_enroll(enrollments.student_id,110) as can_enroll

        from enrollments join courses on courses.course_id = enrollments.course_id where enrollments.student_id between 1001 and 1010 
            order by enrollments.student_id, courses.course_code;


