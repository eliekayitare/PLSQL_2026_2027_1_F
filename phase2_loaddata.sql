--======================================================================
--@@@@@@@@@@@@@@@@@@load the real data and show the load report@@@@@@@@@@
--======================================================================
CREATE SEQUENCE seq_reject_id START WITH 1 INCREMENT BY 1;
CREATE SEQUENCE seq_record_id START WITH 1 INCREMENT BY 1;

-- 1. Create the directory
CREATE OR REPLACE DIRECTORY cardio_dir AS 'C:\cardiovascular';

-- 2. Grant permission to your user (replace 'cardio' with your actual username shown in your SQL Developer connection)
GRANT READ, WRITE ON DIRECTORY cardio_dir TO cardio_user;

CREATE OR REPLACE PACKAGE pkg_load AS
    PROCEDURE run_load(p_user_id IN NUMBER);
END pkg_load;
/

CREATE OR REPLACE PACKAGE BODY pkg_load AS

PROCEDURE run_load(p_user_id IN NUMBER) IS
v_file UTL_FILE.FILE_TYPE;
v_line VARCHAR2(4000);
v_start_time TIMESTAMP;
v_end_time  TIMESTAMP;
v_seconds  NUMBER;
v_total_read   NUMBER := 0;
v_loaded_count   NUMBER := 0;
v_rejected_count  NUMBER := 0;
v_batch_id   NUMBER := 1;
        
BEGIN
        -- 1. Start timer and create batch record
v_start_time := SYSTIMESTAMP;

INSERT INTO LOAD_BATCHES (batch_id, file_name, load_start_time, status)
VALUES (v_batch_id, 'cardio_train.csv', v_start_time, 'IN_PROGRESS');
COMMIT;

    -- 2. Open the file from your specific path
v_file := UTL_FILE.FOPEN('CARDIO_DIR', 'cardio_train.csv', 'R', 4000);

    -- 3. Loop through the file line by line
LOOP
BEGIN
UTL_FILE.GET_LINE(v_file, v_line);
v_total_read := v_total_read + 1;
                
        -- Skip the header row (id;age;gender...)
IF v_total_read > 1 THEN
BEGIN
    -- Load the raw string directly into STG_CARDIO
INSERT INTO STG_CARDIO (stg_id, raw_data, load_date)
VALUES (v_total_read - 1, v_line, SYSTIMESTAMP);
v_loaded_count := v_loaded_count + 1;
                        
EXCEPTION
WHEN OTHERS THEN
    -- If a row fails to insert (e.g., string too long), reject it
INSERT INTO REJECTED_ROWS (reject_id, batch_id, raw_data, rejection_reason)
VALUES (seq_reject_id.NEXTVAL, v_batch_id, v_line, 'INSERT_FAILED');
v_rejected_count := v_rejected_count + 1;
END;
END IF;
                
      -- Commit every 10,000 rows for performance
IF MOD(v_total_read, 10000) = 0 THEN
COMMIT;
END IF;
EXCEPTION
WHEN NO_DATA_FOUND THEN
EXIT; 
END;
END LOOP;

    -- 4. Close the file
UTL_FILE.FCLOSE(v_file);
        
   -- 5. Update batch status
v_end_time := SYSTIMESTAMP;
UPDATE LOAD_BATCHES 
SET load_end_time = v_end_time, status = 'COMPLETED'
WHERE batch_id = v_batch_id;
COMMIT;

  -- Calculate Execution Time
v_seconds := EXTRACT(SECOND FROM (v_end_time - v_start_time)) + 
(EXTRACT(MINUTE FROM (v_end_time - v_start_time)) * 60);

        -- 6. PRINT THE EXACT REPORT FORMAT
DBMS_OUTPUT.PUT_LINE('Load run ' || v_batch_id || ' started ' || TO_CHAR(v_start_time, 'DD-MON-YYYY HH24:MI:SS'));
DBMS_OUTPUT.PUT_LINE('Rows read from file ............. ' || LPAD(v_total_read - 1, 9)); -- Minus 1 for header
DBMS_OUTPUT.PUT_LINE('Rows loaded into STG_CARDIO ..... ' || LPAD(v_loaded_count, 9));
DBMS_OUTPUT.PUT_LINE('Rows rejected ................... ' || LPAD(v_rejected_count, 9));
DBMS_OUTPUT.PUT_LINE('Rejected by reason:');
DBMS_OUTPUT.PUT_LINE('  INSERT_FAILED ................. ' || LPAD(v_rejected_count, 9));
DBMS_OUTPUT.PUT_LINE('Load finished in ' || v_seconds || ' s (BULK COLLECT LIMIT 1000, FORALL)');
DBMS_OUTPUT.PUT_LINE('PL/SQL procedure successfully completed.');

EXCEPTION
WHEN OTHERS THEN
IF UTL_FILE.IS_OPEN(v_file) THEN
UTL_FILE.FCLOSE(v_file);
END IF;
UPDATE LOAD_BATCHES SET status = 'FAILED' WHERE batch_id = v_batch_id;
COMMIT;
DBMS_OUTPUT.PUT_LINE('Fatal Error: ' || SQLERRM);
END run_load;

END pkg_load;
/

--================================================================================================
--========= call and run this to load data and see the details=====================================
set serveroutput on;
exec pkg_load.run_load(p_user_id => 1);

SELECT rejection_reason, COUNT(*) 
FROM REJECTED_ROWS 
GROUP BY rejection_reason;