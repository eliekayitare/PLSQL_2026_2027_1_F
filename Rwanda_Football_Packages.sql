CREATE OR REPLACE PACKAGE rpl_system_pkg AS

    -- Custom Exceptions
    e_inactive_user      EXCEPTION;
    e_unauthorized_role  EXCEPTION;
    e_delete_revoked     EXCEPTION;
    e_squad_cap_exceeded EXCEPTION;
    e_age_fraud          EXCEPTION;

    PRAGMA EXCEPTION_INIT(e_inactive_user,      -20010);
    PRAGMA EXCEPTION_INIT(e_unauthorized_role,  -20011);
    PRAGMA EXCEPTION_INIT(e_delete_revoked,     -20012);
    PRAGMA EXCEPTION_INIT(e_squad_cap_exceeded, -20013);
    PRAGMA EXCEPTION_INIT(e_age_fraud,          -20014);

    -- Procedures for User Actions
    PROCEDURE register_player(
        p_username    IN VARCHAR2,
        p_club_id     IN NUMBER,
        p_national_id IN VARCHAR2,
        p_full_name   IN VARCHAR2,
        p_dob         IN DATE
    );

    PROCEDURE log_match_event(
        p_username   IN VARCHAR2,
        p_match_id   IN NUMBER,
        p_player_id  IN NUMBER,
        p_event_type IN VARCHAR2,
        p_minute     IN NUMBER
    );

    PROCEDURE delete_match_event(
        p_username IN VARCHAR2,
        p_event_id IN NUMBER
    );

    PROCEDURE buy_ticket(
        p_username  IN VARCHAR2,
        p_match_id  IN NUMBER,
        p_fan_nid   IN VARCHAR2,
        p_price_rwf IN NUMBER,
        p_tier      IN VARCHAR2
    );

    PROCEDURE complete_match(
        p_username   IN VARCHAR2,
        p_match_id   IN NUMBER,
        p_home_goals IN NUMBER,
        p_away_goals IN NUMBER
    );

    -- Function for Analytics
    FUNCTION get_player_goals(p_player_id IN NUMBER) RETURN NUMBER;

END rpl_system_pkg;
/







