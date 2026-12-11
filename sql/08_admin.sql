-- =====================================================================
-- 08_admin.sql : helpers for the website (package pkg_admin)
-- =====================================================================

-- The website holds no rules and reads no tables: it asks these functions.
-- Every function checks the role of the caller first (pkg_security.pr_check_access).

create or replace package pkg_admin as
    -- error code: 20601 present day outside the allowed range
    e_bad_day exception; pragma exception_init(e_bad_day, -20601);

    function fn_settings(p_user varchar2) return sys_refcursor;
    function fn_assessments(p_user varchar2, p_course_pres_id number) return sys_refcursor;
    function fn_users(p_user varchar2) return sys_refcursor;
    function fn_student_profile(p_user varchar2, p_student_id number) return sys_refcursor;
    function fn_student_enrollments(p_user varchar2, p_student_id number) return sys_refcursor;
    procedure pr_set_present_day(p_user varchar2, p_day number);
end pkg_admin;
/

create or replace package body pkg_admin as

    -- All risk and forecast settings with their meaning (admin and teacher can read them)
    function fn_settings(p_user varchar2) return sys_refcursor is
        v_rc sys_refcursor;
    begin
        pkg_security.pr_check_access(p_user, 'ADMIN,TEACHER');
        open v_rc for
            select setting_name, setting_value, description
            from risk_settings
            order by setting_name;
        return v_rc;
    end fn_settings;

    -- The assessments of one presentation, so a score is entered on the right one
    function fn_assessments(p_user varchar2, p_course_pres_id number) return sys_refcursor is
        v_rc sys_refcursor;
    begin
        pkg_security.pr_check_access(p_user, 'ADMIN,TEACHER');
        open v_rc for
            select assessment_id, assessment_type, due_day, weight
            from assessments
            where course_pres_id = p_course_pres_id
            order by due_day nulls last, assessment_id;
        return v_rc;
    end fn_assessments;

    -- The app accounts (never the password data). Admin only.
    function fn_users(p_user varchar2) return sys_refcursor is
        v_rc sys_refcursor;
    begin
        pkg_security.pr_check_access(p_user, 'ADMIN');
        open v_rc for
            select u.username, r.role_name, u.student_id, u.is_active, u.created_at
            from app_users u
            join roles r on r.role_id = u.role_id
            order by u.username;
        return v_rc;
    end fn_users;

    -- Basic profile of one student for the lookup page (admin and teacher). No rows if the id is unknown.
    function fn_student_profile(p_user varchar2, p_student_id number) return sys_refcursor is
        v_rc sys_refcursor;
    begin
        pkg_security.pr_check_access(p_user, 'ADMIN,TEACHER');
        open v_rc for
            select student_id, full_name, gender, region, highest_education
            from students
            where student_id = p_student_id;
        return v_rc;
    end fn_student_profile;

    -- Every enrolment of one student, in time order: all presentations, current and past.
    function fn_student_enrollments(p_user varchar2, p_student_id number) return sys_refcursor is
        v_rc sys_refcursor;
    begin
        pkg_security.pr_check_access(p_user, 'ADMIN,TEACHER');
        open v_rc for
            select cp.course_code, cp.presentation_code, cp.length_days, e.reg_day, e.unreg_day,
                   e.final_result, e.studied_credits, e.age_band
            from enrollments e
            join course_presentations cp on cp.course_pres_id = e.course_pres_id
            where e.student_id = p_student_id
            order by cp.presentation_code, cp.course_code;
        return v_rc;
    end fn_student_enrollments;

    -- Moves the present day, then recomputes every risk flag and the forecast for it.
    -- OULAD is history, so the demo moves the day; a live system would keep it at today.
    -- 56 to 200: the forecast needs at least 8 weeks before the present and 4 weeks after it.
    procedure pr_set_present_day(p_user varchar2, p_day number) is
    begin
        pkg_security.pr_check_access(p_user, 'ADMIN');
        if p_day is null or p_day < 56 or p_day > 200 or p_day <> trunc(p_day) then
            raise_application_error(-20601, 'The present day must be a whole number from 56 to 200');
        end if;
        pkg_risk.pr_set_setting(p_user, 'as_of_day', p_day);
        pkg_risk.pr_refresh_all(p_user);
        pkg_forecast.pr_build_forecast(p_user);
    end pr_set_present_day;

end pkg_admin;
/

select name, type, line, text from user_errors order by name, sequence;   -- expect no rows

-- Tests
var rc refcursor
var sid number
exec :rc := pkg_admin.fn_settings('teacher1')
print rc
exec :rc := pkg_admin.fn_users('admin')
print rc
-- must be denied, ORA-20103
exec :rc := pkg_admin.fn_users('teacher1')
-- must fail, ORA-20601
exec pkg_admin.pr_set_present_day('admin', 20)


begin select min(student_id) into :sid from students; end;
/
exec :rc := pkg_admin.fn_student_profile('teacher1', :sid)
print rc
exec :rc := pkg_admin.fn_student_enrollments('teacher1', :sid)
print rc


