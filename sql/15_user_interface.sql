-- =====================================================
-- Project: AgriScope Rwanda
-- Student: Umuhire Sangwa Thania
-- Student ID: 29314
-- Course: INSY 8311
-- File: 15_user_interface.sql
-- Purpose: Role-based PL/SQL user interface
-- =====================================================

set serveroutput on size unlimited;
set define off;

prompt === CREATING APPLICATION PACKAGE SPECIFICATION ===

create or replace package app_pkg as

    procedure login(
        p_username varchar2,
        p_password varchar2
    );

    procedure logout;

    procedure show_menu;

    procedure show_dashboard;

    procedure district_report(
        p_year number default 2024
    );

    procedure crop_report(
        p_year number default 2024
    );

    procedure loss_report(
        p_year number default 2024
    );

    procedure prediction_report(
        p_year number default 2026
    );

    procedure model_report;

    procedure show_alerts;

    procedure review_alert(
        p_alert_id number,
        p_status varchar2
    );

    procedure update_harvest(
        p_production_id number,
        p_harvested_kg number,
        p_remaining_kg number
    );

    procedure generate_predictions;

    procedure show_users;

    procedure change_user_status(
        p_user_id number,
        p_status varchar2
    );

    procedure audit_report;

    procedure data_quality_report;

end app_pkg;
/

show errors;


prompt === CREATING APPLICATION PACKAGE BODY ===

