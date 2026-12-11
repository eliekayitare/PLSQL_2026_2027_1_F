-- Project: AgriScope Rwanda
-- Student: Umuhire Sangwa Thania
-- Student ID: 29314
-- Course: INSY 8311
-- Purpose: Clean and standardize agricultural survey data

set serveroutput on;
set define off;

alter session set nls_numeric_characters = '.,';

prompt === CREATING DATA CLEANING PACKAGE SPECIFICATION ===

create or replace package data_cleaning_pkg as

    function clean_text(
        p_value varchar2
    ) return varchar2;

    function clean_number(
        p_value varchar2
    ) return number;

    function get_district_id(
        p_year number,
        p_district varchar2
    ) return number;

    function get_crop_id(
        p_year number,
        p_crop varchar2
    ) return number;

    function get_unit_id(
        p_year number,
        p_unit varchar2
    ) return number;

    function get_season_id(
        p_year number
    ) return number;

end data_cleaning_pkg;
/

show errors;

prompt === CREATING DATA CLEANING PACKAGE BODY ===

create or replace package body data_cleaning_pkg as

    -- Remove unnecessary spaces

    function clean_text(
        p_value varchar2
    ) return varchar2 is
    begin
        return trim(p_value);
    end clean_text;


    -- Safely convert text into a number

    function clean_number(
        p_value varchar2
    ) return number is
        v_number number;
    begin
        if trim(p_value) is null then
            return null;
        end if;

        v_number := to_number(trim(p_value));

        return v_number;

    exception
        when value_error or invalid_number then
            raise_application_error(
                -20201,
                'Invalid numeric value: ' ||
                substr(p_value, 1, 100)
            );
    end clean_number;


    -- Standardize district identifiers

    function get_district_id(
        p_year number,
        p_district varchar2
    ) return number is
        v_district_id number;
    begin
        if p_year = 2022 then

            select district_id
            into v_district_id
            from districts
            where district_id = clean_number(p_district);

        elsif p_year = 2024 then

            select district_id
            into v_district_id
            from districts
            where upper(district_name) =
                  upper(trim(p_district));

        else
            raise_application_error(
                -20202, 'Unsupported survey year'
            );
        end if;

        return v_district_id;

    exception
        when no_data_found then
            raise_application_error(
                -20203, 'Invalid district'
            );
    end get_district_id;


    -- Convert crop codes and names into crop IDs

    function get_crop_id(
        p_year number,
        p_crop varchar2
    ) return number is
        v_crop_id number;
    begin
        if p_year = 2022 then

            select c.crop_id
            into v_crop_id
            from crops c
            join crop_code_map m
                on c.crop_name = m.crop_name
                and c.category_id = m.category_id
            where m.source_code = trim(p_crop);

        elsif p_year = 2024 then

            select crop_id
            into v_crop_id
            from crops
            where upper(crop_name) =
                  upper(trim(p_crop));

        else
            raise_application_error(
                -20202, 'Unsupported survey year'
            );
        end if;

        return v_crop_id;

    exception
        when no_data_found then
            raise_application_error(
                -20204, 'Invalid crop'
            );
    end get_crop_id;


    -- Standardize measurement units

    function get_unit_id(
        p_year number,
        p_unit varchar2
    ) return number is
        v_unit_id number;
    begin
        if p_year is null or p_year not in (2022, 2024) then
            raise_application_error(
                -20202, 'Unsupported survey year'
            );
        end if;

        if trim(p_unit) is null then
            return null;
        end if;

        if p_year = 2022 then

            select unit_id
            into v_unit_id
            from measurement_units
            where unit_id = clean_number(p_unit);

        elsif p_year = 2024 then

            select unit_id
            into v_unit_id
            from measurement_units
            where upper(unit_name) =
                  upper(trim(p_unit));

        end if;

        return v_unit_id;

    exception
        when no_data_found then
            raise_application_error(
                -20205, 'Invalid measurement unit'
            );
    end get_unit_id;


    -- Find the corresponding agricultural season

    function get_season_id(
        p_year number
    ) return number is
        v_season_id number;
    begin
        select season_id
        into v_season_id
        from agricultural_seasons
        where survey_year = p_year
        and season_name = 'B';

        return v_season_id;

    exception
        when no_data_found then
            raise_application_error(
                -20206, 'Invalid agricultural season'
            );
    end get_season_id;

