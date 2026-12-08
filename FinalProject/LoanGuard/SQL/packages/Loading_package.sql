CREATE OR REPLACE PACKAGE LG_LOAD_PKG AS
    PROCEDURE LOAD_ALL;
END LG_LOAD_PKG;

CREATE OR REPLACE PACKAGE BODY LG_LOAD_PKG AS

    PROCEDURE LOAD_ALL IS

        CURSOR c_applicants IS
            SELECT
                c.SOURCE_ROW_ID,
                c.ANNUAL_INC,
                e.EMPLOYMENT_ID,
                h.OWNERSHIP_ID,
                v.VERIFICATION_ID
            FROM LG_LOAN_CLEAN c
            JOIN LG_REF_EMPLOYMENT e
                ON e.EMPLOYMENT_CATEGORY = c.EMP_LENGTH_CATEGORY
            JOIN LG_REF_HOME_OWNERSHIP h
                ON h.OWNERSHIP_NAME = c.HOME_OWNERSHIP
            JOIN LG_REF_VERIFICATION v
                ON v.VERIFICATION_NAME = c.VERIFICATION_STATUS
            ORDER BY c.SOURCE_ROW_ID;

        TYPE t_batch IS TABLE OF c_applicants%ROWTYPE;
        l_batch t_batch;

        l_load_id       NUMBER;
        l_processed     NUMBER := 0;
        l_app_success   NUMBER := 0;
        l_loan_count    NUMBER := 0;
        l_rejected      NUMBER := 0;

        l_dummy         NUMBER;

        e_bulk_errors EXCEPTION;
        PRAGMA EXCEPTION_INIT(e_bulk_errors, -24381);

    BEGIN

        -- Prevent accidental duplicate loading
        SELECT COUNT(*) INTO l_dummy FROM LG_APPLICANTS;
        IF l_dummy > 0 THEN
            RAISE_APPLICATION_ERROR(-20001,
                'LG_APPLICANTS is not empty. Loading cancelled.');
        END IF;

        SELECT COUNT(*) INTO l_dummy FROM LG_LOANS;
        IF l_dummy > 0 THEN
            RAISE_APPLICATION_ERROR(-20002,
                'LG_LOANS is not empty. Loading cancelled.');
        END IF;

        -- Create load history record
        INSERT INTO LG_LOAD_HISTORY (
            PROCESS_NAME,
            START_TIME,
            LOAD_STATUS
        )
        VALUES (
            'INITIAL_CORE_DATA_LOAD',
            SYSTIMESTAMP,
            'RUNNING'
        )
        RETURNING LOAD_ID INTO l_load_id;

        COMMIT;

        SELECT COUNT(*)
        INTO l_processed
        FROM LG_LOAN_CLEAN;

        DBMS_OUTPUT.PUT_LINE('Starting applicant bulk load...');

        -- Bulk load applicants in batches of 5,000
        OPEN c_applicants;

        LOOP
            FETCH c_applicants
            BULK COLLECT INTO l_batch
            LIMIT 5000;

            EXIT WHEN l_batch.COUNT = 0;

            BEGIN

                FORALL i IN 1..l_batch.COUNT SAVE EXCEPTIONS
                    INSERT INTO LG_APPLICANTS (
                        SOURCE_ROW_ID,
                        ANNUAL_INC,
                        EMPLOYMENT_ID,
                        OWNERSHIP_ID,
                        VERIFICATION_ID
                    )
                    VALUES (
                        l_batch(i).SOURCE_ROW_ID,
                        l_batch(i).ANNUAL_INC,
                        l_batch(i).EMPLOYMENT_ID,
                        l_batch(i).OWNERSHIP_ID,
                        l_batch(i).VERIFICATION_ID
                    );

                l_app_success := l_app_success + l_batch.COUNT;

            EXCEPTION
                WHEN e_bulk_errors THEN

                    l_app_success := l_app_success
                        + l_batch.COUNT
                        - SQL%BULK_EXCEPTIONS.COUNT;

                    FOR j IN 1..SQL%BULK_EXCEPTIONS.COUNT LOOP

                        INSERT INTO LG_REJECTED_RECORDS (
                            SOURCE_ROW_ID,
                            PROCESS_NAME,
                            ERROR_CODE,
                            ERROR_MESSAGE
                        )
                        VALUES (
                            l_batch(
                                SQL%BULK_EXCEPTIONS(j).ERROR_INDEX
                            ).SOURCE_ROW_ID,
                            'APPLICANT_LOAD',
                            SQL%BULK_EXCEPTIONS(j).ERROR_CODE,
                            SUBSTR(
                                SQLERRM(
                                    -SQL%BULK_EXCEPTIONS(j).ERROR_CODE
                                ),
                                1,
                                2000
                            )
                        );

                        l_rejected := l_rejected + 1;

                    END LOOP;

            END;

            COMMIT;

            DBMS_OUTPUT.PUT_LINE(
                'Applicant records processed: ' || l_app_success
            );

        END LOOP;

        CLOSE c_applicants;

        -- Load loans
        DBMS_OUTPUT.PUT_LINE('Loading loans...');

        INSERT INTO LG_LOANS (
            SOURCE_ROW_ID,
            APPLICANT_ID,
            STATUS_ID,
            GRADE_ID,
            SUBGRADE_ID,
            PURPOSE_ID,
            TERM_ID,
            LOAN_AMNT,
            INT_RATE,
            INSTALLMENT,
            ISSUE_DATE
        )
        SELECT
            c.SOURCE_ROW_ID,
            a.APPLICANT_ID,
            s.STATUS_ID,
            g.GRADE_ID,
            sg.SUBGRADE_ID,
            p.PURPOSE_ID,
            t.TERM_ID,
            c.LOAN_AMNT,
            c.INT_RATE,
            c.INSTALLMENT,
            c.ISSUE_DATE
        FROM LG_LOAN_CLEAN c
        JOIN LG_APPLICANTS a
            ON a.SOURCE_ROW_ID = c.SOURCE_ROW_ID
        JOIN LG_REF_LOAN_STATUS s
            ON s.STATUS_NAME = c.LOAN_STATUS
        JOIN LG_REF_GRADE g
            ON g.GRADE_CODE = c.GRADE
        JOIN LG_REF_SUBGRADE sg
            ON sg.SUBGRADE_CODE = c.SUB_GRADE
           AND sg.GRADE_ID = g.GRADE_ID
        JOIN LG_REF_PURPOSE p
            ON p.PURPOSE_NAME = c.PURPOSE
        JOIN LG_REF_LOAN_TERM t
            ON t.TERM_MONTHS = c.TERM_MONTHS;

        l_loan_count := SQL%ROWCOUNT;
        COMMIT;

        -- Load credit profiles
        DBMS_OUTPUT.PUT_LINE('Loading credit profiles...');

        INSERT INTO LG_CREDIT_PROFILES (
            LOAN_ID,
            DTI,
            EARLIEST_CR_LINE,
            DELINQ_2YRS,
            INQ_LAST_6MTHS,
            OPEN_ACC,
            TOTAL_ACC,
            REVOL_BAL,
            REVOL_UTIL,
            TOTAL_REV_HI_LIM
        )
        SELECT
            l.LOAN_ID,
            c.DTI,
            c.EARLIEST_CR_LINE,
            c.DELINQ_2YRS,
            c.INQ_LAST_6MTHS,
            c.OPEN_ACC,
            c.TOTAL_ACC,
            c.REVOL_BAL,
            c.REVOL_UTIL,
            c.TOTAL_REV_HI_LIM
        FROM LG_LOAN_CLEAN c
        JOIN LG_LOANS l
            ON l.SOURCE_ROW_ID = c.SOURCE_ROW_ID;

        COMMIT;

        -- Load repayment summaries
        DBMS_OUTPUT.PUT_LINE('Loading repayment summaries...');

        INSERT INTO LG_REPAYMENT_SUMMARIES (
            LOAN_ID,
            OUT_PRNCP,
            TOTAL_PYMNT,
            TOTAL_REC_PRNCP,
            TOTAL_REC_INT,
            RECOVERIES,
            COLLECTION_RECOVERY_FEE,
            LAST_PYMNT_DATE,
            NEXT_PYMNT_DATE
        )
        SELECT
            l.LOAN_ID,
            c.OUT_PRNCP,
            c.TOTAL_PYMNT,
            c.TOTAL_REC_PRNCP,
            c.TOTAL_REC_INT,
            c.RECOVERIES,
            c.COLLECTION_RECOVERY_FEE,
            c.LAST_PYMNT_DATE,
            c.NEXT_PYMNT_DATE
        FROM LG_LOAN_CLEAN c
        JOIN LG_LOANS l
            ON l.SOURCE_ROW_ID = c.SOURCE_ROW_ID;

        COMMIT;

        -- Load loan programs
        DBMS_OUTPUT.PUT_LINE('Loading loan programs...');

        INSERT INTO LG_LOAN_PROGRAMS (
            LOAN_ID,
            HARDSHIP_FLAG,
            DEBT_SETTLEMENT_FLAG
        )
        SELECT
            l.LOAN_ID,
            c.HARDSHIP_FLAG,
            c.DEBT_SETTLEMENT_FLAG
        FROM LG_LOAN_CLEAN c
        JOIN LG_LOANS l
            ON l.SOURCE_ROW_ID = c.SOURCE_ROW_ID;

        COMMIT;

        -- Load data quality information
        DBMS_OUTPUT.PUT_LINE('Loading data quality records...');

        INSERT INTO LG_DATA_QUALITY (
            LOAN_ID,
            DTI_QUALITY_FLAG,
            INCOME_QUALITY_FLAG,
            REVIEW_REQUIRED
        )
        SELECT
            l.LOAN_ID,
            c.DTI_QUALITY_FLAG,
            c.INCOME_QUALITY_FLAG,
            CASE
                WHEN c.DTI_QUALITY_FLAG = 'REVIEW'
                  OR c.INCOME_QUALITY_FLAG = 'REVIEW'
                THEN 'Y'
                ELSE 'N'
            END
        FROM LG_LOAN_CLEAN c
        JOIN LG_LOANS l
            ON l.SOURCE_ROW_ID = c.SOURCE_ROW_ID;

        COMMIT;

        -- Complete load history
        UPDATE LG_LOAD_HISTORY
        SET
            END_TIME = SYSTIMESTAMP,
            TOTAL_PROCESSED = l_processed,
            TOTAL_SUCCESS = l_loan_count,
            TOTAL_REJECTED = l_rejected,
            LOAD_STATUS = 'COMPLETED'
        WHERE LOAD_ID = l_load_id;

        COMMIT;

        DBMS_OUTPUT.PUT_LINE('--------------------------------');
        DBMS_OUTPUT.PUT_LINE('LOADING COMPLETED');
        DBMS_OUTPUT.PUT_LINE('Source records: ' || l_processed);
        DBMS_OUTPUT.PUT_LINE('Applicants loaded: ' || l_app_success);
        DBMS_OUTPUT.PUT_LINE('Loans loaded: ' || l_loan_count);
        DBMS_OUTPUT.PUT_LINE('Rejected applicants: ' || l_rejected);
        DBMS_OUTPUT.PUT_LINE('--------------------------------');

    EXCEPTION
        WHEN OTHERS THEN

            IF c_applicants%ISOPEN THEN
                CLOSE c_applicants;
            END IF;

            ROLLBACK;

            IF l_load_id IS NOT NULL THEN
                UPDATE LG_LOAD_HISTORY
                SET
                    END_TIME = SYSTIMESTAMP,
                    LOAD_STATUS = 'FAILED'
                WHERE LOAD_ID = l_load_id;

                COMMIT;
            END IF;

            DBMS_OUTPUT.PUT_LINE('LOAD FAILED: ' || SQLERRM);

            RAISE;

    END LOAD_ALL;

END LG_LOAD_PKG;
/