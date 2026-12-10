CREATE OR REPLACE VIEW LG_VW_DELINQ_PERFORMANCE AS
SELECT
    CASE
        WHEN DELINQ_2YRS IS NULL THEN 'Missing'
        WHEN DELINQ_2YRS = 0 THEN '0'
        WHEN DELINQ_2YRS BETWEEN 1 AND 2 THEN '1-2'
        WHEN DELINQ_2YRS BETWEEN 3 AND 5 THEN '3-5'
        ELSE 'Above 5'
    END AS DELINQUENCY_GROUP,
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
    ) AS BAD_LOAN_RATE
FROM LG_LOAN_CLEAN
GROUP BY
    CASE
        WHEN DELINQ_2YRS IS NULL THEN 'Missing'
        WHEN DELINQ_2YRS = 0 THEN '0'
        WHEN DELINQ_2YRS BETWEEN 1 AND 2 THEN '1-2'
        WHEN DELINQ_2YRS BETWEEN 3 AND 5 THEN '3-5'
        ELSE 'Above 5'
    END;