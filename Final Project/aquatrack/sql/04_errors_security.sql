SET SERVEROUTPUT ON
/*
 * File:      04_errors_security.sql
 * Purpose:   Create pkg_errors (custom exceptions -20001..-20014) and pkg_security
 *            (active-user check, role enforcement, current-user context for auditing,
 *            and user account management procedures).
 * Run Order: 04 (Run in SQL Developer with F5 connected as AQUATRACK)
 * Author:    Munyurangabo Manzi Sonny (20251SEN186)
 */

CREATE OR REPLACE PACKAGE pkg_errors AS
    c_inactive_user          CONSTANT NUMBER := -20001;
    c_wrong_role             CONSTANT NUMBER := -20002;
    c_invalid_coordinates    CONSTANT NUMBER := -20003;
    c_open_request_exists    CONSTANT NUMBER := -20004;
    c_outside_district       CONSTANT NUMBER := -20005;
    c_missing_closing_note   CONSTANT NUMBER := -20006;
    c_invalid_install_year   CONSTANT NUMBER := -20007;
    c_audit_immutable        CONSTANT NUMBER := -20008;
    c_point_not_found        CONSTANT NUMBER := -20009;
    c_user_not_found         CONSTANT NUMBER := -20010;
    c_load_already_processed CONSTANT NUMBER := -20011;
    c_invalid_risk_score     CONSTANT NUMBER := -20012;
    c_request_not_open       CONSTANT NUMBER := -20013;
    c_imported_row_locked    CONSTANT NUMBER := -20014;

    ex_inactive_user          EXCEPTION;
    ex_wrong_role             EXCEPTION;
    ex_invalid_coordinates    EXCEPTION;
    ex_open_request_exists    EXCEPTION;
    ex_outside_district       EXCEPTION;
    ex_missing_closing_note   EXCEPTION;
    ex_invalid_install_year   EXCEPTION;
    ex_audit_immutable        EXCEPTION;
    ex_point_not_found        EXCEPTION;
    ex_user_not_found         EXCEPTION;
    ex_load_already_processed EXCEPTION;
    ex_invalid_risk_score     EXCEPTION;
    ex_request_not_open       EXCEPTION;
    ex_imported_row_locked    EXCEPTION;

    PRAGMA EXCEPTION_INIT(ex_inactive_user, -20001);
    PRAGMA EXCEPTION_INIT(ex_wrong_role, -20002);
    PRAGMA EXCEPTION_INIT(ex_invalid_coordinates, -20003);
    PRAGMA EXCEPTION_INIT(ex_open_request_exists, -20004);
    PRAGMA EXCEPTION_INIT(ex_outside_district, -20005);
    PRAGMA EXCEPTION_INIT(ex_missing_closing_note, -20006);
    PRAGMA EXCEPTION_INIT(ex_invalid_install_year, -20007);
    PRAGMA EXCEPTION_INIT(ex_audit_immutable, -20008);
    PRAGMA EXCEPTION_INIT(ex_point_not_found, -20009);
    PRAGMA EXCEPTION_INIT(ex_user_not_found, -20010);
    PRAGMA EXCEPTION_INIT(ex_load_already_processed, -20011);
    PRAGMA EXCEPTION_INIT(ex_invalid_risk_score, -20012);
    PRAGMA EXCEPTION_INIT(ex_request_not_open, -20013);
    PRAGMA EXCEPTION_INIT(ex_imported_row_locked, -20014);

    FUNCTION f_message(p_code IN NUMBER) RETURN VARCHAR2;
    PROCEDURE raise_error(p_code IN NUMBER, p_detail IN VARCHAR2 DEFAULT NULL);
END pkg_errors;
/

