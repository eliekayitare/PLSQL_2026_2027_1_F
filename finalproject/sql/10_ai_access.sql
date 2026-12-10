-- ==========================================
-- Project: RwandaHire
-- Author: Muyango Hirwa Herve
-- Student ID: 29276
-- Script: 10_ai_access.sql
-- Purpose: Read-only database access for AI assistant
-- ==========================================

create or replace view v_ai_recruitment as
select nvl(status,'ALL') as status,count(*) as total_applications,count(distinct user_id) as total_candidates,round(avg(screening_score),2) as average_score from applications where data_source='SYNTHETIC' group by rollup(status);
create or replace view v_ai_jobs as
select data_source,extract(year from posted_date) as job_year,count(*) as total_jobs from jobs where data_source in ('DATA_JOBS','LINKEDIN','SYNTHETIC') group by data_source,extract(year from posted_date);
create or replace view v_ai_import_summary as
select sum(rows_read) as raw_records,sum(rows_loaded) as accepted,sum(rows_corrected) as corrected,sum(rows_rejected) as rejected,sum(rows_excluded) as excluded from import_logs where status='COMPLETED' and source_name<>'HISTORICAL_JOB_SKILLS';
-- Grant read-only analytical access
grant select on v_ai_recruitment to rwandahire_ai;
grant select on v_ai_jobs to rwandahire_ai;
grant select on v_ai_import_summary to rwandahire_ai;
grant select on v_historical_skill_demand to rwandahire_ai;
grant select on v_historical_skill_monthly to rwandahire_ai;
grant select on v_job_function_demand to rwandahire_ai;
grant select on v_industry_demand to rwandahire_ai;
grant select on v_rwanda_labour_summary to rwandahire_ai;
grant select on v_candidate_skill_gap to rwandahire_ai;
grant select on v_selected_predictions to rwandahire_ai;
-- Verify AI permissions
select grantee,table_name,privilege from user_tab_privs_made where grantee='RWANDAHIRE_AI' order by table_name;