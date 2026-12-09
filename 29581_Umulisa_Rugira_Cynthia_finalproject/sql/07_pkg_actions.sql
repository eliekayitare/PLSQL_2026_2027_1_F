-- 07_pkg_actions.sql   RUN AS: lf_app
-- One procedure per user action: notifications, lost reports, matches, claims.
-- Every procedure: (1) checks login + active + role, (2) checks rules, (3) prints a clear result.
-- Rules 2, 3, 7 (and 1 for items) are ALSO enforced by triggers, so direct INSERT/UPDATE cannot skip them.

CREATE OR REPLACE PACKAGE pkg_notify AS
  PROCEDURE add_note(p_user_id NUMBER, p_message VARCHAR2);
  PROCEDURE notify_admins(p_message VARCHAR2);
  PROCEDURE show_my_notifications;
END pkg_notify;
/
CREATE OR REPLACE PACKAGE BODY pkg_notify AS
  PROCEDURE add_note(p_user_id NUMBER, p_message VARCHAR2) IS
  BEGIN
    INSERT INTO notifications (user_id, message) VALUES (p_user_id, SUBSTR(p_message, 1, 300));
  END add_note;

  PROCEDURE notify_admins(p_message VARCHAR2) IS
  BEGIN
    FOR a IN (SELECT u.user_id FROM app_users u JOIN roles r ON r.role_id = u.role_id
               WHERE r.role_name = 'ADMIN' AND u.is_active = 'Y') LOOP
      add_note(a.user_id, p_message);
    END LOOP;
  END notify_admins;

  PROCEDURE show_my_notifications IS
    l_n PLS_INTEGER := 0;
  BEGIN
    pkg_security.require_role('PASSENGER', 'OFFICER', 'ADMIN');
    DBMS_OUTPUT.PUT_LINE('--- Your notifications (newest 10) ---');
    FOR r IN (SELECT message, created_at, is_read FROM notifications
               WHERE user_id = pkg_security.current_user_id
               ORDER BY created_at DESC, notification_id DESC FETCH FIRST 10 ROWS ONLY) LOOP
      l_n := l_n + 1;
      DBMS_OUTPUT.PUT_LINE(CASE r.is_read WHEN 'N' THEN '[NEW] ' ELSE '      ' END ||
                           TO_CHAR(r.created_at, 'DD-MM HH24:MI') || '  ' || r.message);
    END LOOP;
    IF l_n = 0 THEN DBMS_OUTPUT.PUT_LINE('No notifications.'); END IF;
    UPDATE notifications SET is_read = 'Y' WHERE user_id = pkg_security.current_user_id AND is_read = 'N';
    COMMIT;
  END show_my_notifications;
END pkg_notify;
/

-------------------------------------------------------------------------------
CREATE OR REPLACE PACKAGE pkg_lost AS
  PROCEDURE report_lost_item(p_city VARCHAR2, p_category VARCHAR2, p_date_lost DATE,
                             p_terminal VARCHAR2, p_description VARCHAR2);
  PROCEDURE my_reports;
