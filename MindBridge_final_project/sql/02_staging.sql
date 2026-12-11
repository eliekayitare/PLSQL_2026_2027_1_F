-- Run as MINDBRIDGE.
-- The raw file is an ARFF file (Weka format): about 50 lines of "%" comments and "@ATTRIBUTE"
-- definitions come before the data, and text values are wrapped in single quotes ('5-6 hours').
-- So the external table reads each line as ONE piece of text, and PL/SQL (mb_loader) decides
-- which lines are data and splits them into columns.
--
-- Expected file: C:\mindbridge_data\student_depression.arff
-- RECORDS DELIMITED BY X'0A' splits on the line-feed character, so it works whether the file has
-- Windows (CR+LF) or Linux (LF) line endings; the leftover CR is removed later by mb_loader.clean_text.
-- FIELDS TERMINATED BY X'07' (a character that never appears in the file) puts the whole line in raw_line.

CREATE TABLE stg_survey_ext (
  raw_line  VARCHAR2(4000)
)
ORGANIZATION EXTERNAL (
  TYPE ORACLE_LOADER
  DEFAULT DIRECTORY mb_data_dir
  ACCESS PARAMETERS (
    RECORDS DELIMITED BY X'0A'
    CHARACTERSET AL32UTF8
    BADFILE mb_data_dir:'survey.bad'
    LOGFILE mb_data_dir:'survey.log'
    FIELDS TERMINATED BY X'07'
    MISSING FIELD VALUES ARE NULL
    (raw_line CHAR(4000))
  )
  LOCATION ('student_depression.arff')
)
REJECT LIMIT UNLIMITED;

-- A normal table copy of the raw lines, numbered in file order, so cleaning can be re-run
-- without touching the file.
CREATE TABLE stg_survey_lines (
  line_no    NUMBER CONSTRAINT pk_stg_survey PRIMARY KEY,
  raw_line   VARCHAR2(4000),
  loaded_at  DATE DEFAULT SYSDATE NOT NULL
);

-- Quick checks after running this file:
-- SELECT COUNT(*) FROM stg_survey_ext;                         -- about 27,950 lines
-- SELECT * FROM stg_survey_ext WHERE ROWNUM <= 60;              -- header, then data
