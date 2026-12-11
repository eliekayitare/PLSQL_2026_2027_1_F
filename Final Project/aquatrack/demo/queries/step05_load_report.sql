SET SERVEROUTPUT ON
SET LINESIZE 160
SET PAGESIZE 50
COLUMN source_name FORMAT A42
COLUMN download_date FORMAT A14
COLUMN sha256_prefix FORMAT A24
COLUMN status FORMAT A12
COLUMN finished_at FORMAT A20
COLUMN reason_code FORMAT A22
COLUMN reason_text FORMAT A62

SELECT source_name, verified_row_count, download_date, SUBSTR(sha256, 1, 20) || '...' AS sha256_prefix
  FROM data_source;

SELECT load_run_id,
       rows_read,
       rows_loaded,
       rows_rejected,
       rows_read - (rows_loaded + rows_rejected) AS balance_diff,
       status,
       TO_CHAR(finished_at, 'YYYY-MM-DD HH24:MI:SS') AS finished_at
  FROM load_run
 ORDER BY load_run_id DESC;

SELECT reason_code, COUNT(*) AS reject_count
  FROM rejected_rows
 GROUP BY reason_code;

SELECT reject_id, staging_row_no, reason_code, reason_text
  FROM rejected_rows
 ORDER BY reject_id
 FETCH FIRST 6 ROWS ONLY;
