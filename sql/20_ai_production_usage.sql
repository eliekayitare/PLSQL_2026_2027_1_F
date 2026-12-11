-- =====================================================
-- Project: AgriScope Rwanda
-- Student: Umuhire Sangwa Thania
-- Student ID: 29314
-- Module: INSY 8311
-- Purpose: Read-only production usage view for AI
-- =====================================================

set serveroutput on;

create or replace view vw_ai_production_usage as
select survey_year,
       round(avg(sold_percentage), 2) as average_sold_pct,
       round(avg(consumption_percentage), 2) as average_consumption_pct,
       count(sold_percentage) as available_sold_records,
       count(consumption_percentage) as available_consumption_records
from vw_production_usage
group by survey_year
with read only;

grant select on vw_ai_production_usage to agriwatch_ai;

prompt === PRODUCTION USAGE VIEW VERIFICATION ===

select * from vw_ai_production_usage order by survey_year;

prompt === AI ACCESS VERIFICATION ===

select grantee, table_name, privilege
from user_tab_privs_made
where grantee = 'AGRIWATCH_AI'
and table_name = 'VW_AI_PRODUCTION_USAGE';

prompt === PRODUCTION USAGE VIEW COMPLETED ===