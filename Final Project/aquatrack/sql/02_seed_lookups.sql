SET SERVEROUTPUT ON
/*
 * File:      02_seed_lookups.sql
 * Purpose:   Seed Rwanda provinces (5), all districts (30), water source types (8),
 *            functionality statuses (4), roles (3), verified DATA_SOURCE record,
 *            and 3 TEST_DATA demo accounts with salted SHA-256 password hashes.
 * Run Order: 02 (Run in SQL Developer with F5 connected as AQUATRACK)
 * Author:    Munyurangabo Manzi Sonny (20251SEN186)
 */

DECLARE
    v_pwd_citizen VARCHAR2(128) := '&demo_citizen_password';
    v_pwd_tech    VARCHAR2(128) := '&demo_tech_password';
    v_pwd_admin   VARCHAR2(128) := '&demo_admin_password';

    v_prov_north  NUMBER;
    v_prov_south  NUMBER;
    v_prov_east   NUMBER;
    v_prov_west   NUMBER;
    v_prov_kigali NUMBER;

    v_dist_rulindo NUMBER;
    v_role_cit     NUMBER;
    v_role_tech    NUMBER;
    v_role_adm     NUMBER;
    v_hash_cit     VARCHAR2(255);
    v_hash_tech    VARCHAR2(255);
    v_hash_adm     VARCHAR2(255);

    FUNCTION hash_demo_password(p_plain IN VARCHAR2) RETURN VARCHAR2 IS
        v_salt   VARCHAR2(64);
        v_digest VARCHAR2(128);
    BEGIN
        IF p_plain IS NULL OR LENGTH(TRIM(p_plain)) < 8 THEN
            RAISE_APPLICATION_ERROR(-20000, 'Demo password must be at least 8 characters.');
        END IF;
        v_salt := LOWER(RAWTOHEX(SYS_GUID()));
        SELECT LOWER(RAWTOHEX(STANDARD_HASH(v_salt || ':' || p_plain, 'SHA256')))
          INTO v_digest
          FROM DUAL;
        RETURN 'ora_sha256$' || v_salt || '$' || v_digest;
    END hash_demo_password;

    PROCEDURE add_district(p_prov_id IN NUMBER, p_name IN VARCHAR2, p_alt IN VARCHAR2 DEFAULT NULL) IS
    BEGIN
        INSERT INTO district (province_id, district_name, alt_name)
        VALUES (p_prov_id, p_name, p_alt);
    END add_district;
