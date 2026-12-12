-- SQL*Loader: dataset/oulad/courses.csv -> stg_courses (header row skipped)
OPTIONS (SKIP=1, ERRORS=1000000)
LOAD DATA
CHARACTERSET UTF8
TRUNCATE
INTO TABLE stg_courses
FIELDS TERMINATED BY ',' OPTIONALLY ENCLOSED BY '"'
TRAILING NULLCOLS
(code_module, code_presentation, module_presentation_length)
