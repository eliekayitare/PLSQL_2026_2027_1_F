CREATE OR REPLACE PACKAGE LG_DECISION_PKG AS

    PROCEDURE MAKE_DECISION (
        P_LOAN_ID IN NUMBER,
        P_DECISION_STATUS OUT VARCHAR2,
        P_DECISION_REASON OUT VARCHAR2,
        P_RISK_BAND OUT VARCHAR2
    );

END LG_DECISION_PKG;
CREATE OR REPLACE PACKAGE BODY LG_DECISION_PKG AS

    PROCEDURE MAKE_DECISION (
        P_LOAN_ID IN NUMBER,
        P_DECISION_STATUS OUT VARCHAR2,
        P_DECISION_REASON OUT VARCHAR2,
        P_RISK_BAND OUT VARCHAR2
    ) IS
        V_INCOME NUMBER;
        V_INSTALLMENT NUMBER;
        V_DTI NUMBER;
        V_DELINQ NUMBER;
        V_REVOL_UTIL NUMBER;
        V_INQUIRIES NUMBER;
        V_REVIEW_FLAG CHAR(1);
        V_DTI_FLAG VARCHAR2(10);
        V_INCOME_FLAG VARCHAR2(10);
        V_USER_ID NUMBER;
        V_RATIO NUMBER;

    BEGIN
        -- Authentication and authorization
        LG_ACCESS_PKG.REQUIRE_PERMISSION('LOAN_DECIDE');
        V_USER_ID := LG_ACCESS_PKG.CURRENT_USER_ID;

        -- Retrieve loan and risk information
        BEGIN
            SELECT
                A.ANNUAL_INC,
                L.INSTALLMENT,
                C.DTI,
                C.DELINQ_2YRS,
                C.REVOL_UTIL,
                C.INQ_LAST_6MTHS,
                Q.REVIEW_REQUIRED,
                Q.DTI_QUALITY_FLAG,
                Q.INCOME_QUALITY_FLAG
            INTO
                V_INCOME,
                V_INSTALLMENT,
                V_DTI,
                V_DELINQ,
                V_REVOL_UTIL,
                V_INQUIRIES,
                V_REVIEW_FLAG,
                V_DTI_FLAG,
                V_INCOME_FLAG
            FROM LG_LOANS L
            JOIN LG_APPLICANTS A
                ON A.APPLICANT_ID = L.APPLICANT_ID
            LEFT JOIN LG_CREDIT_PROFILES C
                ON C.LOAN_ID = L.LOAN_ID
            LEFT JOIN LG_DATA_QUALITY Q
                ON Q.LOAN_ID = L.LOAN_ID
            WHERE L.LOAN_ID = P_LOAN_ID;

        EXCEPTION
            WHEN NO_DATA_FOUND THEN
                RAISE_APPLICATION_ERROR(
                    -20051, 'Loan not found.'
                );
        END;

        -- Default risk classification
        P_RISK_BAND := 'REVIEW';

        -- Rule 1: Data quality review
        IF V_REVIEW_FLAG IS NULL
           OR V_REVIEW_FLAG = 'Y'
           OR V_DTI_FLAG IS NULL
           OR V_DTI_FLAG <> 'OK'
           OR V_INCOME_FLAG IS NULL
           OR V_INCOME_FLAG <> 'OK'
        THEN
            P_DECISION_STATUS := 'MANUAL_REVIEW';
            P_DECISION_REASON := 'Data quality review required.';

        -- Rule 2: Missing or invalid financial information
        ELSIF V_INCOME IS NULL OR V_INCOME <= 0
           OR V_INSTALLMENT IS NULL OR V_INSTALLMENT <= 0
           OR V_DTI IS NULL OR V_DTI < 0 OR V_DTI > 100
           OR V_DELINQ IS NULL OR V_DELINQ < 0
           OR V_REVOL_UTIL IS NULL
           OR V_REVOL_UTIL < 0 OR V_REVOL_UTIL > 100
           OR V_INQUIRIES IS NULL OR V_INQUIRIES < 0
        THEN
            P_DECISION_STATUS := 'MANUAL_REVIEW';
            P_DECISION_REASON := 'Missing or invalid financial information.';

        ELSE
            V_RATIO := (V_INSTALLMENT * 12 / V_INCOME) * 100;

            -- Determine risk band
            IF V_DTI <= 20 THEN
                P_RISK_BAND := 'LOW';
            ELSIF V_DTI <= 36 THEN
                P_RISK_BAND := 'MODERATE';
            ELSE
                P_RISK_BAND := 'HIGH';
            END IF;

            -- Rule 3: Hard rejection rules
            IF V_DTI > 50 THEN
                P_DECISION_STATUS := 'REJECTED';
                P_DECISION_REASON := 'DTI exceeds 50%.';

            ELSIF V_DELINQ > 5 THEN
                P_DECISION_STATUS := 'REJECTED';
                P_DECISION_REASON := 'More than 5 recorded delinquencies.';

            -- Rule 4: Manual review rules
            ELSIF V_DTI > 36 THEN
                P_DECISION_STATUS := 'MANUAL_REVIEW';
                P_DECISION_REASON := 'DTI is above 36%.';

            ELSIF V_RATIO > 20 THEN
                P_DECISION_STATUS := 'MANUAL_REVIEW';
                P_DECISION_REASON := 'Installment-to-income ratio exceeds 20%.';

            ELSIF V_DELINQ >= 3 THEN
                P_DECISION_STATUS := 'MANUAL_REVIEW';
                P_DECISION_REASON := 'Three to five recorded delinquencies.';

            ELSE
                P_DECISION_STATUS := 'APPROVED';
                P_DECISION_REASON := 'All LoanGuard decision rules passed.';
            END IF;
        END IF;

        -- Save decision and audit it through the trigger
        INSERT INTO LG_LOAN_DECISIONS (
            LOAN_ID,
            DECISION_STATUS,
            DECISION_REASON,
            RISK_BAND,
            DECIDED_BY
        )
        VALUES (
            P_LOAN_ID,
            P_DECISION_STATUS,
            P_DECISION_REASON,
            P_RISK_BAND,
            V_USER_ID
        );

    END MAKE_DECISION;

END LG_DECISION_PKG;
/