create or replace package body app_pkg as

    -- Private display utility

    procedure heading(p_title varchar2) is
    begin
        dbms_output.put_line(
            '=========================================='
        );

        dbms_output.put_line(p_title);

        dbms_output.put_line(
            '=========================================='
        );
    end heading;


    -- Login

    procedure login(
        p_username varchar2,
        p_password varchar2
    ) is
    begin

        security_pkg.login(p_username, p_password);

        heading('WELCOME TO AGRISCOPE RWANDA');

        dbms_output.put_line(
            'Username: ' || p_username
        );

        dbms_output.put_line(
            'Role: ' || security_pkg.current_role
        );

        show_menu;

    end login;


    -- Logout

    procedure logout is
    begin

        security_pkg.logout;

        dbms_output.put_line(
            'Thank you for using AgriScope Rwanda'
        );

    end logout;


    -- Role-based menu

    procedure show_menu is
        v_role varchar2(50);
    begin

        v_role := security_pkg.current_role;

        heading('AGRISCOPE RWANDA - MAIN MENU');

        dbms_output.put_line('Role: ' || v_role);
        dbms_output.put_line('1. Dashboard');
        dbms_output.put_line('2. District production');
        dbms_output.put_line('3. Crop production');
        dbms_output.put_line('4. Post-harvest loss report');
        dbms_output.put_line('5. Agricultural predictions');
        dbms_output.put_line('6. Prediction model comparison');
        dbms_output.put_line('7. Data quality report');

        if v_role in ('Officer', 'Admin') then

            dbms_output.put_line('8. View loss alerts');
            dbms_output.put_line('9. Review loss alerts');
            dbms_output.put_line('10. Update harvest');

        end if;

        if v_role = 'Admin' then

            dbms_output.put_line('11. Generate predictions');
            dbms_output.put_line('12. View users');
            dbms_output.put_line('13. Change user status');
            dbms_output.put_line('14. View audit history');

        end if;

        dbms_output.put_line('0. Logout');

    end show_menu;


    -- Dashboard

    procedure show_dashboard is
        v_records number;
        v_farmers number;
        v_crops number;
        v_districts number;
        v_alerts number;
        v_predictions number;
    begin

        security_pkg.require_access('VIEW_REPORTS');

        select count(*) into v_records
        from production_records;

        select count(*) into v_farmers
        from farmers;

        select count(*) into v_crops
        from crops;

        select count(*) into v_districts
        from districts;

        select count(*) into v_alerts
        from loss_alerts
        where alert_status = 'Pending';

        select count(*) into v_predictions
        from vw_recommended_predictions;

        heading('AGRICULTURAL DASHBOARD');

        dbms_output.put_line(
            'Production records: ' || v_records
        );

        dbms_output.put_line(
            'Farmer-season records: ' || v_farmers
        );

        dbms_output.put_line(
            'Registered crops: ' || v_crops
        );

        dbms_output.put_line(
            'Districts covered: ' || v_districts
        );

        dbms_output.put_line(
            'Pending alerts: ' || v_alerts
        );

        dbms_output.put_line(
            'Recommended predictions: ' || v_predictions
        );

    end show_dashboard;


    -- District production report

    procedure district_report(
        p_year number default 2024
    ) is
    begin

        security_pkg.require_access('VIEW_REPORTS');

        heading('DISTRICT PRODUCTION - ' || p_year);

        for r in (
            select district_name,
                   total_farmers,
                   sample_harvest_kg
            from vw_district_production
            where survey_year = p_year
            and sample_harvest_kg is not null
            order by sample_harvest_kg desc
            fetch first 10 rows only
        ) loop

            dbms_output.put_line(
                rpad(r.district_name, 20) ||
                ' | Farmers: ' || r.total_farmers ||
                ' | Sample harvest: ' ||
                r.sample_harvest_kg || ' kg'
            );

        end loop;

    end district_report;


    -- Crop production report

    procedure crop_report(
        p_year number default 2024
    ) is
    begin

        security_pkg.require_access('VIEW_REPORTS');

        heading('CROP PRODUCTION - ' || p_year);

        for r in (
            select crop_name,
                   production_records,
                   sample_harvest_kg
            from vw_crop_production
            where survey_year = p_year
            and sample_harvest_kg is not null
            order by sample_harvest_kg desc
            fetch first 10 rows only
        ) loop

            dbms_output.put_line(
                rpad(r.crop_name, 35) ||
                ' | Records: ' || r.production_records ||
                ' | Sample harvest: ' ||
                r.sample_harvest_kg || ' kg'
            );

        end loop;

    end crop_report;


    -- Post-harvest loss report

    procedure loss_report(
        p_year number default 2024
    ) is
    begin

        security_pkg.require_access('VIEW_REPORTS');

        heading('POST-HARVEST LOSS REPORT - ' || p_year);

        for r in (
            select loss_severity,
                   count(*) as total_records
            from vw_post_harvest_losses
            where survey_year = p_year
            group by loss_severity
            order by total_records desc
        ) loop

            dbms_output.put_line(
                rpad(r.loss_severity, 15) ||
                ' : ' || r.total_records
            );

        end loop;

    end loss_report;


    -- Recommended predictions

    procedure prediction_report(
        p_year number default 2026
    ) is
    begin

        security_pkg.require_access('VIEW_PREDICTIONS');

        heading('AGRICULTURAL PREDICTIONS - ' || p_year);

        dbms_output.put_line(
            'Recommended model: ' ||
            prediction_pkg.best_model
        );

        dbms_output.put_line(
            'Illustrative survey sample predictions'
        );

        for r in (
            select crop_name,
                   district_name,
                   predicted_quantity_kg
            from vw_recommended_predictions
            where prediction_year = p_year
            order by predicted_quantity_kg desc
            fetch first 10 rows only
        ) loop

            dbms_output.put_line(
                rpad(r.crop_name, 35) ||
                ' | ' || rpad(r.district_name, 20) ||
                ' | ' || r.predicted_quantity_kg || ' kg'
            );

        end loop;

    end prediction_report;


    -- Model comparison

    procedure model_report is
    begin

        prediction_pkg.print_model_comparison;

    end model_report;


    -- Pending loss alerts

    procedure show_alerts is
    begin

        security_pkg.require_access('REVIEW_ALERTS');

        heading('PENDING HIGH-LOSS ALERTS');

        for r in (
            select alert_id,
                   survey_year,
                   district_name,
                   crop_name,
                   loss_percentage,
                   alert_status
            from vw_high_loss_alerts
            where alert_status = 'Pending'
            order by loss_percentage desc, alert_id
            fetch first 20 rows only
        ) loop

            dbms_output.put_line(
                'Alert ID: ' || r.alert_id ||
                ' | Year: ' || r.survey_year ||
                ' | District: ' || r.district_name ||
                ' | Crop: ' || r.crop_name ||
                ' | Loss: ' || r.loss_percentage || '%' ||
                ' | Status: ' || r.alert_status
            );

        end loop;

    end show_alerts;


    -- Review alert

    procedure review_alert(
        p_alert_id number,
        p_status varchar2
    ) is
    begin

        business_rules_pkg.review_alert(
            p_alert_id,
            p_status
        );

    end review_alert;


    -- Update harvest

    procedure update_harvest(
        p_production_id number,
        p_harvested_kg number,
        p_remaining_kg number
    ) is
    begin

        business_rules_pkg.update_harvest(
            p_production_id,
            p_harvested_kg,
            p_remaining_kg
        );

    end update_harvest;


    -- Generate predictions

    procedure generate_predictions is
    begin

        prediction_pkg.generate_predictions(2026);

    end generate_predictions;


    -- User management report

    procedure show_users is
    begin

        security_pkg.require_access('MANAGE_USERS');

        heading('REGISTERED SYSTEM USERS');

        for r in (
            select u.user_id,
                   u.username,
                   u.full_name,
                   ro.role_name,
                   u.status
            from users u
            join roles ro on u.role_id = ro.role_id
            order by u.user_id
        ) loop

            dbms_output.put_line(
                'ID: ' || r.user_id ||
                ' | Username: ' || r.username ||
                ' | Name: ' || r.full_name ||
                ' | Role: ' || r.role_name ||
                ' | Status: ' || r.status
            );

        end loop;

    end show_users;


    -- Change user account status

    procedure change_user_status(
        p_user_id number,
        p_status varchar2
    ) is
    begin

        business_rules_pkg.change_user_status(
            p_user_id,
            p_status
        );

    end change_user_status;


    -- Audit history

    procedure audit_report is
    begin

        security_pkg.require_access('VIEW_AUDIT');

        heading('RECENT SYSTEM AUDIT HISTORY');

        for r in (
            select audit_id,
                   action_type,
                   table_name,
                   record_id,
                   performed_by,
                   action_date
            from audit_log
            order by audit_id desc
            fetch first 10 rows only
        ) loop

            dbms_output.put_line(
                'Audit ID: ' || r.audit_id ||
                ' | Action: ' || r.action_type ||
                ' | Table: ' || r.table_name ||
                ' | Record: ' || r.record_id ||
                ' | User: ' || r.performed_by ||
                ' | Date: ' ||
                to_char(
                    r.action_date,
                    'YYYY-MM-DD HH24:MI:SS'
                )
            );

        end loop;

    end audit_report;


    -- Data quality report

    procedure data_quality_report is
    begin

        security_pkg.require_access('VIEW_REPORTS');

        heading('AGRICULTURAL DATA QUALITY');

        for r in (
            select survey_year,
                   total_records,
                   accepted_records,
                   rejected_records,
                   acceptance_percentage
            from vw_data_quality
            order by survey_year
        ) loop

            dbms_output.put_line(
                'Year: ' || r.survey_year
            );

            dbms_output.put_line(
                'Raw records: ' || r.total_records
            );

            dbms_output.put_line(
                'Accepted: ' || r.accepted_records
            );

            dbms_output.put_line(
                'Rejected: ' || r.rejected_records
            );

            dbms_output.put_line(
                'Acceptance: ' ||
                r.acceptance_percentage || '%'
            );

            dbms_output.put_line(
                '------------------------------------------'
            );

        end loop;

    end data_quality_report;

