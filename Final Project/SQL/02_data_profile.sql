set verify off
set serveroutput on size unlimited
set linesize 200
set pagesize 100
set timing on

begin
  if user <> 'NCD_CARE' then
    raise_application_error(-20001, 'connected as ' || user || ' - run this script as ncd_care');
  end if;
end;
/

select count(*) as total_rows from ext_brfss_2015;

select nvl(sum(copies - 1), 0) as duplicate_rows
  from (select count(*) as copies
          from ext_brfss_2015
         group by diabetes_binary, highbp, highchol, cholcheck, bmi, smoker, stroke,
                  heartdiseaseorattack, physactivity, fruits, veggies, hvyalcoholconsump,
                  anyhealthcare, nodocbccost, genhlth, menthlth, physhlth, diffwalk,
                  sex, age, education, income
        having count(*) > 1);

declare
  l_nulls    number;
  l_distinct number;
  l_text     number;
  l_min      number;
  l_max      number;
begin
  dbms_output.put_line(rpad('column', 24) || lpad('nulls', 8) || lpad('distinct', 10) ||
                       lpad('not_number', 12) || lpad('min', 8) || lpad('max', 8));
  dbms_output.put_line(rpad('-', 70, '-'));

  for c in (select column_name
              from user_tab_columns
             where table_name = 'EXT_BRFSS_2015'
             order by column_id) loop
    execute immediate
         'select nvl(sum(case when ' || c.column_name || ' is null then 1 else 0 end), 0), '
      || 'count(distinct ' || c.column_name || '), '
      || 'nvl(sum(case when ' || c.column_name || ' is not null and validate_conversion(' || c.column_name || ' as number) = 0 then 1 else 0 end), 0), '
      || 'min(to_number(' || c.column_name || ' default null on conversion error)), '
      || 'max(to_number(' || c.column_name || ' default null on conversion error)) '
      || 'from ext_brfss_2015'
      into l_nulls, l_distinct, l_text, l_min, l_max;

    dbms_output.put_line(rpad(lower(c.column_name), 24) || lpad(l_nulls, 8) || lpad(l_distinct, 10) ||
                         lpad(l_text, 12) || lpad(nvl(to_char(l_min), '-'), 8) || lpad(nvl(to_char(l_max), '-'), 8));
  end loop;
end;

declare
  l_distinct number;
  l_list     varchar2(4000);
begin
  for c in (select column_name
              from user_tab_columns
             where table_name = 'EXT_BRFSS_2015'
             order by column_id) loop
    execute immediate 'select count(distinct ' || c.column_name || ') from ext_brfss_2015'
      into l_distinct;

    if l_distinct <= 15 then
      execute immediate
           'select listagg(v || '' = '' || n, '', '') within group (order by to_number(v default 99999 on conversion error), v) '
        || 'from (select nvl(' || c.column_name || ', ''(null)'') as v, count(*) as n '
        || 'from ext_brfss_2015 group by nvl(' || c.column_name || ', ''(null)''))'
        into l_list;
      dbms_output.put_line(rpad(lower(c.column_name), 24) || l_list);
    end if;
  end loop;
end;
/

select 'bmi (12-70)' as rule, count(*) as rows_outside
  from ext_brfss_2015
 where to_number(bmi default -1 on conversion error) not between 12 and 70
union all
select 'genhlth (1-5)', count(*)
  from ext_brfss_2015
 where to_number(genhlth default -1 on conversion error) not between 1 and 5
union all
select 'menthlth (0-30)', count(*)
  from ext_brfss_2015
 where to_number(menthlth default -1 on conversion error) not between 0 and 30
union all
select 'physhlth (0-30)', count(*)
  from ext_brfss_2015
 where to_number(physhlth default -1 on conversion error) not between 0 and 30
union all
select 'age (1-13)', count(*)
  from ext_brfss_2015
 where to_number(age default -1 on conversion error) not between 1 and 13
union all
select 'education (1-6)', count(*)
  from ext_brfss_2015
 where to_number(education default -1 on conversion error) not between 1 and 6
union all
select 'income (1-8)', count(*)
  from ext_brfss_2015
 where to_number(income default -1 on conversion error) not between 1 and 8
union all
select 'any of the 15 yes/no columns not 0 or 1', count(*)
  from ext_brfss_2015
 where to_number(diabetes_binary       default -1 on conversion error) not in (0, 1)
    or to_number(highbp                default -1 on conversion error) not in (0, 1)
    or to_number(highchol              default -1 on conversion error) not in (0, 1)
    or to_number(cholcheck             default -1 on conversion error) not in (0, 1)
    or to_number(smoker                default -1 on conversion error) not in (0, 1)
    or to_number(stroke                default -1 on conversion error) not in (0, 1)
    or to_number(heartdiseaseorattack  default -1 on conversion error) not in (0, 1)
    or to_number(physactivity          default -1 on conversion error) not in (0, 1)
    or to_number(fruits                default -1 on conversion error) not in (0, 1)
    or to_number(veggies               default -1 on conversion error) not in (0, 1)
    or to_number(hvyalcoholconsump     default -1 on conversion error) not in (0, 1)
    or to_number(anyhealthcare         default -1 on conversion error) not in (0, 1)
    or to_number(nodocbccost           default -1 on conversion error) not in (0, 1)
    or to_number(diffwalk              default -1 on conversion error) not in (0, 1)
    or to_number(sex                   default -1 on conversion error) not in (0, 1);

select count(bmi)                                                             as bmi_values,
       round(avg(to_number(bmi default null on conversion error)), 1)         as bmi_average,
       median(to_number(bmi default null on conversion error))                as bmi_median,
       min(to_number(bmi default null on conversion error))                   as bmi_min,
       max(to_number(bmi default null on conversion error))                   as bmi_max
  from ext_brfss_2015;
