-- phase 8: the readable load report, run as vaxgap
set serveroutput on size unlimited

create or replace package load_report_pkg as
-- print what was loaded and rejected, for all loads or for one load
procedure print_report (p_run_id number default null);
end load_report_pkg;
/

create or replace package body load_report_pkg as

procedure print_report (p_run_id number default null) is
-- the loads
cursor c_runs is
select run_id, source_name, rows_read, rows_loaded, rows_rejected
from load_report
where p_run_id is null or run_id = p_run_id
order by run_id;
-- the reasons of the rejected rows of one load
cursor c_reasons (p_run number) is
select source_name, reason, count(*) as total
from load_rejects
where run_id = p_run
group by source_name, reason
order by source_name, reason;
v_runs number := 0;
begin
dbms_output.put_line('LOAD REPORT');
dbms_output.put_line(rpad('run', 5) || rpad('source', 18) || lpad('read', 10) || lpad('loaded', 10) || lpad('rejected', 10));
for r in c_runs loop
v_runs := v_runs + 1;
dbms_output.put_line(rpad(r.run_id, 5) || rpad(r.source_name, 18) || lpad(r.rows_read, 10) || lpad(r.rows_loaded, 10) || lpad(r.rows_rejected, 10));
-- the rejected rows of this load, by reason
for x in c_reasons(r.run_id) loop
dbms_output.put_line('     rejected ' || x.total || ' from ' || x.source_name || ': ' || x.reason);
end loop;
end loop;
dbms_output.put_line(v_runs || ' loads in the report');
end print_report;

end load_report_pkg;
/
show errors

-- print the whole report
begin
load_report_pkg.print_report;
end;
/