END pkg_lost;
/
CREATE OR REPLACE PACKAGE BODY pkg_lost AS
  PROCEDURE report_lost_item(p_city VARCHAR2, p_category VARCHAR2, p_date_lost DATE,
                             p_terminal VARCHAR2, p_description VARCHAR2) IS
    l_airport NUMBER; l_cat NUMBER; l_id NUMBER; l_term VARCHAR2(15);
  BEGIN
    pkg_security.require_role('PASSENGER');
    BEGIN
      SELECT airport_id INTO l_airport FROM airports WHERE UPPER(city_name) = UPPER(TRIM(p_city));
    EXCEPTION WHEN NO_DATA_FOUND THEN
      RAISE_APPLICATION_ERROR(-20001, 'Rule 1: unknown airport city: ' || p_city);
    END;
    BEGIN
      SELECT category_id INTO l_cat FROM item_categories WHERE UPPER(category_name) = UPPER(TRIM(p_category));
    EXCEPTION WHEN NO_DATA_FOUND THEN
      RAISE_APPLICATION_ERROR(-20001, 'Rule 1: unknown item category: ' || p_category);
    END;
    IF p_date_lost IS NULL OR p_date_lost > TRUNC(SYSDATE) THEN
      RAISE_APPLICATION_ERROR(-20001, 'Rule 1: the date lost is required and cannot be in the future.');
    END IF;
    IF p_description IS NULL THEN
      RAISE_APPLICATION_ERROR(-20001, 'Rule 1: please describe the lost item.');
    END IF;
    l_term := CASE UPPER(TRIM(p_terminal)) WHEN 'DOMESTIC' THEN 'Domestic' WHEN 'INTERNATIONAL' THEN 'International' END;
    IF p_terminal IS NOT NULL AND l_term IS NULL THEN
      RAISE_APPLICATION_ERROR(-20001, 'Rule 1: terminal must be Domestic or International.');
    END IF;
    INSERT INTO lost_reports (passenger_id, airport_id, category_id, date_lost, terminal, description)
    VALUES (pkg_security.current_user_id, l_airport, l_cat, TRUNC(p_date_lost), l_term, SUBSTR(p_description, 1, 400))
    RETURNING report_id INTO l_id;
    COMMIT;
    DBMS_OUTPUT.PUT_LINE('Lost report #' || l_id || ' created. Staff at ' || p_city || ' will look for a match.');
  END report_lost_item;

  PROCEDURE my_reports IS
    l_n PLS_INTEGER := 0;
  BEGIN
    pkg_security.require_role('PASSENGER');
    DBMS_OUTPUT.PUT_LINE('--- Your lost reports ---');
    FOR r IN (SELECT l.report_id, a.city_name, c.category_name, l.date_lost, l.status
                FROM lost_reports l JOIN airports a ON a.airport_id = l.airport_id
                JOIN item_categories c ON c.category_id = l.category_id
               WHERE l.passenger_id = pkg_security.current_user_id ORDER BY l.report_id DESC) LOOP
      l_n := l_n + 1;
      DBMS_OUTPUT.PUT_LINE('#' || RPAD(r.report_id, 6) || RPAD(r.city_name, 14) || RPAD(r.category_name, 24) ||
                           TO_CHAR(r.date_lost, 'DD-MM-YYYY') || '  ' || r.status);
    END LOOP;
    IF l_n = 0 THEN DBMS_OUTPUT.PUT_LINE('You have no lost reports.'); END IF;
  END my_reports;
END pkg_lost;
/

-------------------------------------------------------------------------------
CREATE OR REPLACE PACKAGE pkg_matches AS
  PROCEDURE suggest_candidates(p_report_id NUMBER);
  PROCEDURE propose_match(p_report_id NUMBER, p_item_id NUMBER);
  PROCEDURE confirm_match(p_match_id NUMBER);
  PROCEDURE reject_match(p_match_id NUMBER);
