-- 04_security.sql : roles, login, access checks, user admin, 2 triggers, demo accounts



create or replace package pkg_security as 

 -- error codes: 20101 bad login / unknown user, 20102 inactive, 20103 not allowed,
  --              20104 invalid input, 20110 last admin, 20120 audit log protected
  e_bad_login exception; pragma exception_init(e_bad_login, -20101);
  e_inactive exception; pragma exception_init(e_inactive, -20102);
  e_forbidden exception; pragma exception_init(e_forbidden, -20103);
  e_invalid_input exception; pragma exception_init(e_invalid_input, -20104);


  function fn_hash(p_password varchar2, p_salt varchar2) return varchar2;
  function fn_login(p_username varchar2, p_password varchar2) return varchar2;
  procedure pr_check_access(p_username varchar2, p_allowed_roles varchar2);
  function fn_role(p_username varchar2) return varchar2;
  function fn_user_id(p_username varchar2) return number;
  function fn_student_id(p_username varchar2) return number;
  procedure pr_log_denied(p_username varchar2, p_action varchar2, p_reason varchar2);
  procedure pr_create_user(p_actor varchar2, p_username varchar2, p_password varchar2, p_role_name varchar2, p_student_id number default null);
  procedure pr_set_active(p_actor varchar2, p_username varchar2, p_active number);

end pkg_security;
/




