-- phase 26: the read-only database user of the chatbot
-- run it as an administrator (in sqlplus: sqlplus / as sysdba), not as vaxgap

alter session set container = XEPDB1;

begin
execute immediate 'drop user ai_reader cascade';
exception when others then null;
end;
/

create user ai_reader identified by AiReader2026;
grant create session to ai_reader;

-- the only things this user can read: six views of vaxgap
grant select on vaxgap.v_coverage_history to ai_reader;
grant select on vaxgap.v_dtp3_gap to ai_reader;
grant select on vaxgap.v_latest_gap to ai_reader;
grant select on vaxgap.v_open_alerts to ai_reader;
grant select on vaxgap.v_overdue_by_centre to ai_reader;
grant select on vaxgap.v_predictions to ai_reader;

-- check: expected 6 rows, all SELECT
select table_name, privilege from dba_tab_privs where grantee = 'AI_READER' order by table_name;
