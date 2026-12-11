CREATE OR REPLACE PROCEDURE transfer_player (
    p_player_id   IN NUMBER,
    p_new_club_id IN NUMBER
) IS
    v_current_club_id  NUMBER;
    v_age              NUMBER;
    v_status           VARCHAR2(30);
    v_window_open      NUMBER;
    v_club_exists      NUMBER;
BEGIN
    -- Check 1: Is a Transfer Window currently open?
    SELECT COUNT(*)
    INTO v_window_open
    FROM transfer_windows
    WHERE is_active = 'Y'
      AND TRUNC(SYSDATE) BETWEEN start_date AND end_date;

    IF v_window_open = 0 THEN
        log_transfer_attempt(p_player_id, NULL, p_new_club_id, 'BLOCKED', 'Transfer window is closed.');
        RAISE_APPLICATION_ERROR(-20101, 'TRANSFER BLOCKED: No active transfer window is currently open.');
    END IF;

    -- Check 2: Verify target club exists
    SELECT COUNT(*) INTO v_club_exists FROM clubs WHERE club_id = p_new_club_id;
    IF v_club_exists = 0 THEN
        log_transfer_attempt(p_player_id, NULL, p_new_club_id, 'BLOCKED', 'Invalid destination club_id.');
        RAISE_APPLICATION_ERROR(-20102, 'TRANSFER BLOCKED: Destination club does not exist.');
    END IF;

    -- Fetch player details from PLAYER table
    SELECT club_id, FLOOR(MONTHS_BETWEEN(SYSDATE, date_of_birth) / 12), status
    INTO v_current_club_id, v_age, v_status
    FROM player
    WHERE player_id = p_player_id;

    -- Check 3: Prevent self-transfer (same club)
    IF v_current_club_id = p_new_club_id THEN
        log_transfer_attempt(p_player_id, v_current_club_id, p_new_club_id, 'BLOCKED', 'Player already registered at destination club.');
        RAISE_APPLICATION_ERROR(-20103, 'TRANSFER BLOCKED: Player is already registered at this club.');
    END IF;

    -- Check 4: Age-Eligibility Fraud Guard (16+ domestic; 18+ for international guest clubs 17 & 18)
    IF v_age < 16 THEN
        log_transfer_attempt(p_player_id, v_current_club_id, p_new_club_id, 'BLOCKED', 'Under-age eligibility violation (Age: ' || v_age || ').');
        RAISE_APPLICATION_ERROR(-20104, 'FRAUD ALERT: Player is under 16 (' || v_age || ' yrs) and ineligible for senior Premier League transfer.');
    ELSIF v_age < 18 AND p_new_club_id IN (17, 18) THEN
        log_transfer_attempt(p_player_id, v_current_club_id, p_new_club_id, 'BLOCKED', 'FIFA Art. 19 minor international transfer restriction (Age: ' || v_age || ').');
        RAISE_APPLICATION_ERROR(-20105, 'FIFA ART. 19 BLOCK: Players under 18 cannot transfer to international guest clubs.');
    END IF;

    -- Check 5: Block suspended or banned players
    IF UPPER(v_status) IN ('SUSPENDED', 'BANNED') THEN
        log_transfer_attempt(p_player_id, v_current_club_id, p_new_club_id, 'BLOCKED', 'Player status is ' || v_status || '.');
        RAISE_APPLICATION_ERROR(-20106, 'TRANSFER BLOCKED: Cannot transfer a ' || v_status || ' player.');
    END IF;

    -- All checks passed -> Execute Transfer
    UPDATE player
    SET club_id = p_new_club_id
    WHERE player_id = p_player_id;

    log_transfer_attempt(p_player_id, v_current_club_id, p_new_club_id, 'APPROVED', 'All eligibility and window checks passed.');
    COMMIT;

    DBMS_OUTPUT.PUT_LINE('TRANSFER APPROVED: Player ' || p_player_id || ' moved from Club ' || v_current_club_id || ' to Club ' || p_new_club_id || '.');
EXCEPTION
    WHEN NO_DATA_FOUND THEN
        log_transfer_attempt(p_player_id, NULL, p_new_club_id, 'BLOCKED', 'Player ID not found.');
        RAISE_APPLICATION_ERROR(-20107, 'TRANSFER BLOCKED: Player ID ' || p_player_id || ' does not exist.');
END;
/






SET SERVEROUTPUT ON;
EXEC transfer_player(1, 2);
EXEC transfer_player(1, 2);
SELECT * FROM transfer_audit_log ORDER BY audit_id DESC;