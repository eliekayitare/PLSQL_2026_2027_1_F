set serveroutput on size unlimited
set linesize 200
set pagesize 100
column object_name format a25
column name format a25
column referenced_name format a25

select o.object_name,
       o.object_type,
       o.status,
       (select count(*)
        from   user_source s
        where  s.name = o.object_name
        and    s.type = o.object_type) as source_lines
from   user_objects o
where  o.object_type in ('PACKAGE', 'PACKAGE BODY')
and    lower(o.object_name) in ('reg_constants_pkg', 'reg_util_pkg',
                                'registrar_pkg', 'report_pkg')
order  by o.object_name, o.object_type;

select name, type, referenced_name, referenced_type
from   user_dependencies
where  lower(referenced_name) in ('reg_constants_pkg', 'reg_util_pkg')
and    lower(name) in ('reg_util_pkg', 'registrar_pkg', 'report_pkg')
order  by referenced_name, name, type;

alter package registrar_pkg compile body;

select object_name, object_type, status
from   user_objects
where  lower(object_name) = 'registrar_pkg'
order  by object_type;

select d.name as package_name, d.type, d.referenced_name, d.referenced_type
from   user_dependencies d
where  lower(d.type) in ('package', 'package body')
and    lower(d.referenced_type) in ('function', 'procedure')
and    d.referenced_owner = user;

begin
  for r in (select o.object_name, o.object_type
            from   user_objects o
            where  o.object_type in ('FUNCTION', 'PROCEDURE')
            and    not exists (select 1
                               from   user_dependencies d
                               where  d.referenced_name = o.object_name
                               and    d.referenced_type = o.object_type
                               and    lower(d.type) in ('package', 'package body'))
            order  by o.object_type, o.object_name)
  loop
    execute immediate 'drop ' || lower(r.object_type) || ' ' || lower(r.object_name);
    dbms_output.put_line('dropped ' || lower(r.object_type) || ' ' || lower(r.object_name));
  end loop;
end;
/

select object_name, object_type, status
from   user_objects
where  object_type in ('FUNCTION', 'PROCEDURE', 'PACKAGE', 'PACKAGE BODY')
order  by object_type, object_name;
