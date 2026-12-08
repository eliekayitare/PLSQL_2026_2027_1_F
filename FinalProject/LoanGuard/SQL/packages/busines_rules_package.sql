--============================================
--This is the package that specifies business rules
--Author: JURU Jean Lionel | ID: 20251SEN182
--============================================

CREATE OR REPLACE PACKAGE LG_BUSINESS_RULES AS

    -- Custom exceptions
    e_loan_not_found EXCEPTION;
    e_invalid_income EXCEPTION;
    e_invalid_dti EXCEPTION;
    e_data_quality_review EXCEPTION;

    -- Validate a loan
    PROCEDURE VALIDATE_LOAN (
        p_loan_id IN NUMBER,
        p_result OUT VARCHAR2,
        p_reason OUT VARCHAR2
    );

    -- Classify loan risk
    FUNCTION GET_RISK_BAND (
        p_loan_id IN NUMBER
    ) RETURN VARCHAR2;

END LG_BUSINESS_RULES;

CREATE OR REPLACE PACKAGE BODY LG_BUSINESS_RULES AS

    PROCEDURE VALIDATE_LOAN (
        p_loan_id IN NUMBER,
        p_result OUT VARCHAR2,
        p_reason OUT VARCHAR2
    )
    IS
        l_annual_inc NUMBER;
        l_dti NUMBER;
        l_review_required CHAR(1);

    BEGIN
        -- Retrieve loan financial information
        SELECT
            a.ANNUAL_INC,
            cp.DTI,
            NVL(dq.REVIEW_REQUIRED, 'Y')
        INTO
            l_annual_inc,
            l_dti,
            l_review_required
        FROM LG_LOANS l
        LEFT JOIN LG_APPLICANTS a
            ON a.APPLICANT_ID = l.APPLICANT_ID
        LEFT JOIN LG_CREDIT_PROFILES cp
            ON cp.LOAN_ID = l.LOAN_ID
        LEFT JOIN LG_DATA_QUALITY dq
            ON dq.LOAN_ID = l.LOAN_ID
        WHERE l.LOAN_ID = p_loan_id;

        -- Rule 1: Check data quality
        IF l_review_required = 'Y' THEN
            RAISE e_data_quality_review;
        END IF;

        -- Rule 2: Validate annual income
        IF l_annual_inc IS NULL OR l_annual_inc <= 0 THEN
            RAISE e_invalid_income;
        END IF;

        -- Rule 3: Validate DTI
        IF l_dti IS NULL OR l_dti < 0 OR l_dti > 100 THEN
            RAISE e_invalid_dti;
        END IF;

        -- All validation rules passed
        p_result := 'PASS';
        p_reason := 'Loan passed all business validation rules.';

    EXCEPTION
        WHEN e_loan_not_found THEN
            p_result := 'NOT_FOUND';
            p_reason := 'Loan ID does not exist.';

        WHEN e_invalid_income THEN
            p_result := 'REVIEW';
            p_reason := 'Annual income is missing or invalid.';

        WHEN e_invalid_dti THEN
            p_result := 'REVIEW';
            p_reason := 'DTI is missing or outside the valid range.';

        WHEN e_data_quality_review THEN
            p_result := 'REVIEW';
            p_reason := 'Loan has an existing data-quality review flag.';

        WHEN NO_DATA_FOUND THEN
            p_result := 'NOT_FOUND';
            p_reason := 'Loan ID does not exist.';

    END VALIDATE_LOAN;


    FUNCTION GET_RISK_BAND (
        p_loan_id IN NUMBER
    ) RETURN VARCHAR2
    IS
        l_annual_inc NUMBER;
        l_dti NUMBER;
        l_review_required CHAR(1);

    BEGIN
        -- Retrieve loan financial information
        SELECT
            a.ANNUAL_INC,
            cp.DTI,
            NVL(dq.REVIEW_REQUIRED, 'Y')
        INTO
            l_annual_inc,
            l_dti,
            l_review_required
        FROM LG_LOANS l
        LEFT JOIN LG_APPLICANTS a
            ON a.APPLICANT_ID = l.APPLICANT_ID
        LEFT JOIN LG_CREDIT_PROFILES cp
            ON cp.LOAN_ID = l.LOAN_ID
        LEFT JOIN LG_DATA_QUALITY dq
            ON dq.LOAN_ID = l.LOAN_ID
        WHERE l.LOAN_ID = p_loan_id;

        -- Data-quality and financial validation
        IF l_review_required = 'Y'
           OR l_annual_inc IS NULL
           OR l_annual_inc <= 0
           OR l_dti IS NULL
           OR l_dti < 0
           OR l_dti > 100
        THEN
            RETURN 'REVIEW';
        END IF;

        -- Risk classification
        IF l_dti <= 20 THEN
            RETURN 'LOW';

        ELSIF l_dti <= 36 THEN
            RETURN 'MODERATE';

        ELSE
            RETURN 'HIGH';
        END IF;

    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            RAISE e_loan_not_found;

    END GET_RISK_BAND;

END LG_BUSINESS_RULES;
/