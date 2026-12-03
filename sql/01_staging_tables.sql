-- =====================================================================
-- 01_staging_tables.sql
-- Project : Vehicle Safety Recall and Complaint Tracker (NHTSA)
-- Run as  : NHTSA_PROJ (run BEFORE 02_core_tables.sql)
-- Purpose : Permissive staging tables matching NHTSA tab-delimited flat files
--           (51 fields for Complaints, 29 fields for Recalls).
-- =====================================================================

CREATE TABLE stg_complaints (
  stg_id             NUMBER GENERATED ALWAYS AS IDENTITY CONSTRAINT pk_stg_complaints PRIMARY KEY,
  cmplid             VARCHAR2(30),
  odino              VARCHAR2(30),
  mfr_name           VARCHAR2(100),
  maketxt            VARCHAR2(60),
  modeltxt           VARCHAR2(256),
  yeartxt            VARCHAR2(20),
  crash              VARCHAR2(10),
  faildate           VARCHAR2(20),
  fire               VARCHAR2(10),
  injured            VARCHAR2(20),
  deaths             VARCHAR2(20),
  compdesc           VARCHAR2(256),
  city               VARCHAR2(60),
  state              VARCHAR2(10),
  vin                VARCHAR2(30),
  datea              VARCHAR2(20),
  ldate              VARCHAR2(20),
  miles              VARCHAR2(30),
  occurences         VARCHAR2(20),
  cdescr             VARCHAR2(4000),
  cmpl_type          VARCHAR2(10),
  police_rpt_yn      VARCHAR2(5),
  purch_dt           VARCHAR2(20),
  orig_owner_yn      VARCHAR2(5),
  anti_brakes_yn     VARCHAR2(5),
  cruise_cont_yn     VARCHAR2(5),
  num_cyls           VARCHAR2(10),
  drive_train        VARCHAR2(10),
  fuel_sys           VARCHAR2(10),
  fuel_type          VARCHAR2(10),
  trans_type         VARCHAR2(10),
  veh_speed          VARCHAR2(10),
  dot                VARCHAR2(30),
  tire_size          VARCHAR2(40),
  loc_of_tire        VARCHAR2(10),
  tire_fail_type     VARCHAR2(10),
  orig_equip_yn      VARCHAR2(5),
  manuf_dt           VARCHAR2(20),
  seat_type          VARCHAR2(10),
  restraint_type     VARCHAR2(10),
  dealer_name        VARCHAR2(100),
  dealer_tel         VARCHAR2(30),
  dealer_city        VARCHAR2(60),
  dealer_state       VARCHAR2(10),
  dealer_zip         VARCHAR2(20),
  prod_type          VARCHAR2(10),
  repaired_yn        VARCHAR2(5),
  medical_attn       VARCHAR2(5),
  vehicles_towed_yn  VARCHAR2(5),
  state_of_incident  VARCHAR2(10),
  vehicle_operator   VARCHAR2(100),
  is_processed       CHAR(1) DEFAULT 'N' NOT NULL
);

CREATE TABLE stg_recalls (
  stg_id             NUMBER GENERATED ALWAYS AS IDENTITY CONSTRAINT pk_stg_recalls PRIMARY KEY,
  record_id          VARCHAR2(30),
  campno             VARCHAR2(20),
  maketxt            VARCHAR2(60),
  modeltxt           VARCHAR2(256),
  yeartxt            VARCHAR2(20),
  mfgcampno          VARCHAR2(40),
  compname           VARCHAR2(256),
  mfgname            VARCHAR2(100),
  bgman              VARCHAR2(20),
  endman             VARCHAR2(20),
  rcltypecd          VARCHAR2(10),
  potaff             VARCHAR2(30),
  odate              VARCHAR2(20),
  influenced_by      VARCHAR2(60),
  mfgtxt             VARCHAR2(100),
  rcdate             VARCHAR2(20),
  datea              VARCHAR2(20),
  rpno               VARCHAR2(10),
  fmvss              VARCHAR2(10),
  desc_defect        CLOB,
  conequence_defect  VARCHAR2(4000),
  corrective_action  CLOB,
  notes              VARCHAR2(4000),
  rcl_cmpt_id        VARCHAR2(40),
  mfr_comp_name      VARCHAR2(100),
  mfr_comp_desc      VARCHAR2(300),
  mfr_comp_ptno      VARCHAR2(150),
  do_not_drive       VARCHAR2(10),
  park_outside       VARCHAR2(10),
  is_processed       CHAR(1) DEFAULT 'N' NOT NULL
);

CREATE INDEX ix_stg_cmpl_proc ON stg_complaints (is_processed);
CREATE INDEX ix_stg_rcl_proc  ON stg_recalls (is_processed);

-- =====================================================================
-- OPTIONAL: ORACLE EXTERNAL TABLES (Uncomment after SYS grants READ/WRITE
-- on DIRECTORY nhtsa_data_dir pointing to the folder with your .txt files)
-- =====================================================================
/*
CREATE TABLE ext_complaints (
  cmplid VARCHAR2(30), odino VARCHAR2(30), mfr_name VARCHAR2(100),
  maketxt VARCHAR2(60), modeltxt VARCHAR2(256), yeartxt VARCHAR2(20),
  crash VARCHAR2(10), faildate VARCHAR2(20), fire VARCHAR2(10),
  injured VARCHAR2(20), deaths VARCHAR2(20), compdesc VARCHAR2(256),
  city VARCHAR2(60), state VARCHAR2(10), vin VARCHAR2(30),
  datea VARCHAR2(20), ldate VARCHAR2(20), miles VARCHAR2(30),
  occurences VARCHAR2(20), cdescr VARCHAR2(4000), cmpl_type VARCHAR2(10),
  police_rpt_yn VARCHAR2(5), purch_dt VARCHAR2(20), orig_owner_yn VARCHAR2(5),
  anti_brakes_yn VARCHAR2(5), cruise_cont_yn VARCHAR2(5), num_cyls VARCHAR2(10),
  drive_train VARCHAR2(10), fuel_sys VARCHAR2(10), fuel_type VARCHAR2(10),
  trans_type VARCHAR2(10), veh_speed VARCHAR2(10), dot VARCHAR2(30),
  tire_size VARCHAR2(40), loc_of_tire VARCHAR2(10), tire_fail_type VARCHAR2(10),
  orig_equip_yn VARCHAR2(5), manuf_dt VARCHAR2(20), seat_type VARCHAR2(10),
  restraint_type VARCHAR2(10), dealer_name VARCHAR2(100), dealer_tel VARCHAR2(30),
  dealer_city VARCHAR2(60), dealer_state VARCHAR2(10), dealer_zip VARCHAR2(20),
  prod_type VARCHAR2(10), repaired_yn VARCHAR2(5), medical_attn VARCHAR2(5),
  vehicles_towed_yn VARCHAR2(5), state_of_incident VARCHAR2(10), vehicle_operator VARCHAR2(100)
)
ORGANIZATION EXTERNAL (
  TYPE ORACLE_LOADER
  DEFAULT DIRECTORY nhtsa_data_dir
  ACCESS PARAMETERS (
    RECORDS DELIMITED BY NEWLINE
    CHARACTERSET AL32UTF8
    BADFILE 'ext_complaints.bad'
    LOGFILE 'ext_complaints.log'
    FIELDS TERMINATED BY '\t'
    MISSING FIELD VALUES ARE NULL
  )
  LOCATION ('FLAT_CMPL.txt')
)
REJECT LIMIT UNLIMITED;
*/
