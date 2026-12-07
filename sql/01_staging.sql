-- =====================================================================
-- 01_staging.sql : read the raw CSVs and copy them untouched into staging
-- Every staging column is text, with no constraints, so nothing is rejected here.
-- =====================================================================


-- Reset: drop any existing external and staging tables so the script can be rerun
BEGIN
  FOR t IN (SELECT table_name FROM user_tables
            WHERE table_name LIKE 'EXT\_%' ESCAPE '\'
               OR table_name LIKE 'STG\_%' ESCAPE '\') LOOP
    EXECUTE IMMEDIATE 'DROP TABLE ' || t.table_name || ' PURGE';
  END LOOP;
END;
/


-- ---------- A. External tables (Oracle reads the CSV files directly) ----------
-- Settings used by all five:
--   RECORDS DELIMITED BY 0x'0D0A'  -> lines end with CR+LF (Windows style)
--   SKIP 1                         -> ignore the header line
--   OPTIONALLY ENCLOSED BY '"'     -> values are wrapped in double quotes

-- courses

create table ext_courses (
    code_module VARCHAR2(50), code_presentation VARCHAR2(50), module_presentation_length VARCHAR2(50)
)
organization external (
    type oracle_loader default directory oulad_dir
    access parameters (
        records delimited by 0x'0D0A' skip 1
        fields terminated by ',' optionally ENCLOSED by '"' missing field values are null
    )
    location ('courses.csv')
) reject limit unlimited;

-- assessments

create table ext_assessments (
    code_module VARCHAR2(50), code_presentation VARCHAR2(50), id_assessment VARCHAR2(50), assessment_type VARCHAR2(50), assessment_date VARCHAR2(50), weight VARCHAR2(50)
)
organization external (
    type oracle_loader default directory oulad_dir
    access parameters (
        records delimited by 0x'0D0A' skip 1
        fields terminated by ',' optionally enclosed by '"' missing field values are null
    )
    location ('assessments.csv')
) reject limit unlimited;

--  studentsInfo
create table ext_student_info (
    code_module VARCHAR2(50), code_presentation VARCHAR2(50), id_student VARCHAR2(50), gender VARCHAR2(50), region VARCHAR2(50), highest_education VARCHAR2(50), imd_band VARCHAR2(50), age_band VARCHAR2(50), num_of_prev_attempts VARCHAR2(50), studied_credits VARCHAR2(50), disability VARCHAR2(50), final_result VARCHAR2(50)
)

organization external (
    type oracle_loader default directory oulad_dir
    access parameters (
        records delimited by 0x'0D0A' skip 1
        fields terminated by ',' optionally enclosed by '"' missing field values are null
    )
    location ('studentInfo.csv')
) reject limit unlimited;

-- student registraation file

create table ext_student_registration (
    code_module VARCHAR2(50), code_presentation VARCHAR2(50), id_student VARCHAR2(50), date_registration VARCHAR2(50), date_unregistration VARCHAR2(50)
)
organization external (
    type oracle_loader default directory oulad_dir
    access parameters (
        records delimited by 0x'0D0A' skip 1
        fields terminated by ',' optionally enclosed by '"' missing field values are null
    )
    location ('studentRegistration.csv')
) reject limit unlimited;


create table ext_student_assessment (
    id_assessment VARCHAR2(50), id_student VARCHAR2(50), date_submitted VARCHAR2(50), is_banked VARCHAR2(50), score VARCHAR2(50)
)

organization external (
    type oracle_loader default directory oulad_dir
    access parameters (
        records delimited by 0x'0D0A' skip 1
        fields terminated by ',' optionally enclosed by '"' missing field values are null
    ) location ('studentAssessment.csv')
) reject limit unlimited;

-- ---------- B. Staging tables (permanent raw copy, all text) ----------
-- stg_row_id numbers each row, so a rejected row can point back to it later.

create table stg_courses (
    stg_row_id number generated always as identity,
    code_module VARCHAR2(50), code_presentation VARCHAR2(50), module_presentation_length VARCHAR2(50)
);

create table stg_assessments (
    stg_row_id number generated always as identity,
    code_module VARCHAR2(50), code_presentation VARCHAR2(50), id_assessment VARCHAR2(50), assessment_type VARCHAR2(50), assessment_date VARCHAR2(50), weight VARCHAR2(50)
);

create table stg_student_info (
  stg_row_id number generated always as identity,
  code_module VARCHAR2(50), code_presentation VARCHAR2(50), id_student VARCHAR2(50),
  gender VARCHAR2(50), region VARCHAR2(50), highest_education VARCHAR2(50),
  imd_band VARCHAR2(50), age_band VARCHAR2(50), num_of_prev_attempts VARCHAR2(50),
  studied_credits VARCHAR2(50), disability VARCHAR2(50), final_result VARCHAR2(50)
);

create table stg_student_registration (
  stg_row_id number generated always as identity,
  code_module VARCHAR2(50), code_presentation VARCHAR2(50), id_student VARCHAR2(50),
  date_registration VARCHAR2(50), date_unregistration VARCHAR2(50)
);

create table stg_student_assessment (
  stg_row_id number generated always as identity,
  id_assessment VARCHAR2(50), id_student VARCHAR2(50), date_submitted VARCHAR2(50),
  is_banked VARCHAR2(50), score VARCHAR2(50)
);


-- ---------- C. Copy from the CSV files into staging, unchanged ----------


insert into stg_courses(code_module, code_presentation, module_presentation_length)
    select code_module, code_presentation, module_presentation_length from ext_courses;

insert into stg_assessments (code_module, code_presentation, id_assessment, assessment_type, assessment_date, weight)
    select code_module, code_presentation, id_assessment, assessment_type, assessment_date, weight FROM ext_assessments;

insert into stg_student_info (code_module, code_presentation, id_student, gender, region, highest_education, imd_band, age_band, num_of_prev_attempts, studied_credits, disability, final_result)
    select code_module, code_presentation, id_student, gender, region, highest_education, imd_band, age_band, num_of_prev_attempts, studied_credits, disability, final_result from ext_student_info;

insert into stg_student_registration (code_module, code_presentation, id_student, date_registration, date_unregistration)
    select code_module, code_presentation, id_student, date_registration, date_unregistration from ext_student_registration;

insert into stg_student_assessment (id_assessment, id_student, date_submitted, is_banked, score)
    select id_assessment, id_student, date_submitted, is_banked, score from ext_student_assessment;

commit;

-- ---------- D. Verify ----------
-- Row counts must match the expected column

select 'stg_courses' as tbl, count(*) as n, 22 as expected from stg_courses
union all select 'stg_assessments', count(*), 206 from stg_assessments
union all select 'stg_student_info', count(*), 32593 from stg_student_info
union all select 'stg_student_registration', count(*), 32593 from stg_student_registration
union all select 'stg_student_assessment', count(*), 173912 from stg_student_assessment;

--  must return 0: no stray carriage returns left at the end of the lines

select count(*) as cr_left from stg_student_assessment where score like '%' || CHR(13) || '%';

select
  (select count(*) from stg_student_registration where date_unregistration = '?')  as no_unreg_22521,
  (select count(*) from stg_student_registration
     where date_registration is null or date_registration in ('?','NA'))            as no_reg_45,
  (select count(*) from stg_student_assessment
     where score is null or score in ('?','NA'))                                     as no_score_173
from dual;

select
  (select count(*) from stg_student_info where gender = 'M')               as male_17875,
  (select count(*) from stg_student_info where gender = 'F')               as female_14718,
  (select count(*) from stg_student_info where final_result = 'Withdrawn') as withdrawn_10156,
  (select count(*) from stg_student_assessment where is_banked = '1')      as banked_1909
from dual;