CREATE OR REPLACE PACKAGE BODY pkg_errors AS
    FUNCTION f_message(p_code IN NUMBER) RETURN VARCHAR2 IS
    BEGIN
        RETURN CASE p_code
            WHEN c_inactive_user          THEN 'Your account is inactive. Contact an administrator.'
            WHEN c_wrong_role             THEN 'Your role cannot perform this action.'
            WHEN c_invalid_coordinates    THEN 'The coordinates are outside Rwanda.'
            WHEN c_open_request_exists    THEN 'This water point already has an open request.'
            WHEN c_outside_district       THEN 'This action is only allowed inside your district.'
            WHEN c_missing_closing_note   THEN 'A closing note of at least 10 characters is required.'
            WHEN c_invalid_install_year   THEN 'The install year must be between 1950 and the current year.'
            WHEN c_audit_immutable        THEN 'Audit records cannot be changed or deleted.'
            WHEN c_point_not_found        THEN 'That water point does not exist.'
            WHEN c_user_not_found         THEN 'That user does not exist.'
            WHEN c_load_already_processed THEN 'This load run has already been processed.'
            WHEN c_invalid_risk_score     THEN 'The risk score must be between 0 and 1.'
            WHEN c_request_not_open       THEN 'This request is not in a state that allows this action.'
            WHEN c_imported_row_locked    THEN 'Imported WPdx records cannot be changed from the application.'
            ELSE 'An unexpected application rule error occurred.'
        END;
    END f_message;

    PROCEDURE raise_error(p_code IN NUMBER, p_detail IN VARCHAR2 DEFAULT NULL) IS
        v_msg VARCHAR2(500);
    BEGIN
        v_msg := f_message(p_code);
        IF p_detail IS NOT NULL AND LENGTH(TRIM(p_detail)) > 0 THEN
            v_msg := v_msg || ' (' || SUBSTR(TRIM(p_detail), 1, 200) || ')';
        END IF;
        RAISE_APPLICATION_ERROR(p_code, v_msg);
    END raise_error;
END pkg_errors;
/

CREATE OR REPLACE PACKAGE pkg_security AS
    PROCEDURE set_current_user(p_user_id IN NUMBER);
    FUNCTION f_current_user_id RETURN NUMBER;
    FUNCTION f_role_code(p_user_id IN NUMBER) RETURN VARCHAR2;
    FUNCTION f_user_district(p_user_id IN NUMBER) RETURN NUMBER;
    PROCEDURE assert_active(p_user_id IN NUMBER);
    PROCEDURE assert_role(p_user_id IN NUMBER, p_allowed_roles IN VARCHAR2);

    PROCEDURE get_login_account(
        p_email         IN  VARCHAR2,
        p_user_id       OUT NUMBER,
        p_role_code     OUT VARCHAR2,
        p_district_id   OUT NUMBER,
        p_district_name OUT VARCHAR2,
        p_full_name     OUT VARCHAR2,
        p_password_hash OUT VARCHAR2,
        p_is_active     OUT CHAR,
        p_data_origin   OUT VARCHAR2
    );

    PROCEDURE set_user_active(
        p_admin_id       IN NUMBER,
        p_target_user_id IN NUMBER,
        p_is_active      IN CHAR
    );

    PROCEDURE create_user(
        p_admin_id      IN  NUMBER,
        p_role_code     IN  VARCHAR2,
        p_district_id   IN  NUMBER,
        p_full_name     IN  VARCHAR2,
        p_email         IN  VARCHAR2,
        p_password_hash IN  VARCHAR2,
        p_data_origin   IN  VARCHAR2 DEFAULT 'APP_SUBMISSION',
        p_user_id       OUT NUMBER
    );
END pkg_security;
/

