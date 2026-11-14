SET SERVEROUTPUT ON SIZE UNLIMITED
SET PAGESIZE 100
SET LINESIZE 220
SET TAB OFF

DECLARE
  v_changed   NUMBER;
  v_unchanged NUMBER;
BEGIN
  SAVEPOINT before_default;

  pr_recalculate_all_gpas(p_changed => v_changed, p_unchanged => v_unchanged);
  DBMS_OUTPUT.PUT_LINE('Default p_min_graded = 1: changed ' || v_changed ||
                       ', unchanged ' || v_unchanged);

  ROLLBACK TO SAVEPOINT before_default;

  pr_recalculate_all_gpas(p_min_graded => 3, p_changed => v_changed, p_unchanged => v_unchanged);
  DBMS_OUTPUT.PUT_LINE('p_min_graded = 3: changed ' || v_changed ||
                       ', unchanged ' || v_unchanged);

  ROLLBACK;
END;
/

BEGIN
  DBMS_OUTPUT.PUT_LINE('Computer Science');
  pr_course_report('Computer Science');

  DBMS_OUTPUT.PUT_LINE('English');
  pr_course_report(p_department => 'English');

  DBMS_OUTPUT.PUT_LINE('All departments');
  pr_course_report;
END;
/

ROLLBACK;
