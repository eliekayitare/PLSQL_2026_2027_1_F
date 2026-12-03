-- Project: RwandaHire
-- Script: 02_staging_tables.sql
-- Purpose: Store real and synthetic raw data
-- Cleaning will be performed later using PL/SQL
-- author: Muyango Hirwa Herve | id: 29276

set serveroutput on
whenever sqlerror exit sql.sqlcode rollback

begin
    if user <> 'RWANDAHIRE' then
        raise_application_error(-20090, 'Use the RWANDAHIRE connection.');
    end if;
end;
/

-- ==========================================
-- SECTION A: LINKEDIN RAW DATA
-- ==========================================

-- 1. Raw LinkedIn companies

create table stg_li_companies (
    source_row_no number,
    company_id varchar2(100),
    name varchar2(4000),
    city varchar2(4000),
    state varchar2(1000),
    country varchar2(1000)
);

-- 2. Raw LinkedIn jobs

create table stg_li_jobs (
    source_row_no number,
    job_id varchar2(100),
    company_id varchar2(100),
    company_name varchar2(4000),
    title varchar2(4000),
    description clob,
    location varchar2(4000),
    min_salary varchar2(100),
    max_salary varchar2(100),
    med_salary varchar2(100),
    currency varchar2(100),
    pay_period varchar2(100),
    listed_time varchar2(100),
    original_listed_time varchar2(100),
    expiry varchar2(100),
    closed_time varchar2(100),
    formatted_work_type varchar2(500),
    formatted_experience_level varchar2(500)
);

-- 3. Raw industries

create table stg_li_industries (
    source_row_no number,
    industry_id varchar2(100),
    industry_name varchar2(4000)
);

-- 4. Raw job-industry relationships

create table stg_li_job_industries (
    source_row_no number,
    job_id varchar2(100),
    industry_id varchar2(100)
);

-- 5. Raw LinkedIn skill definitions

create table stg_li_skills (
    source_row_no number,
    skill_abr varchar2(100),
    skill_name varchar2(4000)
);

-- 6. Raw job-skill relationships

create table stg_li_job_skills (
    source_row_no number,
    job_id varchar2(100),
    skill_abr varchar2(100)
);

-- ==========================================
-- SECTION B: HISTORICAL JOB DATA
-- ==========================================

-- 7. Historical data jobs

create table stg_historical_jobs (
    source_row_no number,
    job_title_short varchar2(1000),
    job_title varchar2(4000),
    job_location varchar2(4000),
    job_schedule_type varchar2(1000),
    job_work_from_home varchar2(100),
    job_posted_date varchar2(100),
    job_no_degree_mention varchar2(100),
    job_country varchar2(1000),
    salary_rate varchar2(100),
    salary_year_avg varchar2(100),
    salary_hour_avg varchar2(100),
    company_name varchar2(4000),
    job_skills clob,
    job_type_skills clob
);

-- ==========================================
-- SECTION C: NISR RAW DATA
-- ==========================================

-- 8. Labour force survey records

create table stg_labour_force (
    source_row_no number,
    lfs_year varchar2(100),
    province varchar2(500),
    code_dis varchar2(500),
    code_ur varchar2(500),
    weight2 varchar2(100),
    a04 varchar2(100),
    status1 varchar2(500),
    wap16 varchar2(100),
    employed16 varchar2(100),
    ur1 varchar2(100),
    lfpr varchar2(100),
    attained varchar2(1000),
    isco2digit varchar2(1000),
    isic2digitdigit varchar2(1000)
);

-- ==========================================
-- SECTION D: O*NET RAW DATA
-- ==========================================

-- 9. Occupation definitions

create table stg_occupations (
    source_row_no number,
    occupation_code varchar2(100),
    title varchar2(4000),
    description clob
);

-- 10. Essential occupational skills

create table stg_essential_skills (
    source_row_no number,
    occupation_code varchar2(100),
    title varchar2(4000),
    element_id varchar2(100),
    element_name varchar2(4000),
    scale_id varchar2(100),
    scale_name varchar2(500),
    data_value varchar2(100),
    recommend_suppress varchar2(100),
    not_relevant varchar2(100)
);

-- 11. Occupational software skills

create table stg_software_skills (
    source_row_no number,
    occupation_code varchar2(100),
    title varchar2(4000),
    workplace_example varchar2(4000),
    element_id varchar2(100),
    element_name varchar2(4000),
    hot_technology varchar2(100),
    in_demand varchar2(100)
);

-- ==========================================
-- SECTION E: SYNTHETIC RAW DATA
-- ==========================================

-- 12. Synthetic companies

create table stg_syn_companies (
    source_row_no number,
    company_id varchar2(100),
    company_name varchar2(4000),
    location varchar2(4000),
    data_source varchar2(100)
);

-- 13. Synthetic users

create table stg_syn_users (
    source_row_no number,
    user_id varchar2(100),
    full_name varchar2(4000),
    email varchar2(4000),
    role varchar2(100),
    status varchar2(100),
    company_id varchar2(100),
    data_source varchar2(100)
);

-- 14. Synthetic candidate profiles

create table stg_syn_profiles (
    source_row_no number,
    user_id varchar2(100),
    education varchar2(1000),
    years_experience varchar2(100),
    cv_text clob,
    data_source varchar2(100)
);

-- 15. Synthetic jobs

create table stg_syn_jobs (
    source_row_no number,
    job_id varchar2(100),
    company_id varchar2(100),
    title varchar2(4000),
    location varchar2(4000),
    min_salary varchar2(100),
    max_salary varchar2(100),
    currency varchar2(100),
    required_education varchar2(1000),
    required_experience varchar2(100),
    posted_date varchar2(100),
    status varchar2(100),
    data_source varchar2(100)
);

-- 16. Synthetic job skills

create table stg_syn_job_skills (
    source_row_no number,
    job_id varchar2(100),
    skill_name varchar2(4000),
    data_source varchar2(100)
);

-- 17. Synthetic candidate skills

create table stg_syn_candidate_skills (
    source_row_no number,
    user_id varchar2(100),
    skill_name varchar2(4000),
    data_source varchar2(100)
);

-- 18. Synthetic applications

create table stg_syn_applications (
    source_row_no number,
    application_id varchar2(100),
    user_id varchar2(100),
    job_id varchar2(100),
    application_date varchar2(100),
    status varchar2(100),
    data_source varchar2(100)
);

-- ==========================================
-- SECTION F: VERIFICATION
-- ==========================================

select table_name
from user_tables
where table_name like 'STG\_%' escape '\'
order by table_name;

select count(*) as staging_tables
from user_tables
where table_name like 'STG\_%' escape '\';

select count(*) as total_tables
from user_tables;

prompt RwandaHire staging tables created successfully.