create or replace package body pkg_security as
    
    function fn_hash(p_password varchar2, p_salt varchar2) return varchar2 is
        v_hash varchar2(64);
    begin
        
        select rawtohex(standard_hash(p_salt || p_password, 'SHA256')) into v_hash from dual;
        return v_hash;                                  -- salted SHA-256, 64 hex chars
    end fn_hash;

    function fn_user_id(p_username varchar2) return number is 
        v_id number;
    begin
        select user_id into v_id from app_users where username = p_username;
        return v_id;
    exception when NO_DATA_FOUND then return null;
    end fn_user_id;

    function fn_role(p_username varchar2) return varchar2 is 
        v_role varchar2(30);
    begin
        select r.role_name into v_role 
        from app_users u join roles r on r.role_id = u.ROLE_ID
        where u.USERNAME = p_username;
        return v_role;
    exception when NO_DATA_FOUND then return null;
    end fn_role;

    function fn_student_id (p_username varchar2) return number is 
        v_id number;
    begin 
        select student_id into v_id from app_users where username = p_username;
        return v_id;
    exception when NO_DATA_FOUND then return null;
    end fn_student_id;

    -- Autonomous: the DENIED record is saved even when the caller's transaction is rolled back
    procedure pr_log_denied(p_username varchar2, p_action varchar2, p_reason varchar2) is
        pragma autonomous_transaction;
    begin
        insert into audit_log(user_id, action_type, table_name, record_id, details)
        values(fn_user_id(p_username), 'DENIED', 'SECURITY', substr(p_username, 1, 50), substr(p_action || ': ' || p_reason, 1, 500));
        commit;
    end pr_log_denied;

    function fn_login(p_username varchar2, p_password varchar2) return varchar2 is 
        v_salt app_users.PASSWORD_SALT%TYPE; v_hash app_users.PASSWORD_HASH%TYPE;
        v_active number; v_role varchar2(30);
    begin
        begin
            select u.password_salt, u.password_hash, u.is_active, r.role_name
            into v_salt, v_hash, v_active, v_role
            from app_users u join roles r on r.role_id = u.ROLE_ID
            where u.username = p_username;
        exception when NO_DATA_FOUND then
            pr_log_denied(p_username, 'LOGIN','Unknown username');
            raise_application_error(-20101,'Invalid username or password');
        end;

        if fn_hash(p_password, v_salt) <> v_hash then
            pr_log_denied(p_username, 'LOGIN', 'Wrong password');
            raise_application_error(-20101, 'Invalid username or password');
        end if;

        if v_active = 0 then
            pr_log_denied(p_username, 'LOGIN', 'Inactive account');
            raise_application_error(-20102, 'Account is inactive: contact an administrator');
        end if;
        return v_role;
    end fn_login;

    procedure pr_check_access(p_username varchar2, p_allowed_roles varchar2) is 
        v_active number; v_role varchar2(30);
    begin
        begin
            select u.is_active, r.role_name into v_active, v_role
            from APP_USERS u join roles r on r.role_id = u.ROLE_ID
            where u.username = p_username;
        exception when NO_DATA_FOUND then
            pr_log_denied(p_username, 'ACCESS', 'Unknown user');
            raise_application_error(-20101, 'Unknown user: '|| nvl(p_username, '(none)'));
        end;

        if v_active = 0 then
            pr_log_denied(p_username, 'ACCESS', 'Inactive account');
            raise_application_error(-20102, 'Account is inactive: no action is allowed');
        end if;

        if instr(',' || upper(replace(p_allowed_roles, ' ', '')) || ',', ',' || v_role || ',') = 0 then
            pr_log_denied(p_username, 'ACCESS', 'Role ' || v_role || ' not allowed (needs ' || p_allowed_roles || ')');
            raise_application_error(-20103, 'Access denied: role ' || v_role || ' cannot do this action');
        end if;
    end pr_check_access;


    procedure pr_create_user(p_actor varchar2, p_username varchar2, p_password varchar2, p_role_name varchar2, p_student_id number default null) is 
        v_role varchar2(30) := upper(p_role_name);
        v_role_id number; v_n number; v_salt varchar2(32);
    begin
        pr_check_access(p_actor, 'ADMIN');
        if p_username is null or length (trim(p_username)) < 3 then
            raise_application_error(-20104, 'Username must have at least 3 characters');
        end if;

        if p_password is null or length(p_password) < 8 then
            raise_application_error(-20104, 'Password must have at least 8 characters');
        end if;
        begin
            select role_id into v_role_id from roles where role_name = v_role;
        exception when NO_DATA_FOUND then
            raise_application_error(-20104, 'Unknown role: ' || p_role_name);
        end;

        if v_role = 'STUDENT' THEN
            if p_student_id is null then 
                raise_application_error(-20104, 'A student account must be linked to a student id');
            end if;
            select count(*) into v_n from students where student_id = p_student_id;
            if v_n = 0 THEN
                raise_application_error(-20104, 'Student id not found: ' || p_student_id);
            end if;
        elsif p_student_id is not null then
            raise_application_error(-20104, 'Only student accounts can be linked to a student id');
        end if;

        v_salt := rawtohex(sys_guid());
        begin
            insert into app_users(username, password_salt, password_hash, role_id, student_id)
            values (p_username, v_salt, fn_hash(p_password, v_salt), v_role_id, p_student_id);
        exception when dup_val_on_index then
            raise_application_error(-20104, 'Username already exists: ' || p_username);
        end;
        insert into audit_log(user_id, action_type, table_name, record_id, new_value, details)
        values (fn_user_id(p_actor), 'USER_CHANGE', 'APP_USERS', p_username, v_role, 'User created');
    end pr_create_user;


    procedure pr_set_active(p_actor varchar2, p_username varchar2, p_active number) is
     v_old number;
    begin
        pr_check_access(p_actor, 'ADMIN');
        if p_active is null or p_active not in (0, 1) then
            raise_application_error(-20104, 'Active flag must be 0 or 1');
        end if;
        begin
            select is_active into v_old from app_users where username = p_username;
        exception when no_data_found then
            raise_application_error(-20104, 'Unknown user: ' || p_username);
        end;

        update app_users set is_active = p_active where username = p_username;
        insert into audit_log(user_id, action_type, table_name, record_id, old_value, new_value, details)
        values (fn_user_id(p_actor), 'USER_CHANGE', 'APP_USERS', p_username, to_char(v_old), to_char(p_active),
            case when p_active = 1 then 'Account activated' else 'Account deactivated' end);
    end pr_set_active;

end pkg_security;
/


