-- =====================================================================
-- 03a_helpers.sql : small reusable cleaning functions and two logging procedures
-- =====================================================================

-- Trim text and turn the missing-value markers (''), ?, NA,N/A, NULL) into NULL

create or replace function fn_clean_text (p_value in varchar2) return varchar2 deterministic is 
v varchar2(4000) := trim(replace(p_value, chr(13)));
begin
    if v is null or upper(v) in ('?', 'NA', 'N/A', 'NULL') then
        return null;
    end if;
    return v;
end fn_clean_text;
/

-- Text to number; returns NULL if the value is missing or not a number

create or replace function fn_to_number (p_value in varchar2)
    return number deterministic is
    v varchar2(4000) := fn_clean_text(p_value);
begin
    if v is null then 
        return null;
    end if;
    return  to_number(v);
exception
    when value_error or invalid_number then
        return null;
end fn_to_number;
/

-- Standardise the deprivation band: '10-20' and '20-30%' both become 'NN-NN%'

create or replace function fn_std_imd_band (p_value in varchar2)
    return varchar2 deterministic is
    v varchar2(50) := fn_clean_text(p_value);
begin
    if v is null then
        return null;
    end if;
    if regexp_like(v, '^[0-9]+-[0-9]+%?$') then 
        return rtrim(v, '%') || '%';
    end if;
    return null;
end fn_std_imd_band;
/



-- One representative age per age band. These are ASSUMPTIONS, not real ages:
--   0-35  -> 26 (middle of an assumed 18-35 range)
--   35-55 -> 45 (middle of the band)
--   55<=  -> 60 (open-ended band, 60 chosen)

create or replace function fn_age_estimate(p_band in varchar2)
    return number deterministic is
begin
    return case trim(p_band)
        when '0-35' then 26
        when '35-55' then 45
        when '55<=' then 60
        else null
    end;
end fn_age_estimate;
/


-- Record a rejected staging row with the reason 

create or replace procedure pr_reject (
    p_source in varchar2,
    p_stg_row_id in number,
    p_reason in varchar2,
    p_raw in varchar2
) is 
begin 
    insert into rejected_rows (source_table, stg_row_id, reason, raw_data)
    values (p_source, p_stg_row_id, substr(p_reason, 1, 200), substr(p_raw, 1, 1000));
end pr_reject;
/

-- Add one summary line to the load report 

create or replace procedure pr_log_load (
    p_table in varchar2,
    p_read in number,
    p_loaded in number,
    p_rejected in number,
    p_flagged in number default 0
) is 
begin
    insert into load_report (table_name, rows_read, rows_loaded, rows_rejected, rows_flagged)
    values (p_table, p_read, p_loaded, p_rejected, p_flagged);
end pr_log_load;
/


-- Quick checks 

select fn_clean_text('    ? ') as c1_null,
        fn_to_number('-159') as n1_minus158,
        fn_to_number('abc') as n2_null,
        fn_std_imd_band('10-20') as b1,
        fn_std_imd_band('20-30%') as b2,
        fn_age_estimate('55<=') as age_60
from dual;