END pkg_matches;
/
CREATE OR REPLACE PACKAGE BODY pkg_matches AS
  PROCEDURE suggest_candidates(p_report_id NUMBER) IS
    l_rep lost_reports%ROWTYPE; l_n PLS_INTEGER := 0;
  BEGIN
    pkg_security.require_role('OFFICER', 'ADMIN');
    BEGIN
      SELECT * INTO l_rep FROM lost_reports WHERE report_id = p_report_id;
    EXCEPTION WHEN NO_DATA_FOUND THEN
      RAISE_APPLICATION_ERROR(-20014, 'Lost report #' || p_report_id || ' not found.');
    END;
    pkg_security.require_own_airport(l_rep.airport_id);
    DBMS_OUTPUT.PUT_LINE('--- Candidate items for report #' || p_report_id || ' (same airport + category, found on/after loss date) ---');
    FOR r IN (SELECT item_id, item_code, date_found, terminal, SUBSTR(description, 1, 50) AS descr
                FROM found_items
               WHERE airport_id = l_rep.airport_id AND category_id = l_rep.category_id
                 AND status = 'IN_STORAGE' AND date_found >= l_rep.date_lost
               ORDER BY date_found FETCH FIRST 10 ROWS ONLY) LOOP
      l_n := l_n + 1;
      DBMS_OUTPUT.PUT_LINE('item ' || RPAD(r.item_id, 8) || RPAD(r.item_code, 14) ||
                           TO_CHAR(r.date_found, 'DD-MM-YYYY') || '  ' || RPAD(NVL(r.terminal, '-'), 14) || r.descr);
    END LOOP;
    IF l_n = 0 THEN DBMS_OUTPUT.PUT_LINE('No candidate items yet.'); END IF;
  END suggest_candidates;

  PROCEDURE propose_match(p_report_id NUMBER, p_item_id NUMBER) IS
    l_rep lost_reports%ROWTYPE; l_item found_items%ROWTYPE; l_id NUMBER;
  BEGIN
    pkg_security.require_role('OFFICER', 'ADMIN');
    BEGIN
      SELECT * INTO l_rep  FROM lost_reports WHERE report_id = p_report_id;
      SELECT * INTO l_item FROM found_items  WHERE item_id   = p_item_id;
    EXCEPTION WHEN NO_DATA_FOUND THEN
      RAISE_APPLICATION_ERROR(-20014, 'Report #' || p_report_id || ' or item #' || p_item_id || ' not found.');
    END;
    pkg_security.require_own_airport(l_item.airport_id);                 -- rule 6
    IF l_rep.status <> 'OPEN' THEN
      RAISE_APPLICATION_ERROR(-20015, 'Report #' || p_report_id || ' is ' || l_rep.status || ', not OPEN.');
    END IF;
    -- rules 2, 3 and 7 are checked by trigger trg_match_rules
    INSERT INTO matches (report_id, item_id, officer_id)
    VALUES (p_report_id, p_item_id, pkg_security.current_user_id)
    RETURNING match_id INTO l_id;
    COMMIT;
    DBMS_OUTPUT.PUT_LINE('Match #' || l_id || ' proposed (report #' || p_report_id || ' <-> item ' || l_item.item_code || '). The passenger was notified.');
  EXCEPTION
    WHEN DUP_VAL_ON_INDEX THEN
      RAISE_APPLICATION_ERROR(-20015, 'This report and item were already proposed as a match.');
  END propose_match;

  PROCEDURE confirm_match(p_match_id NUMBER) IS
    l_status VARCHAR2(10); l_item_id NUMBER; l_airport NUMBER; l_item_status VARCHAR2(15);
  BEGIN
    pkg_security.require_role('OFFICER', 'ADMIN');
    BEGIN
      SELECT m.status, m.item_id, f.airport_id, f.status
        INTO l_status, l_item_id, l_airport, l_item_status
        FROM matches m JOIN found_items f ON f.item_id = m.item_id
       WHERE m.match_id = p_match_id;
    EXCEPTION WHEN NO_DATA_FOUND THEN
      RAISE_APPLICATION_ERROR(-20014, 'Match #' || p_match_id || ' not found.');
    END;
    pkg_security.require_own_airport(l_airport);
    IF l_status <> 'PROPOSED' THEN
      RAISE_APPLICATION_ERROR(-20015, 'Match #' || p_match_id || ' is ' || l_status || ', only PROPOSED matches can be confirmed.');
    END IF;
    IF l_item_status <> 'IN_STORAGE' THEN
      RAISE_APPLICATION_ERROR(-20015, 'The item is ' || l_item_status || ' (already matched to another report?).');
    END IF;
    UPDATE matches SET status = 'CONFIRMED' WHERE match_id = p_match_id;   -- trigger updates item + report
    COMMIT;
    DBMS_OUTPUT.PUT_LINE('Match #' || p_match_id || ' CONFIRMED. Item and report are now MATCHED.');
  END confirm_match;

  PROCEDURE reject_match(p_match_id NUMBER) IS
    l_status VARCHAR2(10); l_airport NUMBER;
  BEGIN
    pkg_security.require_role('OFFICER', 'ADMIN');
    BEGIN
      SELECT m.status, f.airport_id INTO l_status, l_airport
        FROM matches m JOIN found_items f ON f.item_id = m.item_id WHERE m.match_id = p_match_id;
    EXCEPTION WHEN NO_DATA_FOUND THEN
      RAISE_APPLICATION_ERROR(-20014, 'Match #' || p_match_id || ' not found.');
    END;
    pkg_security.require_own_airport(l_airport);
    IF l_status <> 'PROPOSED' THEN
      RAISE_APPLICATION_ERROR(-20015, 'Match #' || p_match_id || ' is ' || l_status || ', only PROPOSED matches can be rejected.');
    END IF;
    UPDATE matches SET status = 'REJECTED' WHERE match_id = p_match_id;
    COMMIT;
    DBMS_OUTPUT.PUT_LINE('Match #' || p_match_id || ' REJECTED.');
  END reject_match;
