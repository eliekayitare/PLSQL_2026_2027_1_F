-- INSY 8311 Database Development with PL/SQL
-- Assignment 5 (Project): Registrar Module 2.0 - Packages
-- Phase 5.2: package management (for the database administrator)
-- Lorie Altessa UGANJE - 28820

set serveroutput on

----------- 1. the four packages: status and source lines ---------------------------
-- one row per specification and per body; reg_constants_pkg has no body.
select o.object_name,
       o.object_type,
       o.status,
       to_char(o.last_ddl_time, 'dd-mon-yyyy hh24:mi:ss') as last_ddl,
       (select count(*)
        from   user_source s
        where  s.name = o.object_name
        and    s.type = o.object_type) as source_lines
from   user_objects o
where  o.object_name in ('REG_CONSTANTS_PKG', 'REG_UTIL_PKG', 'REGISTRAR_PKG', 'REPORT_PKG')
and    o.object_type in ('PACKAGE', 'PACKAGE BODY')
order by o.object_name, o.object_type;

----------- 2. who depends on reg_constants_pkg and reg_util_pkg ---------------------------
select d.referenced_name as used_package,
       d.name            as used_by,
       d.type            as used_by_type
from   user_dependencies d
where  d.referenced_name in ('REG_CONSTANTS_PKG', 'REG_UTIL_PKG')
and    d.referenced_type = 'PACKAGE'
and    d.name <> d.referenced_name          -- a body always depends on its own spec
order by d.referenced_name, d.name, d.type;

----------- 3. recompile the registrar_pkg body ---------------------------
alter package registrar_pkg compile body;

select object_name, object_type, status,
       to_char(last_ddl_time, 'dd-mon-yyyy hh24:mi:ss') as last_ddl
from   user_objects
where  object_name = 'REGISTRAR_PKG'
order by object_type;

----------- 4. retire the old assignment 4 standalone objects ---------------------------
-- 4a. the old functions (fn_) and procedures (pr_) still in the schema
select object_name, object_type, status
from   user_objects
where  object_type in ('FUNCTION', 'PROCEDURE')
and   (object_name like 'FN\_%' escape '\' or object_name like 'PR\_%' escape '\')
order by object_type, object_name;

-- 4b. does any package still use one of them? (expected: no rows)
select d.name            as package_name,
       d.type,
       d.referenced_name as old_object,
       d.referenced_type
from   user_dependencies d
where  d.type in ('PACKAGE', 'PACKAGE BODY')
and    d.referenced_type in ('FUNCTION', 'PROCEDURE')
and   (d.referenced_name like 'FN\_%' escape '\' or d.referenced_name like 'PR\_%' escape '\')
order by d.name, d.referenced_name;

-- 4c. drop them. the loop only drops an object that no package depends on,
-- and on a fresh database (no old objects) it simply runs zero times.
begin
    for r in (select o.object_name, o.object_type
              from   user_objects o
              where  o.object_type in ('FUNCTION', 'PROCEDURE')
              and   (o.object_name like 'FN\_%' escape '\' or o.object_name like 'PR\_%' escape '\')
              and    not exists (select 1
                                 from   user_dependencies d
                                 where  d.referenced_name = o.object_name
                                 and    d.type in ('PACKAGE', 'PACKAGE BODY'))
              order by o.object_type desc, o.object_name) loop
        execute immediate 'drop ' || r.object_type || ' ' || r.object_name;
        dbms_output.put_line('dropped ' || lower(r.object_type) || ' ' || r.object_name);
    end loop;
end;
/

-- 4d. user_objects again: no standalone functions/procedures left, the four packages valid
select object_name, object_type, status
from   user_objects
where  object_type in ('FUNCTION', 'PROCEDURE', 'PACKAGE', 'PACKAGE BODY')
order by object_type, object_name;
