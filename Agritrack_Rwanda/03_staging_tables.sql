

BEGIN
  FOR t IN (SELECT table_name FROM user_tables
            WHERE table_name IN ('STG_MEMBERS','STG_LIVESTOCK','STG_MILK','STG_SAS'))
  LOOP
    EXECUTE IMMEDIATE 'DROP TABLE ' || t.table_name || ' PURGE';
  END LOOP;
END;
/

-- AHS 2024 household members - one row per person  (ahs2024_members.csv)
CREATE TABLE stg_members (
  hhid           VARCHAR2(100),
  clust          VARCHAR2(100),
  pid            VARCHAR2(100),
  province       VARCHAR2(100),
  district       VARCHAR2(100),
  s1q1           VARCHAR2(100),
  s1q2           VARCHAR2(100),
  s1q3y          VARCHAR2(100),
  s4aq3          VARCHAR2(100)
);

-- AHS 2024 livestock - one row per household x animal type  (ahs2024_livestock.csv)
CREATE TABLE stg_livestock (
  hhid           VARCHAR2(100),
  district       VARCHAR2(100),
  owner          VARCHAR2(100),
  s9q1           VARCHAR2(100),
  s9q2           VARCHAR2(100),
  s9q4_male      VARCHAR2(100),
  s9q4_female    VARCHAR2(100),
  s9q4           VARCHAR2(100),
  s10q2_1        VARCHAR2(100),
  s10q2_2        VARCHAR2(100),
  s10q3_1        VARCHAR2(100),
  s10q3_2        VARCHAR2(100),
  s10q6_1        VARCHAR2(100),
  s10q6_2        VARCHAR2(100),
  s10q8_1        VARCHAR2(100),
  s10q8_2        VARCHAR2(100),
  s10q13_1       VARCHAR2(100),
  s10q13_2       VARCHAR2(100),
  s10q14_1       VARCHAR2(100),
  s10q14_2       VARCHAR2(100)
);

-- AHS 2024 cattle milk - one row per household x month, 3 breed column groups  (ahs2024_milk.csv)
CREATE TABLE stg_milk (
  hhid           VARCHAR2(100),
  district       VARCHAR2(100),
  s11q1_2        VARCHAR2(100),
  s11q1_4_1      VARCHAR2(100),
  s11q1_5_1      VARCHAR2(100),
  s11q1_6_1      VARCHAR2(100),
  s11q1_7_1      VARCHAR2(100),
  s11q1_8_1      VARCHAR2(100),
  s11q1_9_1      VARCHAR2(100),
  s11q1_10_1     VARCHAR2(100),
  s11q1_11_1     VARCHAR2(100),
  s11q1_4_2      VARCHAR2(100),
  s11q1_5_2      VARCHAR2(100),
  s11q1_6_2      VARCHAR2(100),
  s11q1_7_2      VARCHAR2(100),
  s11q1_8_2      VARCHAR2(100),
  s11q1_9_2      VARCHAR2(100),
  s11q1_10_2     VARCHAR2(100),
  s11q1_11_2     VARCHAR2(100),
  s11q1_4_3      VARCHAR2(100),
  s11q1_5_3      VARCHAR2(100),
  s11q1_6_3      VARCHAR2(100),
  s11q1_7_3      VARCHAR2(100),
  s11q1_8_3      VARCHAR2(100),
  s11q1_9_3      VARCHAR2(100),
  s11q1_10_3     VARCHAR2(100),
  s11q1_11_3     VARCHAR2(100)
);

-- SAS 2024 Season A - one row per farmer x plot x crop  (sas2024_production.csv)
CREATE TABLE stg_sas (
  id             VARCHAR2(100),
  segment_id     VARCHAR2(100),
  s1q1           VARCHAR2(100),
  s1q2           VARCHAR2(100),
  s1q3           VARCHAR2(100),
  s1q6           VARCHAR2(100),
  s1q7           VARCHAR2(100),
  s1q8           VARCHAR2(100),
  s1q9           VARCHAR2(100),
  s2q1           VARCHAR2(100),
  s2q2           VARCHAR2(100),
  s2q4           VARCHAR2(100),
  cropcategory   VARCHAR2(100),
  s2q7           VARCHAR2(100),
  s2q11          VARCHAR2(100),
  s2q19_1        VARCHAR2(100),
  s2q21          VARCHAR2(100),
  s2q22          VARCHAR2(100),
  s2q26          VARCHAR2(100),
  s2q28          VARCHAR2(100),
  s2q29          VARCHAR2(100),
  s2q30          VARCHAR2(100),
  s2q31          VARCHAR2(100),
  s2q32          VARCHAR2(100),
  s2q33          VARCHAR2(100),
  s2q34          VARCHAR2(100),
  s2q35          VARCHAR2(100),
  s2q36          VARCHAR2(100),
  s2q39          VARCHAR2(100),
  s2q40          VARCHAR2(100),
  s4q15          VARCHAR2(100),
  s5q12          VARCHAR2(100)
);

SELECT table_name FROM user_tables WHERE table_name LIKE 'STG%' ORDER BY 1;