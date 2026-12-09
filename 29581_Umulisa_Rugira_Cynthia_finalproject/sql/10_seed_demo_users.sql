-- 10_seed_demo_users.sql   RUN AS: lf_app  (after the data is loaded and 08/09 are created)
-- Creates demo users THROUGH the admin procedure (so role checks and history are exercised).
-- Officers are assigned to the 2 airports that have the most items.
SET SERVEROUTPUT ON SIZE UNLIMITED
DECLARE
  l_city1 VARCHAR2(60); l_city2 VARCHAR2(60);
BEGIN
  pkg_security.login('admin');
  SELECT city_name INTO l_city1 FROM (
    SELECT a.city_name FROM airports a JOIN found_items f ON f.airport_id = a.airport_id
     GROUP BY a.city_name ORDER BY COUNT(*) DESC) WHERE ROWNUM = 1;
  SELECT city_name INTO l_city2 FROM (
    SELECT a.city_name FROM airports a JOIN found_items f ON f.airport_id = a.airport_id
     GROUP BY a.city_name ORDER BY COUNT(*) DESC OFFSET 1 ROWS FETCH FIRST 1 ROW ONLY);
  pkg_admin.add_user('officer1',   'Officer One',   'officer1@lostfound.example',   'OFFICER',   l_city1);
  pkg_admin.add_user('officer2',   'Officer Two',   'officer2@lostfound.example',   'OFFICER',   l_city2);
  pkg_admin.add_user('passenger1', 'Passenger One', 'passenger1@lostfound.example', 'PASSENGER');
  pkg_admin.add_user('passenger2', 'Passenger Two', 'passenger2@lostfound.example', 'PASSENGER');
  pkg_admin.add_user('passenger3', 'Passenger Three (inactive)', 'passenger3@lostfound.example', 'PASSENGER');
  pkg_admin.deactivate_user('passenger3');
  DBMS_OUTPUT.PUT_LINE('officer1 works at ' || l_city1 || ', officer2 works at ' || l_city2);
  pkg_security.logout;
END;
/
SELECT u.username, r.role_name, a.city_name AS airport, u.is_active
  FROM app_users u JOIN roles r ON r.role_id = u.role_id LEFT JOIN airports a ON a.airport_id = u.airport_id
 ORDER BY u.user_id;
