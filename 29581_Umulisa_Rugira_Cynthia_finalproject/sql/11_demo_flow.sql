-- 11_demo_flow.sql   RUN AS: lf_app
-- The complete story in one script (use it for the video):
--   passenger reports loss -> officer finds candidates -> proposes -> passenger is notified ->
--   officer confirms -> passenger claims (forgets ID) -> officer is BLOCKED (rule 4) ->
--   passenger adds ID -> officer approves -> item handed over -> admin reads the history.
SET SERVEROUTPUT ON SIZE UNLIMITED
DECLARE
  l_airport NUMBER; l_city VARCHAR2(60); l_cat VARCHAR2(60);
  l_item found_items%ROWTYPE; l_report NUMBER; l_match NUMBER; l_claim NUMBER;
  PROCEDURE step(p_text VARCHAR2) IS BEGIN DBMS_OUTPUT.PUT_LINE(CHR(10) || '### ' || p_text); END;
BEGIN
  -- choose a recent, NOT costly item at officer1's airport
  SELECT u.airport_id, a.city_name INTO l_airport, l_city
    FROM app_users u JOIN airports a ON a.airport_id = u.airport_id WHERE u.username = 'officer1';
  SELECT * INTO l_item FROM (
    SELECT f.* FROM found_items f
     WHERE f.airport_id = l_airport AND f.status = 'IN_STORAGE' AND f.terminal IS NOT NULL
       AND pkg_items.is_costly(f.category_id, f.description) = 'N'
     ORDER BY f.date_found DESC, f.item_id) WHERE ROWNUM = 1;
  SELECT category_name INTO l_cat FROM item_categories WHERE category_id = l_item.category_id;

  step('1. Passenger1 reports a lost item');
  pkg_security.login('passenger1');
  pkg_lost.report_lost_item(l_city, l_cat, l_item.date_found - 1, l_item.terminal, 'Lost: ' || l_item.description);
  SELECT MAX(report_id) INTO l_report FROM lost_reports WHERE passenger_id = pkg_security.current_user_id;

  step('2. Officer1 looks for candidates and proposes a match');
  pkg_security.login('officer1');
  pkg_matches.suggest_candidates(l_report);
  pkg_matches.propose_match(l_report, l_item.item_id);
  SELECT MAX(match_id) INTO l_match FROM matches WHERE report_id = l_report;

  step('3. Passenger1 reads the automatic notification');
  pkg_security.login('passenger1');
  pkg_notify.show_my_notifications;

  step('4. Officer1 confirms the match (trigger sets item + report to MATCHED)');
  pkg_security.login('officer1');
  pkg_matches.confirm_match(l_match);

  step('5. Passenger1 requests the claim WITHOUT an ID');
  pkg_security.login('passenger1');
  pkg_claims.request_claim(l_match);
  SELECT MAX(claim_id) INTO l_claim FROM claims WHERE passenger_id = pkg_security.current_user_id;

  step('6. Officer1 tries to approve -> RULE 4 must stop it');
  pkg_security.login('officer1');
  BEGIN
    pkg_claims.approve_claim(l_claim);
  EXCEPTION WHEN pkg_errors.e_claim_not_ready THEN
    DBMS_OUTPUT.PUT_LINE('BLOCKED (as expected): ' || SQLERRM);
  END;

  step('7. Passenger1 adds the ID type, officer1 approves and hands over the item');
  pkg_security.login('passenger1');
  pkg_claims.add_id_type(l_claim, 'NATIONAL_ID');
  pkg_security.login('officer1');
  pkg_claims.approve_claim(l_claim);
  pkg_claims.mark_collected(l_claim);

  step('8. Final state');
  FOR r IN (SELECT f.status AS item_status, rp.status AS report_status, c.status AS claim_status
              FROM claims c JOIN matches m ON m.match_id = c.match_id
              JOIN found_items f ON f.item_id = m.item_id JOIN lost_reports rp ON rp.report_id = m.report_id
             WHERE c.claim_id = l_claim) LOOP
    DBMS_OUTPUT.PUT_LINE('item=' || r.item_status || '  report=' || r.report_status || '  claim=' || r.claim_status);
  END LOOP;

  step('9. Admin reads the history (who did what, when)');
  pkg_security.login('admin');
  pkg_admin.show_history(NULL, 15);
  pkg_security.logout;
END;
/
