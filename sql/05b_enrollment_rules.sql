-- =====================================================================
-- 05b_enrollment_rules.sql : proposal rules 4 and 5 for enrollments (package + trigger)
-- =====================================================================

-- Rule 4: a student cannot register twice for the same course presentation.
-- Rule 5: a final result of Withdrawn needs an unregistration day, and the other way round.
-- Both live in pkg_enrol_rules and run from the trigger trg_enrol_rules, so they apply
-- from the website and from direct SQL. Run this script after the load scripts (03b to 03d).

create or replace package pkg_enrol_rules as
    -- error codes: 20207 registered twice, 20208 result and unregistration day disagree
    e_double_registration exception; pragma exception_init(e_double_registration, -20207);
    e_result_mismatch exception; pragma exception_init(e_result_mismatch, -20208);

    procedure pr_check_result(p_final_result varchar2, p_unreg_day number);
    procedure pr_check_duplicate(p_student_id number, p_course_pres_id number);
end pkg_enrol_rules;
/

create or replace package body pkg_enrol_rules as

    -- Rule 5: Withdrawn and an unregistration day must come together
    procedure pr_check_result(p_final_result varchar2, p_unreg_day number) is
    begin
        if p_final_result = 'Withdrawn' and p_unreg_day is null then
            raise_application_error(-20208, 'A final result of Withdrawn needs an unregistration day');
        elsif p_final_result <> 'Withdrawn' and p_unreg_day is not null then
            raise_application_error(-20208, 'An unregistration day needs the final result Withdrawn (this enrollment has ' || p_final_result || ')');
        end if;
    end pr_check_result;

    -- Rule 4: one registration per student and presentation
    procedure pr_check_duplicate(p_student_id number, p_course_pres_id number) is
        v_n number;
        e_mutating exception; pragma exception_init(e_mutating, -4091);
    begin
        select count(*) into v_n
        from enrollments
        where student_id = p_student_id and course_pres_id = p_course_pres_id;

        if v_n > 0 then
            raise_application_error(-20207, 'Student ' || p_student_id || ' is already registered in presentation ' || p_course_pres_id);
        end if;
    exception
        when e_mutating then
            -- a multi-row insert cannot read the table: the unique key uq_enr_student_cp still blocks the duplicate
            null;
    end pr_check_duplicate;

end pkg_enrol_rules;
/

-- Runs for every new enrollment and whenever the result or the unregistration day changes
create or replace trigger trg_enrol_rules
before insert or update of final_result, unreg_day on enrollments
for each row
begin
    pkg_enrol_rules.pr_check_result(:new.final_result, :new.unreg_day);
    if inserting then
        pkg_enrol_rules.pr_check_duplicate(:new.student_id, :new.course_pres_id);
    end if;
end;
/

select object_name, object_type, status from user_objects
where object_name in ('PKG_ENROL_RULES', 'TRG_ENROL_RULES')
order by object_name, object_type;

-- Tests: everything is rolled back at the end
set serveroutput on
declare
    v_enr number;
    v_stu number;
    v_cp number;

    -- prints one test result line
    procedure show(p_label varchar2, p_msg varchar2) is
    begin
        dbms_output.put_line(p_label || ' -> ' || p_msg);
    end show;
begin
    -- test data: an enrollment with the result Pass and no unregistration day
    select enrolment_id, student_id, course_pres_id into v_enr, v_stu, v_cp
    from enrollments
    where final_result = 'Pass' and unreg_day is null and result_mismatch = 'N' and rownum = 1;

    begin
        insert into enrollments (student_id, course_pres_id, age_band, studied_credits, final_result)
        values (v_stu, v_cp, '0-35', 60, 'Pass');
        show('1 registered twice            ', 'NO ERROR');
    exception when others then show('1 registered twice            ', sqlerrm); end;

    begin
        insert into enrollments (student_id, course_pres_id, age_band, studied_credits, final_result)
        values (v_stu, v_cp, '0-35', 60, 'Withdrawn');
        show('2 Withdrawn, no day           ', 'NO ERROR');
    exception when others then show('2 Withdrawn, no day           ', sqlerrm); end;

    begin
        update enrollments set unreg_day = 50 where enrolment_id = v_enr;
        show('3 Pass with an unreg day      ', 'NO ERROR');
    exception when others then show('3 Pass with an unreg day      ', sqlerrm); end;

    begin
        update enrollments set final_result = 'Withdrawn' where enrolment_id = v_enr;
        show('4 change to Withdrawn, no day ', 'NO ERROR');
    exception when others then show('4 change to Withdrawn, no day ', sqlerrm); end;

    begin
        update enrollments set final_result = 'Fail' where enrolment_id = v_enr;
        show('5 change Pass to Fail         ', 'OK');
    exception when others then show('5 change Pass to Fail         ', sqlerrm); end;

    begin
        update enrollments set final_result = 'Withdrawn', unreg_day = nvl(reg_day, 0) + 10 where enrolment_id = v_enr;
        show('6 Withdrawn with a day        ', 'OK');
    exception when others then show('6 Withdrawn with a day        ', sqlerrm); end;
end;
/
rollback;
