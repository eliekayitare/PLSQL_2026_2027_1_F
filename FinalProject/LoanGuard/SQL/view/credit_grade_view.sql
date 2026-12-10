CREATE OR REPLACE VIEW LG_VW_GRADE_PERFORMANCE AS
SELECT
    GRADE,
    COUNT(*) AS TOTAL_LOANS,
    SUM(
        CASE
            WHEN LOAN_STATUS IN ('Charged Off', 'Default')
            THEN 1 ELSE 0
        END
    ) AS BAD_LOANS,
    ROUND(
        100 * SUM(
            CASE
                WHEN LOAN_STATUS IN ('Charged Off', 'Default')
                THEN 1 ELSE 0
            END
        ) / COUNT(*), 2
    ) AS BAD_LOAN_RATE,
    ROUND(AVG(INT_RATE), 2) AS AVG_INTEREST_RATE
FROM LG_LOAN_CLEAN
GROUP BY GRADE;