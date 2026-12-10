-- ==========================================
-- Project: RwandaHire
-- Author: Muyango Hirwa Herve
-- Student ID: 29276
-- Script: 08_analytics_views.sql
-- Purpose: Analytical views for reporting, charts, prediction and AI
-- ==========================================

set serveroutput on size unlimited
whenever sqlerror exit sql.sqlcode rollback
-- VIEW 1: Monthly historical job totals
create or replace view v_historical_monthly_totals as
select trunc(j.posted_date,'MM') as month_start,count(*) as total_jobs,count(case when exists (select 1 from job_skills s where s.job_id=j.job_id) then 1 end) as jobs_with_skills from jobs j where j.data_source='DATA_JOBS' and j.posted_date>=date '2023-01-01' and j.posted_date<date '2024-01-01' group by trunc(j.posted_date,'MM');
-- VIEW 2: Monthly skill counts
create or replace view v_historical_skill_counts as
select trunc(j.posted_date,'MM') as month_start,s.skill_id,s.skill_name,count(*) as postings_with_skill from jobs j join job_skills k on k.job_id=j.job_id join skills s on s.skill_id=k.skill_id where j.data_source='DATA_JOBS' and s.skill_kind='TECHNICAL' and j.posted_date>=date '2023-01-01' and j.posted_date<date '2024-01-01' group by trunc(j.posted_date,'MM'),s.skill_id,s.skill_name;
-- VIEW 3: Monthly technical skill demand
create or replace view v_historical_skill_monthly as
select s.month_start,s.skill_id,s.skill_name,s.postings_with_skill,t.total_jobs,t.jobs_with_skills,s.postings_with_skill/nullif(t.jobs_with_skills,0) as skill_share,round(100*s.postings_with_skill/nullif(t.jobs_with_skills,0),2) as demand_percentage from v_historical_skill_counts s join v_historical_monthly_totals t on t.month_start=s.month_start;
-- VIEW 4: Overall technical skill demand
create or replace view v_historical_skill_demand as
select s.skill_id,s.skill_name,s.total_postings,t.total_jobs_with_skills,round(100*s.total_postings/nullif(t.total_jobs_with_skills,0),2) as demand_percentage from (select skill_id,skill_name,sum(postings_with_skill) as total_postings from v_historical_skill_counts group by skill_id,skill_name) s cross join (select sum(jobs_with_skills) as total_jobs_with_skills from v_historical_monthly_totals) t;
-- VIEW 5: LinkedIn job functions
create or replace view v_job_function_demand as
select s.skill_id,s.skill_name as job_function,count(*) as total_postings from jobs j join job_skills k on k.job_id=j.job_id join skills s on s.skill_id=k.skill_id where j.data_source='LINKEDIN' and s.skill_kind='JOB_FUNCTION' group by s.skill_id,s.skill_name;
-- VIEW 6: LinkedIn industry demand
create or replace view v_industry_demand as
select i.industry_id,i.industry_name,count(*) as total_postings from job_industries k join industries i on i.industry_id=k.industry_id join jobs j on j.job_id=k.job_id where j.data_source='LINKEDIN' group by i.industry_id,i.industry_name;
-- VIEW 7: Historical job titles
create or replace view v_job_title_demand as
select lower(trim(title)) as job_title,count(*) as total_postings from jobs where data_source='DATA_JOBS' group by lower(trim(title));
-- VIEW 8: Rwanda weighted employment statistics
create or replace view v_rwanda_labour_summary as
select survey_year,count(*) as sample_records,round(sum(survey_weight),2) as weighted_population,round(sum(case when labour_status='EMPLOYED' then survey_weight else 0 end),2) as weighted_employed,round(sum(case when labour_status='UNEMPLOYED' then survey_weight else 0 end),2) as weighted_unemployed,round(sum(case when labour_status='OUT OF LABOUR FORCE' then survey_weight else 0 end),2) as weighted_inactive,round(100*sum(case when labour_status='UNEMPLOYED' then survey_weight else 0 end)/nullif(sum(case when labour_status in ('EMPLOYED','UNEMPLOYED') then survey_weight else 0 end),0),2) as unemployment_rate,round(100*sum(case when labour_status in ('EMPLOYED','UNEMPLOYED') then survey_weight else 0 end)/nullif(sum(survey_weight),0),2) as participation_rate,round(100*sum(case when labour_status='EMPLOYED' then survey_weight else 0 end)/nullif(sum(survey_weight),0),2) as employment_rate from labour_force group by survey_year;
-- VIEW 9: Recruitment application statistics
create or replace view v_recruitment_summary as
select data_source,status,count(*) as total_applications,count(screening_score) as screened_applications,round(avg(screening_score),2) as average_score,min(screening_score) as minimum_score,max(screening_score) as maximum_score from applications group by data_source,status;
-- VIEW 10: Candidate skill gaps
create or replace view v_candidate_skill_gap as
select s.skill_id,s.skill_name,count(*) as required_instances,sum(case when c.skill_id is not null then 1 else 0 end) as matched_instances,sum(case when c.skill_id is null then 1 else 0 end) as missing_instances,round(100*sum(case when c.skill_id is null then 1 else 0 end)/count(*),2) as gap_percentage from applications a join job_skills j on j.job_id=a.job_id join skills s on s.skill_id=j.skill_id left join candidate_skills c on c.user_id=a.user_id and c.skill_id=j.skill_id where a.data_source='SYNTHETIC' and a.status<>'WITHDRAWN' group by s.skill_id,s.skill_name;
-- VIEW 11: Selected prediction results
create or replace view v_selected_predictions as
select p.prediction_id,p.skill_id,s.skill_name,p.forecast_period,p.method,p.predicted_share,round(p.predicted_share*100,2) as predicted_percentage,p.test_mae,p.created_at from skill_predictions p join skills s on s.skill_id=p.skill_id where p.selected_method='Y';
-- VIEW 12: Data cleaning summary
create or replace view v_data_quality_summary as
select source_name,rows_read,rows_loaded,rows_corrected,rows_rejected,rows_excluded,status,case when rows_read=rows_loaded+rows_rejected+rows_excluded then 'PASS' else 'FAIL' end as verification from import_logs;
-- Verify analytical views
select object_name,object_type,status from user_objects where object_type='VIEW' and object_name like 'V\_%' escape '\' order by object_name;

-- ==========================================
-- Analytical views
-- ==========================================
select skill_name,total_postings,demand_percentage from v_historical_skill_demand order by total_postings desc,skill_name fetch first 10 rows only;
select job_function,total_postings from v_job_function_demand order by total_postings desc,job_function fetch first 10 rows only;
select industry_name,total_postings from v_industry_demand order by total_postings desc,industry_name fetch first 10 rows only;
select to_char(month_start,'YYYY-MM') as month,skill_name,postings_with_skill,demand_percentage from v_historical_skill_monthly where skill_name in ('python','sql','excel') order by month_start,skill_name;
select survey_year,sample_records,unemployment_rate,participation_rate,employment_rate from v_rwanda_labour_summary order by survey_year;
select status,total_applications,average_score,round(100*total_applications/sum(total_applications) over (),2) as percentage from v_recruitment_summary where data_source='SYNTHETIC' order by total_applications desc;
select skill_name,required_instances,matched_instances,missing_instances,gap_percentage from v_candidate_skill_gap order by missing_instances desc,skill_name fetch first 10 rows only;
select to_char(month_start,'YYYY-MM') as month,total_jobs,jobs_with_skills,total_jobs-jobs_with_skills as jobs_without_skills from v_historical_monthly_totals order by month_start;