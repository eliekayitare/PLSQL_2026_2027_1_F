**Names:**atete simbi aliyah samuella
**Id** 29538
**assignement** 5


## here are the requirements to  access and run my  .sql file

** you need oracleXE and sql developer by downloading  and installing them.
** connect sql developer and oracleXE
-username,password and host then test and run
when you are connected then you can open my .sql file follow the next line

open file '29538_AteteSimbi_aliyahsamuella_assignement5.sql' in your sql developer then run it

## how i did it
i created tables like courses,employees,department,students and enrollments  
after inserted data then 
i started doing my work as you saw my queries above and i made sure they all run and
 give out an output.



phase 1
there will no body on this package because it contain declares  constants  it doesn't contain procedure ,function and executable codethat require implementation 
if tuition change the you also change the tuition constant in package specification and it depends i=on specification may become invalid and be recompliled
 

 create or replace package reg_constants_pkg as 
--grade boundaries
c_grade_a_min constant number :=90;
c_grade_b_min constant number :=80;
c_grade_c_min constant number :=70;
c_grade_d_min constant number :=60;

-- passsing mark
c_pss_mark constant number :=60;

-- rules of score
c_score_min constant number :=0;
c_score_max constant number :=100;
c_score_step constant number :=0.5;

--rules of gpa
c_gpa_divisor constant number :=25;
c_gpa_max constant number :=4;
c_gpa_500_min constant number :=3.0;

--tuition 

c_tuition_per_credit constant number :=150000;

--status values 
c_student_active constant varchar2(20):='active';
c_enrollments_active constant varchar2(20):='active';
--log action names 
c_log_enroll constant varchar2(30) :='enroll';
c_log_enroll_rejected constant  varchar2(30) :='enroll_rejected';
c_log_score constant varchar2(30) :='score';
c_log_score_rejected constant varchar2(30) := 'score_rejected';
c_log_gpa_update constant varchar2(30) :='gpa_update';
end reg_constants_pkg;
/

in phase 3 
firstly the initialisation run when the packages is loaded in database 
when you call the datavbase again the initialisation dont run but  run again the  same database session
when the new database sesiion is opened the initialisation session run , and the reset session runcounter manually it doesnot rerun the initialisation'package

question 3 
after rolllback i called print session summary again before reste session and the ssession counter returned values instead of zeros actually rollback reverse data transation changes and counter are stored in memory for the cuureent database.

question 4 
changing package body dont force object to recomppile because thhe public interface remains unchanged ,but changing the specifications can affect the objects  because it change public package declaration
