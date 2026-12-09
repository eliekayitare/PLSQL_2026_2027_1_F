CREATE OR REPLACE PACKAGE LG_LOAN_API AS

    PROCEDURE VIEW_LOAN (
        p_loan_id IN NUMBER
    );

    PROCEDURE VALIDATE_LOAN (
        p_loan_id IN NUMBER,
        p_result OUT VARCHAR2,
        p_reason OUT VARCHAR2
    );

END LG_LOAN_API;

CREATE OR REPLACE PACKAGE BODY LG_LOAN_API AS

    PROCEDURE VIEW_LOAN (
        p_loan_id IN NUMBER
    ) IS
        v_amount       LG_LOANS.LOAN_AMNT%TYPE;
        v_rate         LG_LOANS.INT_RATE%TYPE;
        v_installment  LG_LOANS.INSTALLMENT%TYPE;
        v_issue_date   LG_LOANS.ISSUE_DATE%TYPE;
        v_income       LG_APPLICANTS.ANNUAL_INC%TYPE;
        v_dti          LG_CREDIT_PROFILES.DTI%TYPE;
    BEGIN
        -- Enforce access permission first.
        LG_ACCESS_PKG.REQUIRE_PERMISSION('LOAN_VIEW');

        SELECT
            l.LOAN_AMNT,
            l.INT_RATE,
            l.INSTALLMENT,
            l.ISSUE_DATE,
            a.ANNUAL_INC,
            c.DTI
        INTO
            v_amount,
            v_rate,
            v_installment,
            v_issue_date,
            v_income,
            v_dti
        FROM LG_LOANS l
        JOIN LG_APPLICANTS a
            ON a.APPLICANT_ID = l.APPLICANT_ID
        LEFT JOIN LG_CREDIT_PROFILES c
            ON c.LOAN_ID = l.LOAN_ID
        WHERE l.LOAN_ID = p_loan_id;

        DBMS_OUTPUT.PUT_LINE('========== LOAN DETAILS ==========');
        DBMS_OUTPUT.PUT_LINE('Loan ID: ' || p_loan_id);
        DBMS_OUTPUT.PUT_LINE('Loan Amount: ' || v_amount);
        DBMS_OUTPUT.PUT_LINE('Interest Rate: ' || v_rate);
        DBMS_OUTPUT.PUT_LINE('Installment: ' || v_installment);
        DBMS_OUTPUT.PUT_LINE('Issue Date: ' ||
            NVL(TO_CHAR(v_issue_date, 'DD-MON-YYYY'), 'N/A'));
        DBMS_OUTPUT.PUT_LINE('Annual Income: ' || v_income);
        DBMS_OUTPUT.PUT_LINE('DTI: ' || v_dti);
        DBMS_OUTPUT.PUT_LINE('==================================');

    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            RAISE_APPLICATION_ERROR(
                -20040,
                'Loan not found: ' || p_loan_id
            );
    END VIEW_LOAN;


    PROCEDURE VALIDATE_LOAN (
        p_loan_id IN NUMBER,
        p_result OUT VARCHAR2,
        p_reason OUT VARCHAR2
    ) IS
    BEGIN
        -- Validation requires its own permission.
        LG_ACCESS_PKG.REQUIRE_PERMISSION('LOAN_VALIDATE');

        LG_BUSINESS_RULES.VALIDATE_LOAN(
            p_loan_id => p_loan_id,
            p_result  => p_result,
            p_reason  => p_reason
        );

        DBMS_OUTPUT.PUT_LINE('Loan ID: ' || p_loan_id);
        DBMS_OUTPUT.PUT_LINE('Validation result: ' || p_result);
        DBMS_OUTPUT.PUT_LINE('Reason: ' || p_reason);

    END VALIDATE_LOAN;

END LG_LOAN_API;
/
