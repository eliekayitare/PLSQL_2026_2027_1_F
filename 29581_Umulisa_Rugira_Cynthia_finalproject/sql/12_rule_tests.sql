-- 12_rule_tests.sql   RUN AS: lf_app  (after 11_demo_flow.sql so a returned item exists)
-- Every test must print PASS: the system refuses the wrong action with the right error.
SET SERVEROUTPUT ON SIZE UNLIMITED
DECLARE
  l_air NUMBER; l_city VARCHAR2(60); l_other_city VARCHAR2(60); l_cat VARCHAR2(60); l_other_cat VARCHAR2(60);
  l_item found_items%ROWTYPE; l_report NUMBER; l_match NUMBER; l_claim NUMBER;
  l_ret_match NUMBER; l_ret_pass NUMBER; l_ret_item NUMBER;

  PROCEDURE expect_error(p_label VARCHAR2, p_block VARCHAR2, p_code NUMBER) IS
  BEGIN
    EXECUTE IMMEDIATE p_block;
    DBMS_OUTPUT.PUT_LINE('FAIL  ' || p_label || '  (no error was raised)');
  EXCEPTION WHEN OTHERS THEN
    IF SQLCODE = p_code THEN
      DBMS_OUTPUT.PUT_LINE('PASS  ' || p_label);
      DBMS_OUTPUT.PUT_LINE('        message: ' || SUBSTR(SQLERRM, 1, 160));
    ELSE
      DBMS_OUTPUT.PUT_LINE('FAIL  ' || p_label || '  expected ' || p_code || ' but got ' || SQLCODE || ': ' || SUBSTR(SQLERRM, 1, 120));
    END IF;
  END expect_error;
