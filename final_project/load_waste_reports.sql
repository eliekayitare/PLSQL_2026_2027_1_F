-- procedure to reject waste report if it is invalid and staging rows into waste report if it is valid

create or replace procedure load_waste_reports (p_batch_limit in pls_integer default 50)is

cursor c_stg is 
select stg_id, cell_id, waste_category, severity_level from stg_waste_reports where loaded_flag = 'N'
order by stg_id;

type t_stg_tab is table of c_stg%rowtype;
v_batch t_stg_tab;
v_cell_exists number;
v_reason varchar (250);
v_loaded_cnt pls_integer :=0;
v_reject_cnt pls_integer :=0;

begin

open c_stg;

loop
fetch c_stg bulk collect into v_batch limit p_batch_limit;
exit when v_batch.count =0;

for i in 1.. v_batch.count loop
v_reason := null;

select count (*) into v_cell_exists from cells where cell_id = v_batch(i).cell_id;

if v_cell_exists = 0 then
v_reason := 'invalid cell_id: '|| v_batch(i). cell_id || 'does not exist';
elsif v_batch(i).waste_category not in ('MISSED_PICKUP','OVERFLOWING_BIN','ILLEGAL_DUMPING', 'BLOCKED_DRAINAGE') then
v_reason := 'invelid waste category: '||nvl(v_batch(i).waste_category, 'null');
elsif v_batch(i).severity_level not between 1 and 5 then
v_reason := 'Invalid severity_level: '||nvl(to_char(v_batch(i).severity_level),'null');

end if;

if v_reason is null then
insert into waste_reports(cell_id, reporter_name, reporter_phone, waste_category, severity_level, status, description) 
values (v_batch(i).cell_id,'Citizen Batch #' ||v_batch(i).stg_id, '+250788000'||LPAD(mod(v_batch(i).stg_id, 1000),3, '0'),
v_batch(i).waste_category, v_batch(i). severity_level, 'OPEN', 'Loaded from staging record #'|| v_batch(i).stg_id);

update stg_waste_reports set loaded_flag = 'Y' where stg_id = v_batch(i).stg_id;
v_loaded_cnt:= v_loaded_cnt + 1;
else
insert into rejected_waste_reports (cell_id,severity_level, rejection_reason)
values (v_batch(i).cell_id,v_batch(i).severity_level, 'stg_id=' || v_batch(i).stg_id || '; '|| v_reason);

update stg_waste_reports set loaded_flag = 'R' where stg_id = v_batch(i).stg_id;
v_reject_cnt := v_reject_cnt + 1;

end if;
end loop;
commit;

end loop;
close c_stg;

dbms_output.put_line ('Batch load complete -> loaded: '||v_loaded_cnt||'  |Rejected: '||v_reject_cnt);
end load_waste_reports;
/