end app_pkg;
/

show errors;


-- =====================================================
-- APPLICATION INTERFACE TESTING
-- =====================================================

prompt === TEST 1: FARMER INTERFACE ===

begin

    app_pkg.login('farmer01', 'Farmer123');

    app_pkg.show_dashboard;

    app_pkg.district_report(2024);

    app_pkg.crop_report(2024);

    app_pkg.loss_report(2024);

    app_pkg.prediction_report(2026);

    app_pkg.data_quality_report;

    app_pkg.logout;

    dbms_output.put_line('PASS: Farmer interface');

exception
    when others then
        security_pkg.logout;
        raise;
end;
/


prompt === TEST 2: FARMER ACCESS RESTRICTION ===

begin

    app_pkg.login('farmer01', 'Farmer123');

    begin

        app_pkg.show_users;

        raise_application_error(
            -20999, 'FAIL: Farmer accessed user management'
        );

    exception
        when others then
            if sqlcode <> -20304 then
                raise;
            end if;

            dbms_output.put_line(
                'PASS: Farmer denied user management'
            );
    end;

    begin

        app_pkg.show_alerts;

        raise_application_error(
            -20999, 'FAIL: Farmer accessed restricted alerts'
        );

    exception
        when others then
            if sqlcode <> -20304 then
                raise;
            end if;

            dbms_output.put_line(
                'PASS: Farmer denied restricted alerts'
            );
    end;

    app_pkg.logout;