END pkg_matches;
/

-------------------------------------------------------------------------------
CREATE OR REPLACE PACKAGE pkg_claims AS
  PROCEDURE request_claim(p_match_id NUMBER, p_id_type VARCHAR2 DEFAULT NULL);
  PROCEDURE add_id_type(p_claim_id NUMBER, p_id_type VARCHAR2);
  PROCEDURE approve_claim(p_claim_id NUMBER);
  PROCEDURE reject_claim(p_claim_id NUMBER);
  PROCEDURE mark_collected(p_claim_id NUMBER);
  PROCEDURE my_claims;
END pkg_claims;
/
CREATE OR REPLACE PACKAGE BODY pkg_claims AS
  PROCEDURE check_id_type(p_id_type VARCHAR2) IS
  BEGIN
    IF p_id_type IS NOT NULL AND UPPER(p_id_type) NOT IN ('NATIONAL_ID', 'PASSPORT', 'DRIVING_LICENCE') THEN
      RAISE_APPLICATION_ERROR(-20017, 'ID type must be NATIONAL_ID, PASSPORT or DRIVING_LICENCE.');
    END IF;
  END check_id_type;

  PROCEDURE request_claim(p_match_id NUMBER, p_id_type VARCHAR2 DEFAULT NULL) IS
    l_status VARCHAR2(10); l_owner NUMBER; l_id NUMBER; l_dummy NUMBER;
  BEGIN
    pkg_security.require_role('PASSENGER');
    check_id_type(p_id_type);
    BEGIN
      SELECT m.status, r.passenger_id INTO l_status, l_owner
        FROM matches m JOIN lost_reports r ON r.report_id = m.report_id WHERE m.match_id = p_match_id;
    EXCEPTION WHEN NO_DATA_FOUND THEN
      RAISE_APPLICATION_ERROR(-20014, 'Match #' || p_match_id || ' not found.');
    END;
    IF l_owner <> pkg_security.current_user_id THEN
      RAISE_APPLICATION_ERROR(-20016, 'This match belongs to another passenger.');
    END IF;
    IF l_status <> 'CONFIRMED' THEN
      RAISE_APPLICATION_ERROR(-20004, 'Rule 4: you can only claim after staff CONFIRM the match (now ' || l_status || ').');
    END IF;
    BEGIN
      SELECT 1 INTO l_dummy FROM claims WHERE match_id = p_match_id AND status IN ('PENDING', 'APPROVED') AND ROWNUM = 1;
      RAISE_APPLICATION_ERROR(-20015, 'You already have an open claim for this match.');
    EXCEPTION WHEN NO_DATA_FOUND THEN NULL;
    END;
    INSERT INTO claims (match_id, passenger_id, id_type)
    VALUES (p_match_id, pkg_security.current_user_id, UPPER(p_id_type))
    RETURNING claim_id INTO l_id;                 -- trigger trg_block_bad_claim checks rules 3 and 7
    COMMIT;
    DBMS_OUTPUT.PUT_LINE('Claim #' || l_id || ' created' ||
                         CASE WHEN p_id_type IS NULL THEN '. Next: add your ID type with pkg_claims.add_id_type(' || l_id || ', ''PASSPORT'').'
                              ELSE ' with ID ' || UPPER(p_id_type) || '.' END);
  END request_claim;

  PROCEDURE add_id_type(p_claim_id NUMBER, p_id_type VARCHAR2) IS
    l_owner NUMBER; l_status VARCHAR2(10);
  BEGIN
    pkg_security.require_role('PASSENGER');
    IF p_id_type IS NULL THEN RAISE_APPLICATION_ERROR(-20017, 'Give an ID type.'); END IF;
    check_id_type(p_id_type);
    BEGIN
      SELECT passenger_id, status INTO l_owner, l_status FROM claims WHERE claim_id = p_claim_id;
    EXCEPTION WHEN NO_DATA_FOUND THEN
      RAISE_APPLICATION_ERROR(-20014, 'Claim #' || p_claim_id || ' not found.');
    END;
    IF l_owner <> pkg_security.current_user_id THEN
      RAISE_APPLICATION_ERROR(-20016, 'This claim belongs to another passenger.');
    END IF;
    IF l_status <> 'PENDING' THEN
      RAISE_APPLICATION_ERROR(-20015, 'Claim #' || p_claim_id || ' is ' || l_status || '.');
    END IF;
    UPDATE claims SET id_type = UPPER(p_id_type) WHERE claim_id = p_claim_id;
    COMMIT;
    DBMS_OUTPUT.PUT_LINE('ID type ' || UPPER(p_id_type) || ' added to claim #' || p_claim_id || '.');
  END add_id_type;

  PROCEDURE approve_claim(p_claim_id NUMBER) IS
    l_cstatus VARCHAR2(10); l_idtype VARCHAR2(20); l_mstatus VARCHAR2(10);
    l_airport NUMBER; l_cat NUMBER; l_desc VARCHAR2(400);
  BEGIN
    pkg_security.require_role('OFFICER', 'ADMIN');
    BEGIN
      SELECT c.status, c.id_type, m.status, f.airport_id, f.category_id, f.description
        INTO l_cstatus, l_idtype, l_mstatus, l_airport, l_cat, l_desc
        FROM claims c JOIN matches m ON m.match_id = c.match_id
        JOIN found_items f ON f.item_id = m.item_id
       WHERE c.claim_id = p_claim_id;
    EXCEPTION WHEN NO_DATA_FOUND THEN
      RAISE_APPLICATION_ERROR(-20014, 'Claim #' || p_claim_id || ' not found.');
    END;
    pkg_security.require_own_airport(l_airport);                                  -- rule 6
    IF l_cstatus <> 'PENDING' THEN
      RAISE_APPLICATION_ERROR(-20015, 'Claim #' || p_claim_id || ' is ' || l_cstatus || ', only PENDING claims can be approved.');
    END IF;
    IF l_mstatus <> 'CONFIRMED' THEN                                              -- rule 4
      RAISE_APPLICATION_ERROR(-20004, 'Rule 4: the match must be CONFIRMED before a claim is approved.');
    END IF;
    IF l_idtype IS NULL THEN                                                      -- rule 4
      RAISE_APPLICATION_ERROR(-20004, 'Rule 4: the passenger has not given an ID type yet.');
    END IF;
    IF pkg_items.is_costly(l_cat, l_desc) = 'Y' AND pkg_security.current_role_name <> 'ADMIN' THEN   -- rule 5
      RAISE_APPLICATION_ERROR(-20005, 'Rule 5: this is a costly item - only an ADMIN can approve its claim.');
    END IF;
    UPDATE claims SET status = 'APPROVED', approved_by = pkg_security.current_user_id WHERE claim_id = p_claim_id;
    COMMIT;
    DBMS_OUTPUT.PUT_LINE('Claim #' || p_claim_id || ' APPROVED. Hand over the item, then run pkg_claims.mark_collected(' || p_claim_id || ').');
  END approve_claim;

  PROCEDURE reject_claim(p_claim_id NUMBER) IS
    l_cstatus VARCHAR2(10); l_airport NUMBER;
  BEGIN
    pkg_security.require_role('OFFICER', 'ADMIN');
    BEGIN
      SELECT c.status, f.airport_id INTO l_cstatus, l_airport
        FROM claims c JOIN matches m ON m.match_id = c.match_id JOIN found_items f ON f.item_id = m.item_id
       WHERE c.claim_id = p_claim_id;
    EXCEPTION WHEN NO_DATA_FOUND THEN
      RAISE_APPLICATION_ERROR(-20014, 'Claim #' || p_claim_id || ' not found.');
    END;
    pkg_security.require_own_airport(l_airport);
    IF l_cstatus <> 'PENDING' THEN
      RAISE_APPLICATION_ERROR(-20015, 'Claim #' || p_claim_id || ' is ' || l_cstatus || ', only PENDING claims can be rejected.');
    END IF;
    UPDATE claims SET status = 'REJECTED', approved_by = pkg_security.current_user_id WHERE claim_id = p_claim_id;
    COMMIT;
    DBMS_OUTPUT.PUT_LINE('Claim #' || p_claim_id || ' REJECTED.');
  END reject_claim;

  PROCEDURE mark_collected(p_claim_id NUMBER) IS
    l_cstatus VARCHAR2(10); l_airport NUMBER;
  BEGIN
    pkg_security.require_role('OFFICER', 'ADMIN');
    BEGIN
      SELECT c.status, f.airport_id INTO l_cstatus, l_airport
        FROM claims c JOIN matches m ON m.match_id = c.match_id JOIN found_items f ON f.item_id = m.item_id
       WHERE c.claim_id = p_claim_id;
    EXCEPTION WHEN NO_DATA_FOUND THEN
      RAISE_APPLICATION_ERROR(-20014, 'Claim #' || p_claim_id || ' not found.');
    END;
    pkg_security.require_own_airport(l_airport);
    IF l_cstatus <> 'APPROVED' THEN
      RAISE_APPLICATION_ERROR(-20015, 'Claim #' || p_claim_id || ' is ' || l_cstatus || ', it must be APPROVED first.');
    END IF;
    UPDATE claims SET status = 'COLLECTED' WHERE claim_id = p_claim_id;   -- trigger sets date, item RETURNED, report CLOSED
    COMMIT;
    DBMS_OUTPUT.PUT_LINE('Claim #' || p_claim_id || ' COLLECTED. The item is RETURNED to its owner.');
  END mark_collected;

  PROCEDURE my_claims IS
    l_n PLS_INTEGER := 0;
  BEGIN
    pkg_security.require_role('PASSENGER');
    DBMS_OUTPUT.PUT_LINE('--- Your claims ---');
    FOR r IN (SELECT claim_id, match_id, NVL(id_type, '(no ID yet)') AS id_type, status
                FROM claims WHERE passenger_id = pkg_security.current_user_id ORDER BY claim_id DESC) LOOP
      l_n := l_n + 1;
      DBMS_OUTPUT.PUT_LINE('claim #' || RPAD(r.claim_id, 6) || 'match #' || RPAD(r.match_id, 6) || RPAD(r.id_type, 18) || r.status);
    END LOOP;
    IF l_n = 0 THEN DBMS_OUTPUT.PUT_LINE('You have no claims.'); END IF;
  END my_claims;
END pkg_claims;
/
SHOW ERRORS
