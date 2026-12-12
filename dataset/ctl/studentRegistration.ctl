-- SQL*Loader: dataset/oulad/studentRegistration.csv -> stg_registration (header row skipped)
OPTIONS (SKIP=1, ERRORS=1000000)
LOAD DATA
CHARACTERSET UTF8
TRUNCATE
INTO TABLE stg_registration
FIELDS TERMINATED BY ',' OPTIONALLY ENCLOSED BY '"'
TRAILING NULLCOLS
(code_module, code_presentation, id_student, date_registration, date_unregistration)
