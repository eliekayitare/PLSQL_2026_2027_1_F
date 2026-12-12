-- SQL*Loader: dataset/oulad/studentInfo.csv -> stg_student_info (header row skipped)
OPTIONS (SKIP=1, ERRORS=1000000)
LOAD DATA
CHARACTERSET UTF8
TRUNCATE
INTO TABLE stg_student_info
FIELDS TERMINATED BY ',' OPTIONALLY ENCLOSED BY '"'
TRAILING NULLCOLS
(code_module, code_presentation, id_student, gender, region, highest_education, imd_band, age_band, num_of_prev_attempts, studied_credits, disability, final_result)
