CREATE TABLE stg_gbif_raw (
  gbifid            VARCHAR2(30),
  datasetkey        VARCHAR2(50),
  occurrenceid      VARCHAR2(500),
  kingdom           VARCHAR2(100),
  phylum            VARCHAR2(100),
  class_name        VARCHAR2(100),
  order_name        VARCHAR2(100),
  family            VARCHAR2(100),
  genus             VARCHAR2(100),
  species           VARCHAR2(400),
  infraspecificepithet VARCHAR2(100),
  taxonrank         VARCHAR2(30),
  scientificname    VARCHAR2(500),
  verbatimscientificname VARCHAR2(500),
  verbatimscientificnameauthorship VARCHAR2(500),
  countrycode       VARCHAR2(10),
  locality          VARCHAR2(1000),
  stateprovince     VARCHAR2(300),
  occurrencestatus  VARCHAR2(30),
  individualcount   VARCHAR2(30),
  publishingorgkey  VARCHAR2(50),
  decimallatitude   VARCHAR2(50),
  decimallongitude  VARCHAR2(50),
  coorduncertainty  VARCHAR2(50),
  coordprecision    VARCHAR2(50),
  elevation         VARCHAR2(50),
  elevationaccuracy VARCHAR2(50),
  depth             VARCHAR2(50),
  depthaccuracy     VARCHAR2(50),
  eventdate         VARCHAR2(60),
  day_txt           VARCHAR2(10),
  month_txt         VARCHAR2(10),
  year_txt          VARCHAR2(10),
  taxonkey          VARCHAR2(30),
  specieskey        VARCHAR2(30),
  basisofrecord     VARCHAR2(50),
  institutioncode   VARCHAR2(200),
  collectioncode    VARCHAR2(200),
  catalognumber     VARCHAR2(500),
  recordnumber      VARCHAR2(500),
  identifiedby      VARCHAR2(1000),
  dateidentified    VARCHAR2(60),
  license           VARCHAR2(200),
  rightsholder      VARCHAR2(1000),
  recordedby        VARCHAR2(1000),
  typestatus        VARCHAR2(500),
  establishmentmeans VARCHAR2(100),
  lastinterpreted   VARCHAR2(60),
  mediatype         VARCHAR2(2000),
  issue             VARCHAR2(2000)
)
ORGANIZATION EXTERNAL (
  TYPE ORACLE_LOADER
  DEFAULT DIRECTORY gbif_dir
  ACCESS PARAMETERS (
    RECORDS DELIMITED BY DETECTED NEWLINE
    CHARACTERSET UTF8
    SKIP 1
    BADFILE gbif_dir:'stg_gbif_raw.bad'
    LOGFILE gbif_dir:'stg_gbif_raw.log'
    FIELDS TERMINATED BY '\t'
    MISSING FIELD VALUES ARE NULL
    REJECT ROWS WITH ALL NULL FIELDS
  )
  LOCATION ('0010259-261110092616502.csv')
)
REJECT LIMIT UNLIMITED;