CREATE OR REPLACE PACKAGE BODY pkg_security AS
    g_current_user_id NUMBER;

    PROCEDURE set_current_user(p_user_id IN NUMBER) IS
    BEGIN
        g_current_user_id := p_user_id;
    END set_current_user;

    FUNCTION f_current_user_id RETURN NUMBER IS
    BEGIN
        RETURN g_current_user_id;
    END f_current_user_id;

    FUNCTION f_role_code(p_user_id IN NUMBER) RETURN VARCHAR2 IS
        v_role_code role.role_code%TYPE;
    BEGIN
        SELECT r.role_code
          INTO v_role_code
          FROM app_user u
          JOIN role r ON r.role_id = u.role_id
         WHERE u.user_id = p_user_id;
        RETURN v_role_code;
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            pkg_errors.raise_error(pkg_errors.c_user_not_found);
            RETURN NULL;
    END f_role_code;

    FUNCTION f_user_district(p_user_id IN NUMBER) RETURN NUMBER IS
        v_district_id app_user.district_id%TYPE;
    BEGIN
        SELECT district_id
          INTO v_district_id
          FROM app_user
         WHERE user_id = p_user_id;
        RETURN v_district_id;
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            pkg_errors.raise_error(pkg_errors.c_user_not_found);
            RETURN NULL;
    END f_user_district;

    PROCEDURE assert_active(p_user_id IN NUMBER) IS
        v_is_active app_user.is_active%TYPE;
    BEGIN
        IF p_user_id IS NULL THEN
            pkg_errors.raise_error(pkg_errors.c_user_not_found);
        END IF;

        SELECT is_active
          INTO v_is_active
          FROM app_user
         WHERE user_id = p_user_id;

        IF v_is_active <> 'Y' THEN
            pkg_errors.raise_error(pkg_errors.c_inactive_user);
        END IF;
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            pkg_errors.raise_error(pkg_errors.c_user_not_found);
    END assert_active;

    PROCEDURE assert_role(p_user_id IN NUMBER, p_allowed_roles IN VARCHAR2) IS
        v_role_code VARCHAR2(30);
        v_needle    VARCHAR2(40);
        v_haystack  VARCHAR2(200);
    BEGIN
        v_role_code := UPPER(TRIM(f_role_code(p_user_id)));
        v_needle    := ',' || v_role_code || ',';
        v_haystack  := ',' || UPPER(REPLACE(p_allowed_roles, ' ', '')) || ',';

        IF INSTR(v_haystack, v_needle) = 0 THEN
            pkg_errors.raise_error(pkg_errors.c_wrong_role);
        END IF;
    END assert_role;

    PROCEDURE get_login_account(
        p_email         IN  VARCHAR2,
        p_user_id       OUT NUMBER,
        p_role_code     OUT VARCHAR2,
        p_district_id   OUT NUMBER,
        p_district_name OUT VARCHAR2,
        p_full_name     OUT VARCHAR2,
        p_password_hash OUT VARCHAR2,
        p_is_active     OUT CHAR,
        p_data_origin   OUT VARCHAR2
    ) IS
    BEGIN
        SELECT u.user_id,
               r.role_code,
               u.district_id,
               d.district_name,
               u.full_name,
               u.password_hash,
               u.is_active,
               u.data_origin
          INTO p_user_id,
               p_role_code,
               p_district_id,
               p_district_name,
               p_full_name,
               p_password_hash,
               p_is_active,
               p_data_origin
          FROM app_user u
          JOIN role r ON r.role_id = u.role_id
          LEFT JOIN district d ON d.district_id = u.district_id
         WHERE LOWER(u.email) = LOWER(TRIM(p_email));
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            pkg_errors.raise_error(pkg_errors.c_user_not_found);
    END get_login_account;

    PROCEDURE set_user_active(
        p_admin_id       IN NUMBER,
        p_target_user_id IN NUMBER,
        p_is_active      IN CHAR
    ) IS
        v_flag CHAR(1);
    BEGIN
        set_current_user(p_admin_id);
        assert_active(p_admin_id);
        assert_role(p_admin_id, 'ADMIN');

        v_flag := UPPER(TRIM(p_is_active));
        IF v_flag NOT IN ('Y', 'N') THEN
            pkg_errors.raise_error(pkg_errors.c_wrong_role, 'is_active must be Y or N');
        END IF;

        UPDATE app_user
           SET is_active = v_flag
         WHERE user_id = p_target_user_id;

        IF SQL%ROWCOUNT = 0 THEN
            pkg_errors.raise_error(pkg_errors.c_user_not_found);
        END IF;
    END set_user_active;

    PROCEDURE create_user(
        p_admin_id      IN  NUMBER,
        p_role_code     IN  VARCHAR2,
        p_district_id   IN  NUMBER,
        p_full_name     IN  VARCHAR2,
        p_email         IN  VARCHAR2,
        p_password_hash IN  VARCHAR2,
        p_data_origin   IN  VARCHAR2 DEFAULT 'APP_SUBMISSION',
        p_user_id       OUT NUMBER
    ) IS
        v_role_id role.role_id%TYPE;
        v_origin  VARCHAR2(20);
    BEGIN
        set_current_user(p_admin_id);
        assert_active(p_admin_id);
        assert_role(p_admin_id, 'ADMIN');

        SELECT role_id
          INTO v_role_id
          FROM role
         WHERE role_code = UPPER(TRIM(p_role_code));

        v_origin := UPPER(TRIM(p_data_origin));
        IF v_origin NOT IN ('APP_SUBMISSION', 'TEST_DATA') THEN
            v_origin := 'APP_SUBMISSION';
        END IF;

        INSERT INTO app_user (
            role_id, district_id, full_name, email, password_hash, is_active, data_origin
        ) VALUES (
            v_role_id, p_district_id, TRIM(p_full_name), LOWER(TRIM(p_email)),
            p_password_hash, 'Y', v_origin
        )
        RETURNING user_id INTO p_user_id;
    END create_user;
END pkg_security;
/

GRANT EXECUTE ON pkg_errors TO aquatrack_app;
GRANT EXECUTE ON pkg_security TO aquatrack_app;

SELECT object_name, object_type, status
FROM user_objects
WHERE object_name IN ('PKG_ERRORS', 'PKG_SECURITY')
ORDER BY object_name, object_type;
