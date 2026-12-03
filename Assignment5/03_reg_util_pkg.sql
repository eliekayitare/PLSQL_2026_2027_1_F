--is used to share utility functions
create or replace package reg_util_pkg as 
--return the letter grade for a score
function letter_grade (p_score in number) return varchar2;
-- round scire to nearest 0.5
function  round_score (p_score in number )return number;
--return students name using student_id
function student_name (p_student_id in number )return varchar2;

--build student name from first to last 
function student_name (p_first_name in varchar2, p_last_name in varchar2)return varchar2;
-- seats remaining calculation using course_id
function seats_left (p_course_id in number ) return number;
--calculate remaining seat coursecode
function seats_left (p_course_code in varchar2)return number ;
--format amount in rwandan franc
function format_rwf(p_amount in number )return varchar2;
end reg_util_pkg;
/

select object_name,object_type,status from user_objects where object_name='REG_UTIL_PKG';

create or replace package body reg_util_pkg as 
--convert score int a letter grade 
function letter_grade (p_score in number) return varchar2 is 
begin 
if p_score is null then return null ;
elsif p_score>= reg_constants_pkg.c_grade_a_min then return 'A';
elsif p_score >=reg_constants_pkg.c_grade_b_min then return'B';
elsif p_score>=reg_constants_pkg.c_grade_c_min then return 'C';
elsif p_score>=reg_constants_pkg.c_grade_d_min then return 'D';
else return 'F';
end if ;
end letter_grade;

--round score to nearest 0.5
function round_score(p_score in number )return number is 
begin 
return round (p_score/reg_constants_pkg.c_score_step) * reg_constants_pkg.c_score_step;
end round_score;
--get student name using student_id 
function student_name (p_student_id in number)return varchar2 is v_name varchar2(300);
begin select first_name ||' '|| last_name into v_name from students where student_id =p_student_id;
return v_name;
exception 
when no_data_found then return 'unknown student ';
end student_name;

-- build student name usin first name and last name 
function student_name(p_first_name in varchar2 ,p_last_name in varchar2) return varchar2 is 
begin return initcap(trim(p_first_name||' '||p_last_name));
end student_name;

--calculate remaining seats using course id
function seats_left (p_course_id in number )return number is v_seats number;
begin
select c.max_students - count (enrollment_id) into v_seats from courses c left join enrollments e on e.course_id =c.course_id and e.status =reg_constants_pkg.c_enrollments_active where c.course_id =p_course_id group by c.max_students;
return v_seats;
exception 
when no_data_found then return null;
end seats_left;
--calculate remaining seats using course code
function seats_left(p_course_code in varchar2 )return number is v_course_id number;
begin
select course_id into v_course_id from courses where course_code =p_course_code;
return seats_left(v_course_id);
exception when no_data_found then return null;
end seats_left ;
-- format amount in rwanda francs
function format_rwf(p_amount in number)return varchar2 is 
begin if p_amount is null then return null;
end if;
return 'rwf' ||' ' ||to_char(p_amount,'FM999,999,999,999,990');
end format_rwf;
end reg_util_pkg;
/


SELECT object_name, object_type, status
FROM user_objects
WHERE object_name = 'REG_UTIL_PKG';

select s.student_id,s.first_name,s.last_name,c.course_id,c.course_code,c.credits,e.score from students s join enrollments e on e.student_id = s.student_id join courses c on c.course_id = e.course_id fetch first 5 rows only ;



select s.student_id,

--function 1:student name using id
reg_util_pkg.student_name(s.student_id) as name_by_id,
--function 2:student name using first name and last name
reg_util_pkg.student_name (s.first_name,s.last_name)as name_from_parts,
--function3 round score
reg_util_pkg.round_score(e.score) as rounded_score,
--function4: convert score into letter grade 
reg_util_pkg.letter_grade(e.score)as letter_grade,
--function 5: remaining seats using course id
reg_util_pkg.seats_left(c.course_id)as seats_by_id,
--function 6: remaining seats using course code 
reg_util_pkg.seats_left(c.course_code) as seats_by_code,
--function 7 format tuition amount
reg_util_pkg.format_rwf(450000) AS formatted_tuition from students s join enrollments e on e.student_id = s.student_id join courses c on c.course_id = e.course_id where s.student_id=1001;


