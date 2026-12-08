-- SokoTrust | tests/20_test_report.sql  (run as SOKOTRUST)
-- Prints the latest test run as the table required by the brief:
-- Test ID | Description | Expected | Actual | PASS/FAIL
SET LINESIZE 250
SET PAGESIZE 200
COLUMN test_id FORMAT A7
COLUMN test_area FORMAT A20
COLUMN description FORMAT A55 WORD_WRAPPED
COLUMN expected_result FORMAT A40 WORD_WRAPPED
COLUMN actual_result FORMAT A60 WORD_WRAPPED
COLUMN status FORMAT A4
SPOOL tests/test_report.txt
SELECT test_id, test_area, description, expected_result, actual_result, status
  FROM test_results WHERE test_run_id = (SELECT MAX(test_run_id) FROM test_results)
 ORDER BY executed_at;
SELECT status, COUNT(*) tests FROM test_results
 WHERE test_run_id = (SELECT MAX(test_run_id) FROM test_results) GROUP BY status;
SPOOL OFF
-- Export for the report:  python app/export_test_results.py  (writes docs/test_results.csv)
