/*
  NAMES: SEZERANO Pacific 
  ID: 29732
  PL/SQL ASSIGNMENT5*/
  
  -- PHASE 2: reg_util_pkg, Shared Functions and Overloading
  
  create or replace package reg_util_pkg is

    -- Convert a numeric score into a letter grade
    function letter_grade(
        p_score in number
    ) return varchar2;

    -- Round a score to the nearest 0.5
 function round_score(
        p_score in number
    ) return number;

    -- Get a student's full name using student ID
 function student_name(
        p_student_id in number
    ) return varchar2;

    -- Overloaded version: get full name from first and last name
    function student_name(
        p_first_name in varchar2,
        p_last_name  in varchar2
    ) return varchar2;

    -- Calculate available seats using course ID
 function seats_left(
        p_course_id in number
    ) return number;

    -- Overloaded version: calculate available seats using course code
 function seats_left(
        p_course_code in varchar2
    ) return number;

    -- Format an amount in Rwandan francs
    function format_rwf(
        p_amount in number
    ) return varchar2;

end reg_util_pkg;
/

create or replace package body reg_util_pkg is

    -- 1. Convert score to letter grade
 function letter_grade(p_score in number)
 return varchar2
is
    begin 
if p_score is null then
return null;
 end if;

 if p_score < reg_constants_pkg.c_min_score
 or p_score > reg_constants_pkg.c_max_score then
 RAISE_APPLICATION_ERROR(-20001, 'Invalid score');
 elsif p_score >= reg_constants_pkg.c_grade_a then
    return 'A';
 elsif p_score >= reg_constants_pkg.c_grade_b then
    return 'B';
 elsif p_score >= reg_constants_pkg.c_grade_c then
 return 'C';
    elsif p_score >= reg_constants_pkg.c_grade_d then 
 return 'D';
 else
    return 'F';
end if;
 end letter_grade;

    -- 2. Round score to nearest 0.5
 function round_score(p_score in number)
 return number
is
    begin
    if p_score is null then 
    return null;
    end if;

if p_score < reg_constants_pkg.c_min_score or p_score > reg_constants_pkg.c_max_score then
RAISE_APPLICATION_ERROR(-20002, 'Invalid score');
    end if;

return round( p_score / reg_constants_pkg.c_round_step ) * reg_constants_pkg.c_round_step;
end round_score;
    -- 3. Find student name using student ID
function student_name(p_student_id in number)
    return varchar2
    is
        v_name varchar2(101);
    begin 
        select first_name || ' ' || last_name into v_name
    from students
    where student_id = p_student_id;
    return v_name;
    exception
    when NO_DATA_FOUND then
     return 'Student not found';
end student_name;

    -- 4. Find student name using first and last name
    function student_name(
        p_first_name in varchar2,
        p_last_name in varchar2
    ) return varchar2
 is
begin 
    return trim (p_first_name || ' ' || p_last_name);
    end student_name;
    -- 5. Calculate available seats using course ID
    function seats_left(p_course_id in number)
    return number
    is
        v_seats number;
    begin 
        select greatest(
                   c.max_students - count(e.enrollment_id),
                   0
               )
 into v_seats from courses c
    left join enrollments e
    on e.course_id = c.course_id
    and  e.status = reg_constants_pkg.c_enrollment_active
    where c.course_id = p_course_id group by c.max_students;

    return v_seats;

    exception
        when NO_DATA_FOUND then
            return 0;
    end seats_left;


    -- 6. Calculate available seats using course code
    function seats_left(p_course_code in varchar2)
 return number
    is
        v_course_id number;
    begin 
        select course_id into v_course_id from courses
  where upper(course_code) = upper(p_course_code);

        return seats_left(v_course_id);

    exception 
        when  NO_DATA_FOUND then
            return 0;
    end seats_left;


    -- 7. Format amount in Rwandan francs
    function  format_rwf(p_amount in number)
       return varchar2
    is
    begin 
        if p_amount is null then 
            return null;
        end if;

        return 'RWF ' ||
to_char (p_amount, 'fm999G999G999G990');
 end format_rwf;
end reg_util_pkg;
/

-- VERIFY PACKAGE COMPILATION

select OBJECT_NAME, OBJECT_TYPE, STATUS
from USER_OBJECTS
where OBJECT_NAME = 'REG_UTIL_PKG'
order by OBJECT_TYPE;



