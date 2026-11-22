-- ===========================================
-- file    : 07_package_management.sql
-- phase   : 5 - package management
-- purpose : inspect the four packages, their dependencies, recompile registrar_pkg, and retire the old standalone objects
-- author  : HIRWA KAYIHURA kevin | id: 29019
-- ===========================================

set serveroutput on

-- ---------- 1. the four packages with status and source lines ----------

select obj.object_name, obj.object_type, obj.status, (select count(*) from user_source s where s.name = obj.object_name and s.type = obj.object_type) as source_lines
    from user_objects obj where obj.object_type in ('PACKAGE', 'PACKAGE BODY') and obj.object_name in ('REG_CONSTANTS_PKG', 'REG_UTIL_PKG','REGISTRAR_PKG','REPORT_PKG') 
        order by obj.object_name, obj.object_type;


-- ---------- 2. who depends on the constants and util packages ----------
select name, type, referenced_name from user_dependencies where referenced_name in ('REG_CONSTANTS_PKG', 'REG_UTIL_PKG') and referenced_type like 'PACKAGE%' order by referenced_name, name;

-- ---------- 3. recompile registrar_pkg and show it is still valid ----------

alter package registrar_pkg compile body;

select object_name, object_type, status from user_objects where object_name = 'REGISTRAR_PKG' order by object_type;


select d.name, d.type, d.referenced_name, d.referenced_type from user_dependencies d where d.referenced_type in ('FUNCTION', 'PROCEDURE') order by d.referenced_name;


begin
  for r in (select object_name, object_type from user_objects where object_type in ('FUNCTION', 'PROCEDURE')) loop
    execute immediate 'drop ' || r.object_type || ' ' || r.object_name;
    dbms_output.put_line('dropped ' || r.object_type || ' ' || r.object_name);
  end loop;
end;
/

select object_name, object_type, status from user_objects where object_type in ('PACKAGE', 'PACKAGE BODY', 'FUNCTION', 'PROCEDURE') order by object_type, object_name;