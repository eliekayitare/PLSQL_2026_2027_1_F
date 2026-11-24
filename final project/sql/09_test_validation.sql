SET SERVEROUTPUT ON
ALTER SESSION SET NLS_NUMERIC_CHARACTERS = '.,';

DECLARE
  l_lim pkg_validation.t_limits := pkg_validation.get_limits;
  l_d   DATE;

  PROCEDURE try_date(p IN VARCHAR2) IS
    l_res DATE;
  BEGIN
    l_res := pkg_validation.parse_event_date(p, l_lim);
    DBMS_OUTPUT.PUT_LINE(RPAD(NVL(p,'(null)'), 26) || ' -> OK ' || TO_CHAR(l_res,'YYYY-MM-DD'));
  EXCEPTION WHEN OTHERS THEN
    DBMS_OUTPUT.PUT_LINE(RPAD(NVL(p,'(null)'), 26) || ' -> ' || SQLERRM);
  END try_date;

  PROCEDURE try_coord(p_lat IN VARCHAR2, p_lon IN VARCHAR2) IS
    l_la NUMBER; l_lo NUMBER;
  BEGIN
    pkg_validation.check_coordinates(p_lat, p_lon, l_lim, l_la, l_lo);
    DBMS_OUTPUT.PUT_LINE(RPAD(NVL(p_lat,'(null)') || ', ' || NVL(p_lon,'(null)'), 26) || ' -> OK');
  EXCEPTION WHEN OTHERS THEN
    DBMS_OUTPUT.PUT_LINE(RPAD(NVL(p_lat,'(null)') || ', ' || NVL(p_lon,'(null)'), 26) || ' -> ' || SQLERRM);
  END try_coord;

  PROCEDURE try_role(p_user IN VARCHAR2, p_role IN VARCHAR2) IS
  BEGIN
    pkg_security.require_role(p_user, p_role);
    DBMS_OUTPUT.PUT_LINE(RPAD(p_user || ' as ' || p_role, 30) || ' -> allowed');
  EXCEPTION WHEN OTHERS THEN
    DBMS_OUTPUT.PUT_LINE(RPAD(p_user || ' as ' || p_role, 30) || ' -> ' || SQLERRM);
  END try_role;
BEGIN
  DBMS_OUTPUT.PUT_LINE('--- DATES (rule 1)');
  try_date('2024-05-17');            try_date('2024-05-17T10:30:00Z');
  try_date(NULL);                    try_date('2024');
  try_date('2024-05');               try_date('2024-05-01/2024-05-09');
  try_date('2024-02-30');            try_date('abc');
  try_date('1850-01-01');            try_date('2999-01-01');

  DBMS_OUTPUT.PUT_LINE('--- COORDINATES (rule 2)');
  try_coord('-1.9441', '30.0619');   try_coord('-2.5', '29.0');
  try_coord('0', '0');               try_coord(NULL, '30.0');
  try_coord('abc', '30.0');          try_coord('1.9441', '30.0619');
  try_coord('-1.0', '30.0');

  DBMS_OUTPUT.PUT_LINE('--- NAMED EXCEPTION');
  BEGIN
    l_d := pkg_validation.parse_event_date('2999-01-01', l_lim);
  EXCEPTION
    WHEN pkg_validation.e_date_future THEN
      DBMS_OUTPUT.PUT_LINE('Caught e_date_future: ' || pkg_validation.clean_message(SQLERRM));
  END;

  DBMS_OUTPUT.PUT_LINE('--- ROLES AND ACCOUNTS');
  try_role('ADMIN1', pkg_security.c_admin);
  try_role('admin1', pkg_security.c_admin);
  try_role('RANGER1', pkg_security.c_admin);
  try_role('RESEARCHER1', pkg_security.c_ranger);
  try_role('RANGER1', pkg_security.c_ranger);
  try_role('OLDADMIN', pkg_security.c_admin);
  try_role('GHOST', pkg_security.c_admin);
END;
/