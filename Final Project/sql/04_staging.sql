create table stg_station (
  station_id   varchar2(50),
  station_name varchar2(300),
  city         varchar2(100),
  state        varchar2(100),
  status       varchar2(50)
)
organization external (
  type oracle_loader
  default directory data_dir
  access parameters (
    records delimited by detected newline
    skip 1
    fields terminated by ',' optionally enclosed by '"' missing field values are null
  )
  location ('stations.csv')
)
reject limit unlimited;

create table stg_station_day (
  station_id   varchar2(50),
  day_text     varchar2(50),
  pm25         varchar2(50),
  pm10         varchar2(50),
  nitric_oxide varchar2(50),
  no2          varchar2(50),
  nox          varchar2(50),
  nh3          varchar2(50),
  co           varchar2(50),
  so2          varchar2(50),
  o3           varchar2(50),
  benzene      varchar2(50),
  toluene      varchar2(50),
  xylene       varchar2(50),
  aqi          varchar2(50),
  aqi_bucket   varchar2(50)
)
organization external (
  type oracle_loader
  default directory data_dir
  access parameters (
    records delimited by detected newline
    skip 1
    fields terminated by ',' optionally enclosed by '"' missing field values are null
  )
  location ('station_day.csv')
)
reject limit unlimited;