BEGIN
  SELECT u.airport_id, a.city_name INTO l_air, l_city
    FROM app_users u JOIN airports a ON a.airport_id = u.airport_id WHERE u.username = 'officer1';
  SELECT city_name INTO l_other_city FROM airports WHERE airport_id <> l_air FETCH FIRST 1 ROW ONLY;
  SELECT * INTO l_item FROM (
    SELECT f.* FROM found_items f WHERE f.airport_id = l_air AND f.status = 'IN_STORAGE'
       AND pkg_items.is_costly(f.category_id, f.description) = 'N' ORDER BY f.date_found DESC, f.item_id) WHERE ROWNUM = 1;
  SELECT category_name INTO l_cat FROM item_categories WHERE category_id = l_item.category_id;
  SELECT category_name INTO l_other_cat FROM item_categories WHERE category_id <> l_item.category_id FETCH FIRST 1 ROW ONLY;

  DBMS_OUTPUT.PUT_LINE('===== ACCESS RULES =====');
  pkg_security.logout;
  expect_error('Not logged in cannot search', 'BEGIN pkg_items.search_items; END;', -20010);
  expect_error('Inactive account cannot log in', 'BEGIN pkg_security.login(''passenger3''); END;', -20011);
  pkg_security.login('passenger1');
  expect_error('Passenger cannot record found items (role check)',
    'BEGIN pkg_items.record_found_item(''T-1'', SYSDATE, ''' || l_city || ''', ''Domestic'', ''' || l_cat || ''', ''x''); END;', -20012);
  expect_error('Passenger cannot run admin actions', 'BEGIN pkg_admin.show_history; END;', -20012);

  DBMS_OUTPUT.PUT_LINE('===== RULE 1: valid data =====');
  expect_error('Lost date in the future is refused',
    'BEGIN pkg_lost.report_lost_item(''' || l_city || ''', ''' || l_cat || ''', SYSDATE + 10, ''Domestic'', ''x''); END;', -20001);
  pkg_security.login('officer1');
  expect_error('Found date in the future is refused',
    'BEGIN pkg_items.record_found_item(''T-2'', SYSDATE + 10, ''' || l_city || ''', ''Domestic'', ''' || l_cat || ''', ''x''); END;', -20001);
  expect_error('Direct INSERT with future date is also refused (trigger)',
    'INSERT INTO found_items (item_code, date_found, airport_id, category_id) VALUES (''T-3'', SYSDATE + 10, ' || l_air || ', ' || l_item.category_id || ')', -20001);

  DBMS_OUTPUT.PUT_LINE('===== RULE 6: officer works only at own airport =====');
  expect_error('Officer1 cannot record an item at another airport',
    'BEGIN pkg_items.record_found_item(''T-4'', SYSDATE, ''' || l_other_city || ''', ''Domestic'', ''' || l_cat || ''', ''x''); END;', -20006);
  expect_error('Officer without an airport cannot be created (trigger)',
    'INSERT INTO app_users (username, full_name, role_id) SELECT ''bad_officer'', ''Bad'', role_id FROM roles WHERE role_name = ''OFFICER''', -20006);

  DBMS_OUTPUT.PUT_LINE('===== RULE 2: match must fit =====');
  pkg_security.login('passenger1');
  pkg_lost.report_lost_item(l_city, l_other_cat, TRUNC(SYSDATE) - 30, NULL, 'Test: different category');
  SELECT MAX(report_id) INTO l_report FROM lost_reports WHERE passenger_id = pkg_security.current_user_id;
  pkg_security.login('officer1');
  expect_error('Different category cannot be matched',
    'BEGIN pkg_matches.propose_match(' || l_report || ', ' || l_item.item_id || '); END;', -20002);

  DBMS_OUTPUT.PUT_LINE('===== RULE 3: returned items are closed =====');
  BEGIN
    SELECT m.match_id, c.passenger_id, m.item_id INTO l_ret_match, l_ret_pass, l_ret_item
      FROM claims c JOIN matches m ON m.match_id = c.match_id WHERE c.status = 'COLLECTED' FETCH FIRST 1 ROW ONLY;
    expect_error('No new claim on a RETURNED item (trigger)',
      'INSERT INTO claims (match_id, passenger_id) VALUES (' || l_ret_match || ', ' || l_ret_pass || ')', -20003);
    expect_error('No new match on a RETURNED item (trigger)',
      'INSERT INTO matches (report_id, item_id, officer_id) VALUES (' || l_report || ', ' || l_ret_item || ', ' || pkg_security.current_user_id || ')', -20003);
  EXCEPTION WHEN NO_DATA_FOUND THEN
    DBMS_OUTPUT.PUT_LINE('SKIPPED rule 3 tests: run 11_demo_flow.sql first.');
  END;

  DBMS_OUTPUT.PUT_LINE('===== RULE 7: items for disposal are closed =====');
  pkg_security.login('passenger1');
  pkg_lost.report_lost_item(l_city, l_cat, l_item.date_found - 1, l_item.terminal, 'Test: disposal');
  SELECT MAX(report_id) INTO l_report FROM lost_reports WHERE passenger_id = pkg_security.current_user_id;
  pkg_security.login('officer1');
  UPDATE found_items SET status = 'FOR_DISPOSAL' WHERE item_id = l_item.item_id;
  expect_error('FOR_DISPOSAL item cannot be matched',
    'BEGIN pkg_matches.propose_match(' || l_report || ', ' || l_item.item_id || '); END;', -20007);
  UPDATE found_items SET status = 'IN_STORAGE' WHERE item_id = l_item.item_id;   -- undo the test change
  COMMIT;

  DBMS_OUTPUT.PUT_LINE('===== RULE 5: costly items need an ADMIN =====');
  BEGIN
    SELECT * INTO l_item FROM (
      SELECT f.* FROM found_items f WHERE f.airport_id = l_air AND f.status = 'IN_STORAGE'
         AND pkg_items.is_costly(f.category_id, f.description) = 'Y' ORDER BY f.date_found DESC, f.item_id) WHERE ROWNUM = 1;
    SELECT category_name INTO l_cat FROM item_categories WHERE category_id = l_item.category_id;
    pkg_security.login('passenger1');
    pkg_lost.report_lost_item(l_city, l_cat, l_item.date_found - 1, l_item.terminal, 'Costly test');
    SELECT MAX(report_id) INTO l_report FROM lost_reports WHERE passenger_id = pkg_security.current_user_id;
    pkg_security.login('officer1');
    pkg_matches.propose_match(l_report, l_item.item_id);
    SELECT MAX(match_id) INTO l_match FROM matches WHERE report_id = l_report;
    pkg_matches.confirm_match(l_match);
    pkg_security.login('passenger1');
    pkg_claims.request_claim(l_match, 'PASSPORT');
    SELECT MAX(claim_id) INTO l_claim FROM claims WHERE passenger_id = pkg_security.current_user_id;
    pkg_security.login('officer1');
    expect_error('Officer cannot approve a costly item',
      'BEGIN pkg_claims.approve_claim(' || l_claim || '); END;', -20005);
    pkg_security.login('admin');
    pkg_claims.approve_claim(l_claim);
    DBMS_OUTPUT.PUT_LINE('PASS  Admin CAN approve the costly item');
  EXCEPTION WHEN NO_DATA_FOUND THEN
    DBMS_OUTPUT.PUT_LINE('SKIPPED rule 5 test: no costly item in storage at ' || l_city);
  END;
  pkg_security.logout;
END;
/