exception
    when others then
        security_pkg.logout;
        raise;
end;
/


prompt === TEST 3: OFFICER INTERFACE ===

declare
    v_alert_id number;
    v_status varchar2(20);
begin

    app_pkg.login('officer01', 'Officer123');

    app_pkg.show_dashboard;

    app_pkg.show_alerts;

    select min(alert_id)
    into v_alert_id
    from loss_alerts
    where alert_status = 'Pending';

    savepoint officer_test;

    app_pkg.review_alert(v_alert_id, 'Reviewed');

    select alert_status into v_status
    from loss_alerts
    where alert_id = v_alert_id;

    if v_status <> 'Reviewed' then

        raise_application_error(
            -20999, 'FAIL: Alert review unsuccessful'
        );

    end if;

    dbms_output.put_line(
        'PASS: Officer reviewed alert successfully'
    );

    rollback to officer_test;

    app_pkg.logout;

exception
    when others then
        rollback;
        security_pkg.logout;
        raise;
end;
/


prompt === TEST 4: ADMIN INTERFACE ===

begin

    app_pkg.login('admin01', 'Admin123');

    app_pkg.show_dashboard;

    app_pkg.show_users;

    app_pkg.model_report;

    app_pkg.audit_report;

    app_pkg.logout;

    dbms_output.put_line(
        'PASS: Administrator interface'
    );

exception
    when others then
        security_pkg.logout;
        raise;
end;
/


prompt === TEST 5: INACTIVE USER RESTRICTION ===

begin

    begin

        app_pkg.login('inactive01', 'Inactive123');

        raise_application_error(
            -20999, 'FAIL: Inactive user logged in'
        );

    exception
        when others then

            if sqlcode <> -20302 then
                raise;
            end if;

            dbms_output.put_line(
                'PASS: Inactive user denied access'
            );

    end;

    security_pkg.logout;

exception
    when others then
        security_pkg.logout;
        raise;
end;
/


prompt === TEST 6: UNAUTHENTICATED ACCESS ===

begin

    security_pkg.logout;

    begin

        app_pkg.show_dashboard;

        raise_application_error(
            -20999, 'FAIL: Unauthenticated access allowed'
        );

    exception
        when others then

            if sqlcode <> -20303 then
                raise;
            end if;

            dbms_output.put_line(
                'PASS: Login required before accessing dashboard'
            );

    end;

end;
/


-- =====================================================
-- FINAL APPLICATION VERIFICATION
-- =====================================================

prompt === APPLICATION PACKAGE VALIDITY ===

column object_name format a30;
column object_type format a20;
column status format a10;

select object_name, object_type, status
from user_objects
where object_name = 'APP_PKG'
order by object_type;


prompt === APPLICATION COMPILATION ERRORS ===

select name, type, line, position, text
from user_errors
where name = 'APP_PKG'
order by type, sequence;


prompt === FINAL DATABASE RECORD COUNTS ===

select 'Production records' as table_description,
       count(*) as total_records
from production_records

union all

select 'Farmers', count(*)
from farmers

union all

select 'Plots', count(*)
from plots

union all

select 'Loss alerts', count(*)
from loss_alerts

union all

select 'Audit records', count(*)
from audit_log

union all

select 'Predictions', count(*)
from predictions

union all

select 'System users', count(*)
from users;


prompt === FINAL ALERT STATUS ===

select alert_status, count(*) as total_records
from loss_alerts
group by alert_status;


prompt === ALL PACKAGE VALIDITY ===

select object_name, object_type, status
from user_objects
where object_type in ('PACKAGE', 'PACKAGE BODY')
order by object_name, object_type;


prompt === USER INTERFACE IMPLEMENTATION COMPLETE ===

set define on;
