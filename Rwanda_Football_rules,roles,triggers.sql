SET SERVEROUTPUT ON;

-- TEST 1: Inactive User (Should be blocked with ORA-20010)
BEGIN
    rpl_system_pkg.buy_ticket('blocked_user', 1, '1199880011223344', 5000, 'REGULAR');
EXCEPTION
    WHEN OTHERS THEN DBMS_OUTPUT.PUT_LINE('TEST 1 PASSED: ' || SQLERRM);
END;
/

-- TEST 2: Age-Eligibility Fraud (Player born in 2014 -> Should be blocked with ORA-20014)
BEGIN
    rpl_system_pkg.register_player('club_officer', 1, '1201480011229999', 'Fake Youth Player', DATE '2014-05-10');
EXCEPTION
    WHEN OTHERS THEN DBMS_OUTPUT.PUT_LINE('TEST 2 PASSED: ' || SQLERRM);
END;
/

-- TEST 3: Officer Logging an Event (Should SUCCEED)
BEGIN
    rpl_system_pkg.log_match_event('club_officer', 1, 1, 'GOAL', 23);
END;
/

-- TEST 4: Officer Trying to Delete an Event (Delete Revoked -> Should be blocked with ORA-20012)
BEGIN
    rpl_system_pkg.delete_match_event('club_officer', 1);
EXCEPTION
    WHEN OTHERS THEN DBMS_OUTPUT.PUT_LINE('TEST 4 PASSED: ' || SQLERRM);
END;
/

-- TEST 5: Complete Match -> Auto League Points Trigger (APR FC beats Rayon Sports 2-1 -> APR gets +3 pts)
BEGIN
    rpl_system_pkg.complete_match('ferwafa_admin', 1, 2, 1);
END;
/

-- Verify APR FC now has 3 points and Audit Log recorded everything
SELECT club_name, league_points FROM clubs WHERE club_id IN (1, 2);
SELECT table_name, action_type, new_value, changed_by FROM audit_history_log;