create or replace trigger trg_users_guard
for update of is_active, role_id or delete on app_users
compound trigger
    v_admin_role number;
    v_touched boolean := false;

    before statement is 
    begin 
        select role_id into v_admin_role from roles where role_name = 'ADMIN';
    end before statement;

    before each row is 
        BEGIN
            if :old.role_id = v_admin_role and :old.is_active = 1
            and (deleting or :new.is_active = 0 or :new.role_id <> :old.role_id) THEN
                v_touched := true;
            end if;
    end before each row;

    after statement is
        v_n number;
    begin
        if v_touched then
            select count(*) into v_n from app_users where role_id = v_admin_role and is_active = 1;
            if v_n = 0 then
                raise_application_error(-20110, 'Cannot deactivate, demote or delete the last active admin');
            end if;
        end if;
  end after statement;

end trg_users_guard;
/


-- Trigger: the history cannot be edited or erased
create or replace trigger trg_audit_immutable
before update or delete on audit_log
begin
  raise_application_error(-20120, 'The audit log cannot be changed or deleted');
end;
/



-- Roles and demo accounts (safe to rerun). These passwords are demo-only; real secrets stay in .env
insert into roles(role_name)
select n from (select 'ADMIN' n from dual union all select 'TEACHER' from dual union all select 'STUDENT' from dual) x
where not exists (select 1 from roles r where r.role_name = x.n);

declare
  v_sid number;
  procedure seed(p_user varchar2, p_pw varchar2, p_role varchar2, p_student number, p_active number) is
    v_salt varchar2(32) := rawtohex(sys_guid());
  begin
    insert into app_users(username, password_salt, password_hash, role_id, student_id, is_active)
    select p_user, v_salt, pkg_security.fn_hash(p_pw, v_salt), r.role_id, p_student, p_active
    from roles r
    where r.role_name = p_role
      and not exists (select 1 from app_users where username = p_user);
  end;
begin
  select min(student_id) into v_sid from scores;          -- a student who has scores
  seed('admin',       'Admin#2026',   'ADMIN',   null,  1);
  seed('teacher1',    'Teacher#2026', 'TEACHER', null,  1);
  seed('student1',    'Student#2026', 'STUDENT', v_sid, 1);
  seed('old_teacher', 'Teacher#2026', 'TEACHER', null,  0);   -- inactive, to show the block
end;
/
commit;

select name, line, text from user_errors order by name, sequence;   -- expect no rows

-- Tests (the temporary user is rolled back; DENIED rows stay because they are autonomous)
set serveroutput on
declare
  procedure try(p_label varchar2, p_block varchar2) is
  begin
    execute immediate p_block;
    dbms_output.put_line(p_label || ' -> NO ERROR');
  exception when others then
    dbms_output.put_line(p_label || ' -> ' || sqlerrm);
  end;
begin
  dbms_output.put_line('login admin -> ' || pkg_security.fn_login('admin', 'Admin#2026'));
  try('1 wrong password      ', q'[declare r varchar2(30); begin r := pkg_security.fn_login('admin','wrong'); end;]');
  try('2 unknown user        ', q'[declare r varchar2(30); begin r := pkg_security.fn_login('nobody','x'); end;]');
  try('3 inactive account    ', q'[declare r varchar2(30); begin r := pkg_security.fn_login('old_teacher','Teacher#2026'); end;]');
  try('4 student as admin    ', q'[begin pkg_security.pr_check_access('student1','ADMIN'); end;]');
  try('5 student creates user', q'[begin pkg_security.pr_create_user('student1','hacker1','Hack#2026x','ADMIN'); end;]');
  try('6 short password      ', q'[begin pkg_security.pr_create_user('admin','temp_t','abc','TEACHER'); end;]');
  try('7 deactivate last admin', q'[begin pkg_security.pr_set_active('admin','admin',0); end;]');
  try('8 delete audit log    ', q'[begin delete from audit_log where rownum = 1; end;]');
  pkg_security.pr_create_user('admin', 'temp_t', 'Temp#12345', 'TEACHER');
  dbms_output.put_line('9 admin created temp_t -> OK');
end;
/
rollback;
select details from audit_log where action_type = 'DENIED' order by log_id;
select count(*) as temp_user_after_rollback from app_users where username = 'temp_t';
