-- SQL*Loader: dataset/oulad/assessments.csv -> stg_assessments (header row skipped)
OPTIONS (SKIP=1, ERRORS=1000000)
LOAD DATA
CHARACTERSET UTF8
TRUNCATE
INTO TABLE stg_assessments
FIELDS TERMINATED BY ',' OPTIONALLY ENCLOSED BY '"'
TRAILING NULLCOLS
(code_module, code_presentation, id_assessment, assessment_type, assess_date, weight)