BEGIN
    -- Clear existing seed data in safe child-to-parent order if re-run
    DELETE FROM app_user WHERE data_origin = 'TEST_DATA';
    DELETE FROM role;
    DELETE FROM district;
    DELETE FROM province;
    DELETE FROM water_source_type;
    DELETE FROM functionality_status;
    DELETE FROM data_source WHERE sha256 = 'c9539def678d8641dcc0cfac3bc6d3762f5a9e6584e953ac091cc389a3bcf959';

    -- 1. Provinces (5) with Kinyarwanda alt_name matching WPdx clean_adm1
    INSERT INTO province (province_name, alt_name) VALUES ('Northern', 'Amajyaruguru')
        RETURNING province_id INTO v_prov_north;
    INSERT INTO province (province_name, alt_name) VALUES ('Southern', 'Amajyepfo')
        RETURNING province_id INTO v_prov_south;
    INSERT INTO province (province_name, alt_name) VALUES ('Eastern', 'Iburasirazuba')
        RETURNING province_id INTO v_prov_east;
    INSERT INTO province (province_name, alt_name) VALUES ('Western', 'Iburengerazuba')
        RETURNING province_id INTO v_prov_west;
    INSERT INTO province (province_name, alt_name) VALUES ('Kigali City', 'Umujyi wa Kigali')
        RETURNING province_id INTO v_prov_kigali;

    -- 2. Districts (all 30 districts of Rwanda)
    -- Northern Province (5)
    add_district(v_prov_north, 'Burera');
    add_district(v_prov_north, 'Gakenke');
    add_district(v_prov_north, 'Gicumbi');
    add_district(v_prov_north, 'Musanze');
    add_district(v_prov_north, 'Rulindo');

    -- Southern Province (8)
    add_district(v_prov_south, 'Gisagara');
    add_district(v_prov_south, 'Huye');
    add_district(v_prov_south, 'Kamonyi');
    add_district(v_prov_south, 'Muhanga');
    add_district(v_prov_south, 'Nyamagabe');
    add_district(v_prov_south, 'Nyanza');
    add_district(v_prov_south, 'Nyaruguru');
    add_district(v_prov_south, 'Ruhango');

    -- Eastern Province (7)
    add_district(v_prov_east, 'Bugesera');
    add_district(v_prov_east, 'Gatsibo');
    add_district(v_prov_east, 'Kayonza');
    add_district(v_prov_east, 'Kirehe');
    add_district(v_prov_east, 'Ngoma');
    add_district(v_prov_east, 'Nyagatare');
    add_district(v_prov_east, 'Rwamagana');

    -- Western Province (7)
    add_district(v_prov_west, 'Karongi');
    add_district(v_prov_west, 'Ngororero');
    add_district(v_prov_west, 'Nyabihu');
    add_district(v_prov_west, 'Nyamasheke');
    add_district(v_prov_west, 'Rubavu');
    add_district(v_prov_west, 'Rusizi');
    add_district(v_prov_west, 'Rutsiro');

    -- Kigali City (3)
    add_district(v_prov_kigali, 'Gasabo');
    add_district(v_prov_kigali, 'Kicukiro');
    add_district(v_prov_kigali, 'Nyarugenge');

    -- 3. Water Source Types (matching wpdx_enhanced.csv water_source_clean values)
    INSERT INTO water_source_type (type_code, label) VALUES ('PROTECTED_WELL', 'Protected Well');
    INSERT INTO water_source_type (type_code, label) VALUES ('BOREHOLE', 'Borehole/Tubewell');
    INSERT INTO water_source_type (type_code, label) VALUES ('PIPED_WATER', 'Piped Water');
    INSERT INTO water_source_type (type_code, label) VALUES ('SAND_DAM', 'Sand or Sub-surface Dam');
    INSERT INTO water_source_type (type_code, label) VALUES ('PROTECTED_SPRING', 'Protected Spring');
    INSERT INTO water_source_type (type_code, label) VALUES ('RAINWATER', 'Rainwater Harvesting');
    INSERT INTO water_source_type (type_code, label) VALUES ('DELIVERED_WATER', 'Delivered Water');
    INSERT INTO water_source_type (type_code, label) VALUES ('UNKNOWN', 'Unknown / Unspecified');

    -- 4. Functionality Statuses (4 canonical codes)
    INSERT INTO functionality_status (code, label, is_working) VALUES ('FUNCTIONAL', 'Functional', 'Y');
    INSERT INTO functionality_status (code, label, is_working) VALUES ('PARTIAL', 'Functional, needs repair', 'Y');
    INSERT INTO functionality_status (code, label, is_working) VALUES ('NON_FUNCTIONAL', 'Non-Functional', 'N');
    INSERT INTO functionality_status (code, label, is_working) VALUES ('UNKNOWN', 'Unknown', 'U');

    -- 5. Roles (3)
    INSERT INTO role (role_code, description)
        VALUES ('CITIZEN', 'View district water points and submit maintenance requests in assigned district.')
        RETURNING role_id INTO v_role_cit;
    INSERT INTO role (role_code, description)
        VALUES ('TECHNICIAN', 'Manage, assign, and close maintenance requests in assigned district.')
        RETURNING role_id INTO v_role_tech;
    INSERT INTO role (role_code, description)
        VALUES ('ADMIN', 'National oversight across districts, user activation, status overrides, audit, and load reports.')
        RETURNING role_id INTO v_role_adm;

    -- 6. Verified Dataset Source Record (wpdx_enhanced.csv from HDX wpdx_rwa)
    INSERT INTO data_source (source_name, source_url, download_date, sha256, verified_row_count)
    VALUES (
        'WPdx Rwanda Water Points (HDX wpdx_rwa)',
        'https://data.humdata.org/dataset/be496f2a-db8e-44eb-bd96-851e69771c63/resource/d32e3e02-0997-4dae-804e-d8e4144d151c/download/wpdx_enhanced.csv',
        DATE '2026-12-03',
        'c9539def678d8641dcc0cfac3bc6d3762f5a9e6584e953ac091cc389a3bcf959',
        6114
    );

    -- 7. Three Demo Accounts marked TEST_DATA (Citizen and Technician in Rulindo; Admin national)
    SELECT district_id INTO v_dist_rulindo FROM district WHERE district_name = 'Rulindo';

    v_hash_cit  := hash_demo_password(v_pwd_citizen);
    v_hash_tech := hash_demo_password(v_pwd_tech);
    v_hash_adm  := hash_demo_password(v_pwd_admin);

    INSERT INTO app_user (role_id, district_id, full_name, email, password_hash, is_active, data_origin)
    VALUES (
        v_role_cit,
        v_dist_rulindo,
        'Demo Citizen (Rulindo)',
        'citizen.demo@aquatrack.test',
        v_hash_cit,
        'Y',
        'TEST_DATA'
    );

    INSERT INTO app_user (role_id, district_id, full_name, email, password_hash, is_active, data_origin)
    VALUES (
        v_role_tech,
        v_dist_rulindo,
        'Demo Technician (Rulindo)',
        'tech.demo@aquatrack.test',
        v_hash_tech,
        'Y',
        'TEST_DATA'
    );

    INSERT INTO app_user (role_id, district_id, full_name, email, password_hash, is_active, data_origin)
    VALUES (
        v_role_adm,
        NULL,
        'Demo Administrator',
        'admin.demo@aquatrack.test',
        v_hash_adm,
        'Y',
        'TEST_DATA'
    );

    COMMIT;
    DBMS_OUTPUT.PUT_LINE('Seed data committed successfully.');
END;
/

SELECT 'PROVINCE' AS tbl, COUNT(*) AS row_cnt FROM province
UNION ALL SELECT 'DISTRICT', COUNT(*) FROM district
UNION ALL SELECT 'WATER_SOURCE_TYPE', COUNT(*) FROM water_source_type
UNION ALL SELECT 'FUNCTIONALITY_STATUS', COUNT(*) FROM functionality_status
UNION ALL SELECT 'ROLE', COUNT(*) FROM role
UNION ALL SELECT 'DATA_SOURCE', COUNT(*) FROM data_source
UNION ALL SELECT 'APP_USER (TEST_DATA)', COUNT(*) FROM app_user WHERE data_origin = 'TEST_DATA';

SELECT u.user_id, r.role_code, d.district_name, u.email, u.is_active, u.data_origin
FROM app_user u
JOIN role r ON r.role_id = u.role_id
LEFT JOIN district d ON d.district_id = u.district_id
ORDER BY u.user_id;