end data_cleaning_pkg;
/

show errors;

prompt === PACKAGE COMPILATION VERIFICATION ===

column object_name format a25;
column object_type format a20;
column status format a10;

select object_name, object_type, status
from user_objects
where object_name = 'DATA_CLEANING_PKG'
order by object_type;

prompt === CLEANING UTILITY FUNCTIONS CREATED ===

set define on;


prompt === TESTING DATA CLEANING FUNCTIONS ===

set serveroutput on;

begin

    dbms_output.put_line('=== TEST 1: TEXT CLEANING ===');

    dbms_output.put_line(
        'Cleaned text: [' ||
        data_cleaning_pkg.clean_text('  Maize  ') || ']'
    );

    dbms_output.put_line('=== TEST 2: NUMBER CONVERSION ===');

    dbms_output.put_line(
        'Converted number: ' ||
        data_cleaning_pkg.clean_number('125.50')
    );

    dbms_output.put_line('=== TEST 3: DISTRICT STANDARDIZATION ===');

    dbms_output.put_line(
        '2022 Gasabo ID: ' ||
        data_cleaning_pkg.get_district_id(2022, '12')
    );

    dbms_output.put_line(
        '2024 Gasabo ID: ' ||
        data_cleaning_pkg.get_district_id(2024, 'Gasabo')
    );

    dbms_output.put_line('=== TEST 4: CROP STANDARDIZATION ===');

    dbms_output.put_line(
        '2022 Maize ID: ' ||
        data_cleaning_pkg.get_crop_id(2022, '101')
    );

    dbms_output.put_line(
        '2024 Maize ID: ' ||
        data_cleaning_pkg.get_crop_id(2024, 'Maize')
    );

    dbms_output.put_line('=== TEST 5: MEASUREMENT UNITS ===');

    dbms_output.put_line(
        '2022 Kg ID: ' ||
        data_cleaning_pkg.get_unit_id(2022, '1')
    );

    dbms_output.put_line(
        '2024 Kg ID: ' ||
        data_cleaning_pkg.get_unit_id(2024, 'Kg')
    );

    dbms_output.put_line('=== TEST 6: AGRICULTURAL SEASONS ===');

    dbms_output.put_line(
        '2022 Season B ID: ' ||
        data_cleaning_pkg.get_season_id(2022)
    );

    dbms_output.put_line(
        '2024 Season B ID: ' ||
        data_cleaning_pkg.get_season_id(2024)
    );

    dbms_output.put_line('=== TEST 7: MISSING VALUES ===');

    if data_cleaning_pkg.clean_number(null) is null then
        dbms_output.put_line('PASS: Missing number preserved as NULL');
    end if;

    if data_cleaning_pkg.get_unit_id(2024, null) is null then
        dbms_output.put_line('PASS: Missing unit preserved as NULL');
    end if;

end;
/

prompt === UTILITY FUNCTION TESTS COMPLETE ===


prompt === TESTING CUSTOM ERROR HANDLING ===

declare
    v_result number;
begin

    begin
        v_result := data_cleaning_pkg.clean_number('ABC');
        dbms_output.put_line('FAIL: Invalid number accepted');
    exception
        when others then
            dbms_output.put_line('Number test: ' || sqlerrm);
    end;

    begin
        v_result := data_cleaning_pkg.get_district_id(2024, 'Unknown');
        dbms_output.put_line('FAIL: Invalid district accepted');
    exception
        when others then
            dbms_output.put_line('District test: ' || sqlerrm);
    end;

    begin
        v_result := data_cleaning_pkg.get_crop_id(2022, '9999');
        dbms_output.put_line('FAIL: Invalid crop accepted');
    exception
        when others then
            dbms_output.put_line('Crop test: ' || sqlerrm);
    end;

    begin
        v_result := data_cleaning_pkg.get_unit_id(2024, 'Unknown');
        dbms_output.put_line('FAIL: Invalid unit accepted');
    exception
        when others then
            dbms_output.put_line('Unit test: ' || sqlerrm);
    end;

    begin
        v_result := data_cleaning_pkg.get_season_id(1900);
        dbms_output.put_line('FAIL: Invalid season accepted');
    exception
        when others then
            dbms_output.put_line('Season test: ' || sqlerrm);
    end;

end;
/

prompt === ERROR HANDLING TESTS COMPLETE ===
