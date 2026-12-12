-- SQL*Loader: dataset/oulad/studentAssessment.csv -> stg_student_assessment (header row skipped)
OPTIONS (SKIP=1, ERRORS=1000000)
LOAD DATA
CHARACTERSET UTF8
TRUNCATE
INTO TABLE stg_student_assessment
FIELDS TERMINATED BY ',' OPTIONALLY ENCLOSED BY '"'
TRAILING NULLCOLS
(id_assessment, id_student, date_submitted, is_banked, score)
