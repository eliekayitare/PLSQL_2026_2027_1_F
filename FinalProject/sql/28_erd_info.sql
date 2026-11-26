-- phase 19: writes the list of tables, columns and keys into a text file, used to draw the ERD, run as vaxgap
set pagesize 0
set linesize 250
set feedback off
set heading off
set trimspool on
set verify off
spool C:\vaxgap_data\erd_info.txt

select 'COL|' || table_name || '|' || column_name || '|' || data_type || '|' || nullable
from user_tab_columns
where table_name in (select table_name from user_tables where table_name not like 'EXT%')
order by table_name, column_id;

select 'PK|' || c.table_name || '|' || cc.column_name
from user_constraints c join user_cons_columns cc on cc.constraint_name = c.constraint_name
where c.constraint_type = 'P' and c.table_name not like 'EXT%'
order by c.table_name, cc.position;

select 'FK|' || c.table_name || '|' || cc.column_name || '|' || p.table_name
from user_constraints c
join user_cons_columns cc on cc.constraint_name = c.constraint_name
join user_constraints p on p.constraint_name = c.r_constraint_name
where c.constraint_type = 'R'
order by c.table_name, cc.column_name;

spool off