CREATE OR REPLACE PACKAGE BODY rpl_system_pkg AS

    -- Internal Helper: Verify User Status & Role
    FUNCTION verify_user(p_username IN VARCHAR2) RETURN VARCHAR2 IS
        v_role   system_users.role%TYPE;
        v_status system_users.status%TYPE;
    BEGIN
        SELECT role, status INTO v_role, v_status
        FROM system_users
        WHERE username = p_username;

        IF v_status != 'ACTIVE' THEN
            RAISE_APPLICATION_ERROR(-20010, 'ACCESS DENIED: Account "' || p_username || '" is INACTIVE.');
        END IF;

        RETURN v_role;
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            RAISE_APPLICATION_ERROR(-20011, 'ACCESS DENIED: Unknown user "' || p_username || '".');
    END verify_user;

    -- Internal Helper: Mandatory Audit Trail
    PROCEDURE write_audit(
        p_table_name  IN VARCHAR2,
        p_action_type IN VARCHAR2,
        p_record_id   IN NUMBER,
        p_old_val     IN VARCHAR2,
        p_new_val     IN VARCHAR2,
        p_changed_by  IN VARCHAR2
    ) IS
    BEGIN
        INSERT INTO audit_history_log (table_name, action_type, record_id, old_value, new_value, changed_by)
        VALUES (p_table_name, p_action_type, p_record_id, p_old_val, p_new_val, p_changed_by);
    END write_audit;

    -- 1. Register Player (Checks Role, Age >= 16, and 30-Player Squad Cap)
    PROCEDURE register_player(
        p_username    IN VARCHAR2,
        p_club_id     IN NUMBER,
        p_national_id IN VARCHAR2,
        p_full_name   IN VARCHAR2,
        p_dob         IN DATE
    ) IS
        v_role         VARCHAR2(20);
        v_active_count NUMBER;
        v_age_years    NUMBER;
        v_new_id       NUMBER;
    BEGIN
        v_role := verify_user(p_username);

        IF v_role NOT IN ('ADMIN', 'OFFICER') THEN
            RAISE_APPLICATION_ERROR(-20011, 'UNAUTHORIZED: Only ADMIN or OFFICER can register players.');
        END IF;

        -- Age-Eligibility Fraud Check (Must be at least 16 years old)
        v_age_years := FLOOR(MONTHS_BETWEEN(SYSDATE, p_dob) / 12);
        IF v_age_years < 16 THEN
            RAISE_APPLICATION_ERROR(-20014, 'AGE ELIGIBILITY VIOLATION: Player is ' || v_age_years || ' years old. Minimum age is 16.');
        END IF;

        -- Squad Roster Cap (Max 30 active players)
        SELECT COUNT(*) INTO v_active_count
        FROM player
        WHERE club_id = p_club_id AND status = 'ACTIVE';

        IF v_active_count >= 30 THEN
            RAISE_APPLICATION_ERROR(-20013, 'SQUAD CAP REACHED: Club ID ' || p_club_id || ' already has 30 active players.');
        END IF;

        INSERT INTO player (club_id, national_id, full_name, date_of_birth, status)
        VALUES (p_club_id, p_national_id, p_full_name, p_dob, 'ACTIVE')
        RETURNING player_id INTO v_new_id;

        write_audit('PLAYER', 'INSERT', v_new_id, NULL, p_full_name || ' (Club ' || p_club_id || ')', p_username);
        COMMIT;
        DBMS_OUTPUT.PUT_LINE('SUCCESS: Player ' || p_full_name || ' registered with ID ' || v_new_id);
    END register_player;

    -- 2. Log Match Event (Triggers 1 & 2 fire automatically on this insert)
    PROCEDURE log_match_event(
        p_username   IN VARCHAR2,
        p_match_id   IN NUMBER,
        p_player_id  IN NUMBER,
        p_event_type IN VARCHAR2,
        p_minute     IN NUMBER
    ) IS
        v_role   VARCHAR2(20);
        v_new_id NUMBER;
    BEGIN
        v_role := verify_user(p_username);

        IF v_role NOT IN ('ADMIN', 'OFFICER') THEN
            RAISE_APPLICATION_ERROR(-20011, 'UNAUTHORIZED: Only ADMIN or OFFICER can log match events.');
        END IF;

        INSERT INTO match_events (match_id, player_id, event_type, minute_played)
        VALUES (p_match_id, p_player_id, UPPER(p_event_type), p_minute)
        RETURNING event_id INTO v_new_id;

        write_audit('MATCH_EVENTS', 'INSERT', v_new_id, NULL, p_event_type || ' at min ' || p_minute, p_username);
        COMMIT;
        DBMS_OUTPUT.PUT_LINE('SUCCESS: Event logged (ID ' || v_new_id || ').');
    END log_match_event;

    -- 3. Delete Match Event (Strictly Revoked for OFFICER; ADMIN only)
    PROCEDURE delete_match_event(
        p_username IN VARCHAR2,
        p_event_id IN NUMBER
    ) IS
        v_role VARCHAR2(20);
    BEGIN
        v_role := verify_user(p_username);

        IF v_role = 'OFFICER' THEN
            RAISE_APPLICATION_ERROR(-20012, 'DELETE REVOKED: Club Officers are strictly prohibited from deleting match events.');
        ELSIF v_role != 'ADMIN' THEN
            RAISE_APPLICATION_ERROR(-20011, 'UNAUTHORIZED: Only FERWAFA ADMIN can delete match events.');
        END IF;

        DELETE FROM match_events WHERE event_id = p_event_id;
        write_audit('MATCH_EVENTS', 'DELETE', p_event_id, 'Deleted Event ID ' || p_event_id, NULL, p_username);
        COMMIT;
        DBMS_OUTPUT.PUT_LINE('SUCCESS: Event ID ' || p_event_id || ' deleted by ADMIN.');
    END delete_match_event;

    -- 4. Buy Ticket (Trigger 3 capacity lock fires automatically)
    PROCEDURE buy_ticket(
        p_username  IN VARCHAR2,
        p_match_id  IN NUMBER,
        p_fan_nid   IN VARCHAR2,
        p_price_rwf IN NUMBER,
        p_tier      IN VARCHAR2
    ) IS
        v_role   VARCHAR2(20);
        v_new_id NUMBER;
    BEGIN
        v_role := verify_user(p_username); -- Any ACTIVE role (CITIZEN, OFFICER, ADMIN) can buy

        INSERT INTO ticket_sales (match_id, fan_national_id, price_rwf, tier)
        VALUES (p_match_id, p_fan_nid, p_price_rwf, UPPER(p_tier))
        RETURNING ticket_id INTO v_new_id;

        write_audit('TICKET_SALES', 'INSERT', v_new_id, NULL, p_tier || ' - ' || p_price_rwf || ' RWF', p_username);
        COMMIT;
        DBMS_OUTPUT.PUT_LINE('SUCCESS: Ticket ID ' || v_new_id || ' purchased.');
    END buy_ticket;

    -- 5. Complete Match (Trigger 4 auto-awards league points)
    PROCEDURE complete_match(
        p_username   IN VARCHAR2,
        p_match_id   IN NUMBER,
        p_home_goals IN NUMBER,
        p_away_goals IN NUMBER
    ) IS
        v_role VARCHAR2(20);
    BEGIN
        v_role := verify_user(p_username);

        IF v_role NOT IN ('ADMIN', 'OFFICER') THEN
            RAISE_APPLICATION_ERROR(-20011, 'UNAUTHORIZED: Only ADMIN or OFFICER can complete matches.');
        END IF;

        UPDATE matches
        SET home_goals = p_home_goals,
            away_goals = p_away_goals,
            status     = 'COMPLETED'
        WHERE match_id = p_match_id;

        write_audit('MATCHES', 'UPDATE', p_match_id, 'SCHEDULED', 'COMPLETED (' || p_home_goals || '-' || p_away_goals || ')', p_username);
        COMMIT;
        DBMS_OUTPUT.PUT_LINE('SUCCESS: Match ' || p_match_id || ' completed. League points updated.');
    END complete_match;

    -- 6. Function: Get Total Goals for a Player
    FUNCTION get_player_goals(p_player_id IN NUMBER) RETURN NUMBER IS
        v_goals NUMBER;
    BEGIN
        SELECT COUNT(*) INTO v_goals
        FROM match_events
        WHERE player_id = p_player_id AND event_type = 'GOAL';
        RETURN v_goals;
    END get_player_goals;

END rpl_system_pkg;
/



