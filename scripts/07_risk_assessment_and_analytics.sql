
/*
============================================================
PROJECT: RWANDA COMMERCIAL ESTABLISHMENT FIRE SAFETY SYSTEM
SCRIPT 07: RISK ASSESSMENT AND ANALYTICS
PURPOSE:
Inspect existing risk assessment structures and data before
implementing risk scoring, classification and analytics.

IMPORTANT:
This is a READ-ONLY initial assessment.
No existing records are modified.
============================================================
*/

SET PAGESIZE 100
SET LINESIZE 220
SET FEEDBACK ON

PROMPT ======================================================
PROMPT PART 1: ANALYTICS TABLE RECORD COUNTS
PROMPT ======================================================

SELECT 'ESTABLISHMENTS_CLEAN' AS TABLE_NAME, COUNT(*) AS TOTAL_RECORDS
FROM ESTABLISHMENTS_CLEAN
UNION ALL
SELECT 'INSPECTIONS', COUNT(*) FROM INSPECTIONS
UNION ALL
SELECT 'INSPECTION_CHECKLIST_ITEMS', COUNT(*) FROM INSPECTION_CHECKLIST_ITEMS
UNION ALL
SELECT 'INSPECTION_FINDINGS', COUNT(*) FROM INSPECTION_FINDINGS
UNION ALL
SELECT 'RISK_ASSESSMENTS', COUNT(*) FROM RISK_ASSESSMENTS
ORDER BY 1;


PROMPT ======================================================
PROMPT PART 2: RISK ASSESSMENT TABLE STRUCTURE
PROMPT ======================================================

SELECT
    COLUMN_ID,
    COLUMN_NAME,
    DATA_TYPE,
    DATA_LENGTH,
    NULLABLE
FROM USER_TAB_COLUMNS
WHERE TABLE_NAME = 'RISK_ASSESSMENTS'
ORDER BY COLUMN_ID;


PROMPT ======================================================
PROMPT PART 3: RISK ASSESSMENT CONSTRAINTS
PROMPT ======================================================

SELECT
    CONSTRAINT_NAME,
    CONSTRAINT_TYPE,
    SEARCH_CONDITION_VC,
    STATUS,
    VALIDATED
FROM USER_CONSTRAINTS
WHERE TABLE_NAME = 'RISK_ASSESSMENTS'
ORDER BY CONSTRAINT_TYPE, CONSTRAINT_NAME;


PROMPT ======================================================
PROMPT PART 4: EXISTING RISK ASSESSMENTS
PROMPT ======================================================

SELECT
    ASSESSMENT_ID,
    INSPECTION_ID,
    RISK_SCORE,
    RISK_LEVEL,
    ASSESSMENT_METHOD,
    RISK_EXPLANATION,
    ASSESSED_BY,
    ASSESSED_AT
FROM RISK_ASSESSMENTS
ORDER BY ASSESSMENT_ID;


PROMPT ======================================================
PROMPT PART 5: INSPECTION AND FINDING DATA
PROMPT ======================================================

SELECT
    I.INSPECTION_ID,
    I.ESTABLISHMENT_ID,
    I.INSPECTION_TYPE,
    I.INSPECTION_STATUS,
    F.FINDING_ID,
    F.FINDING_CATEGORY,
    F.SEVERITY,
    F.REQUIRES_ACTION,
    F.FINDING_STATUS
FROM INSPECTIONS I
LEFT JOIN INSPECTION_FINDINGS F
    ON F.INSPECTION_ID = I.INSPECTION_ID
ORDER BY I.INSPECTION_ID, F.FINDING_ID;


PROMPT ======================================================
PROMPT PART 6: CHECKLIST RESULTS
PROMPT ======================================================

SELECT
    ITEM_CATEGORY,
    INSPECTION_RESULT,
    COUNT(*) AS TOTAL_ITEMS
FROM INSPECTION_CHECKLIST_ITEMS
GROUP BY ITEM_CATEGORY, INSPECTION_RESULT
ORDER BY ITEM_CATEGORY, INSPECTION_RESULT;


PROMPT ======================================================
PROMPT END OF SCRIPT 07 INITIAL ASSESSMENT
PROMPT ======================================================
PROMPT ================================================
PROMPT PART 7: RISK SCORING INPUT VERIFICATION
PROMPT ================================================

SELECT
    I.INSPECTION_ID,
    COUNT(DISTINCT F.FINDING_ID) AS TOTAL_FINDINGS,
    SUM(CASE
        WHEN F.SEVERITY = 'HIGH' THEN 1
        ELSE 0
    END) AS HIGH_FINDINGS,
    SUM(CASE
        WHEN F.SEVERITY = 'CRITICAL' THEN 1
        ELSE 0
    END) AS CRITICAL_FINDINGS,
    SUM(CASE
        WHEN C.INSPECTION_RESULT = 'FAIL' THEN 1
        ELSE 0
    END) AS FAILED_CHECKLIST_ITEMS,
    SUM(CASE
        WHEN F.REQUIRES_ACTION = 'Y' THEN 1
        ELSE 0
    END) AS ACTIONS_REQUIRED
FROM INSPECTIONS I
LEFT JOIN INSPECTION_FINDINGS F
    ON F.INSPECTION_ID = I.INSPECTION_ID
LEFT JOIN INSPECTION_CHECKLIST_ITEMS C
    ON C.INSPECTION_ID = I.INSPECTION_ID
GROUP BY I.INSPECTION_ID
ORDER BY I.INSPECTION_ID;

PROMPT ================================================
PROMPT PART 8: CHECK EXISTING RISK-RELATED OBJECTS
PROMPT ================================================

SELECT
    OBJECT_NAME,
    OBJECT_TYPE,
    STATUS
FROM USER_OBJECTS
WHERE OBJECT_NAME LIKE '%RISK%'
   OR OBJECT_NAME LIKE '%ANALYT%'
   OR OBJECT_NAME LIKE '%PREDICT%'
ORDER BY OBJECT_TYPE, OBJECT_NAME;
PROMPT ================================================
PROMPT PART 9: RISK ASSESSMENT ID GENERATION
PROMPT ================================================

-- Column defaults and identity settings
SELECT
    COLUMN_NAME,
    DATA_DEFAULT,
    IDENTITY_COLUMN
FROM USER_TAB_COLUMNS
WHERE TABLE_NAME = 'RISK_ASSESSMENTS'
ORDER BY COLUMN_ID;

-- Triggers on the risk assessment table
SELECT
    TRIGGER_NAME,
    TRIGGERING_EVENT,
    STATUS
FROM USER_TRIGGERS
WHERE TABLE_NAME = 'RISK_ASSESSMENTS';

-- Risk-related sequences
SELECT
    SEQUENCE_NAME,
    INCREMENT_BY,
    LAST_NUMBER
FROM USER_SEQUENCES
WHERE SEQUENCE_NAME LIKE '%RISK%'
ORDER BY SEQUENCE_NAME;

PROMPT ======================================================
PROMPT PART 10: CREATE RULE-BASED RISK ASSESSMENT PROCEDURE
PROMPT ======================================================

CREATE OR REPLACE PROCEDURE CALCULATE_INSPECTION_RISK (
    P_INSPECTION_ID IN INSPECTIONS.INSPECTION_ID%TYPE,
    P_RISK_SCORE OUT NUMBER,
    P_RISK_LEVEL OUT VARCHAR2
)
AS
    V_USER_NAME       VARCHAR2(128);
    V_USER_ID         APP_USERS.USER_ID%TYPE;
    V_INSPECTION_COUNT NUMBER;

    V_CRITICAL        NUMBER := 0;
    V_HIGH            NUMBER := 0;
    V_MEDIUM          NUMBER := 0;
    V_LOW             NUMBER := 0;
    V_FAILED          NUMBER := 0;
    V_ACTION_REQUIRED NUMBER := 0;
    V_ACTION_PENDING  NUMBER := 0;

    V_EXPLANATION     VARCHAR2(1000);
BEGIN
    -- 1. Require an authorized data analyst
    REQUIRE_APP_ROLE('DATA ANALYST');

    -- 2. Identify the current application user
    V_USER_NAME := SYS_CONTEXT('USERENV', 'CLIENT_IDENTIFIER');

    SELECT USER_ID
    INTO V_USER_ID
    FROM APP_USERS
    WHERE UPPER(USERNAME) = UPPER(V_USER_NAME)
      AND IS_ACTIVE = 'Y';

    -- 3. Confirm that the inspection exists
    SELECT COUNT(*)
    INTO V_INSPECTION_COUNT
    FROM INSPECTIONS
    WHERE INSPECTION_ID = P_INSPECTION_ID;

    IF V_INSPECTION_COUNT = 0 THEN
        RAISE_APPLICATION_ERROR(
            -20010, 'Inspection does not exist.'
        );
    END IF;

    -- 4. Count findings by severity
    SELECT
        COUNT(CASE WHEN UPPER(TRIM(SEVERITY)) = 'CRITICAL'
                   THEN 1 END),
        COUNT(CASE WHEN UPPER(TRIM(SEVERITY)) = 'HIGH'
                   THEN 1 END),
        COUNT(CASE WHEN UPPER(TRIM(SEVERITY)) = 'MEDIUM'
                   THEN 1 END),
        COUNT(CASE WHEN UPPER(TRIM(SEVERITY)) = 'LOW'
                   THEN 1 END),
        COUNT(CASE WHEN REQUIRES_ACTION = 'Y'
                   THEN 1 END)
    INTO
        V_CRITICAL,
        V_HIGH,
        V_MEDIUM,
        V_LOW,
        V_ACTION_REQUIRED
    FROM INSPECTION_FINDINGS
    WHERE INSPECTION_ID = P_INSPECTION_ID;

    -- 5. Count failed checklist items
    SELECT COUNT(*)
    INTO V_FAILED
    FROM INSPECTION_CHECKLIST_ITEMS
    WHERE INSPECTION_ID = P_INSPECTION_ID
      AND UPPER(TRIM(INSPECTION_RESULT)) = 'FAIL';

    -- 6. Count corrective actions not yet completed
    SELECT COUNT(*)
    INTO V_ACTION_PENDING
    FROM CORRECTIVE_ACTIONS C
    JOIN INSPECTION_FINDINGS F
      ON F.FINDING_ID = C.FINDING_ID
    WHERE F.INSPECTION_ID = P_INSPECTION_ID
      AND C.COMPLETION_DATE IS NULL;

    -- 7. Calculate and cap the risk score
    P_RISK_SCORE := LEAST(100,
          (V_CRITICAL * 50)
        + (V_HIGH * 40)
        + (V_MEDIUM * 25)
        + (V_LOW * 10)
        + (V_FAILED * 20)
        + (V_ACTION_REQUIRED * 10)
        + (V_ACTION_PENDING * 5)
    );

    -- 8. Classify the risk
    P_RISK_LEVEL :=
        CASE
            WHEN P_RISK_SCORE >= 80 THEN 'CRITICAL'
            WHEN P_RISK_SCORE >= 50 THEN 'HIGH'
            WHEN P_RISK_SCORE >= 25 THEN 'MEDIUM'
            ELSE 'LOW'
        END;

    -- 9. Build an explanation
    V_EXPLANATION :=
          'Critical findings: ' || V_CRITICAL
        || '; High findings: ' || V_HIGH
        || '; Medium findings: ' || V_MEDIUM
        || '; Low findings: ' || V_LOW
        || '; Failed checklist items: ' || V_FAILED
        || '; Actions required: ' || V_ACTION_REQUIRED
        || '; Corrective actions not completed: ' || V_ACTION_PENDING
        || '; Score capped at 100 where applicable.';

    -- 10. Save the assessment
    INSERT INTO RISK_ASSESSMENTS (
        INSPECTION_ID,
        RISK_SCORE,
        RISK_LEVEL,
        ASSESSMENT_METHOD,
        RISK_EXPLANATION,
        ASSESSED_BY
    )
    VALUES (
        P_INSPECTION_ID,
        P_RISK_SCORE,
        P_RISK_LEVEL,
        'RULE_BASED_V1',
        V_EXPLANATION,
        V_USER_ID
    );

    DBMS_OUTPUT.PUT_LINE('RISK ASSESSMENT SAVED');
    DBMS_OUTPUT.PUT_LINE('Inspection ID: ' || P_INSPECTION_ID);
    DBMS_OUTPUT.PUT_LINE('Risk Score: ' || P_RISK_SCORE);
    DBMS_OUTPUT.PUT_LINE('Risk Level: ' || P_RISK_LEVEL);

EXCEPTION
    WHEN NO_DATA_FOUND THEN
        RAISE_APPLICATION_ERROR(
            -20011, 'Current application user could not be identified.'
        );
END;
/

PROMPT ======================================================
PROMPT PART 11: VERIFY RISK PROCEDURE COMPILATION
PROMPT ======================================================

SELECT
    OBJECT_NAME,
    OBJECT_TYPE,
    STATUS
FROM USER_OBJECTS
WHERE OBJECT_NAME = 'CALCULATE_INSPECTION_RISK';

SELECT
    LINE,
    POSITION,
    TEXT
FROM USER_ERRORS
WHERE NAME = 'CALCULATE_INSPECTION_RISK'
ORDER BY SEQUENCE;

PROMPT ======================================================
PROMPT PART 12: TEST RISK ASSESSMENT PROCEDURE
PROMPT ======================================================

SET SERVEROUTPUT ON;

BEGIN
    SET_CURRENT_APP_USER('analyst_demo');
END;
/

DECLARE
    V_SCORE NUMBER;
    V_LEVEL VARCHAR2(20);
BEGIN
    CALCULATE_INSPECTION_RISK(
        P_INSPECTION_ID => 1,
        P_RISK_SCORE    => V_SCORE,
        P_RISK_LEVEL    => V_LEVEL
    );

    DBMS_OUTPUT.PUT_LINE('TEST COMPLETED');
    DBMS_OUTPUT.PUT_LINE('Calculated score: ' || V_SCORE);
    DBMS_OUTPUT.PUT_LINE('Calculated level: ' || V_LEVEL);
END;
/

COMMIT;

PROMPT ======================================================
PROMPT PART 13: VERIFY SAVED RISK ASSESSMENTS
PROMPT ======================================================

SELECT
    ASSESSMENT_ID,
    INSPECTION_ID,
    RISK_SCORE,
    RISK_LEVEL,
    ASSESSMENT_METHOD,
    RISK_EXPLANATION,
    ASSESSED_BY,
    ASSESSED_AT
FROM RISK_ASSESSMENTS
ORDER BY ASSESSMENT_ID;
PROMPT ================================================
PROMPT COMPACT RISK ASSESSMENT EVIDENCE
PROMPT ================================================

COLUMN RISK_LEVEL FORMAT A10
COLUMN METHOD FORMAT A16

SELECT
    ASSESSMENT_ID,
    INSPECTION_ID,
    RISK_SCORE,
    RISK_LEVEL,
    ASSESSMENT_METHOD AS METHOD,
    ASSESSED_BY,
    TO_CHAR(ASSESSED_AT, 'DD-MON-YYYY HH:MI PM') AS ASSESSED_AT
FROM RISK_ASSESSMENTS
ORDER BY ASSESSMENT_ID;


/*
============================================================
PART 14: RISK AND INSPECTION ANALYTICS
Purpose: Produce management reports from existing records.
These reports are read-only.
============================================================
*/

SET PAGESIZE 100
SET LINESIZE 180

PROMPT ================================================
PROMPT REPORT 1: OVERALL RISK DISTRIBUTION
PROMPT ================================================

SELECT
    RISK_LEVEL,
    COUNT(*) AS ASSESSMENT_COUNT,
    ROUND(AVG(RISK_SCORE), 2) AS AVERAGE_SCORE,
    MAX(RISK_SCORE) AS HIGHEST_SCORE
FROM RISK_ASSESSMENTS
GROUP BY RISK_LEVEL
ORDER BY
    CASE RISK_LEVEL
        WHEN 'CRITICAL' THEN 1
        WHEN 'HIGH' THEN 2
        WHEN 'MEDIUM' THEN 3
        WHEN 'LOW' THEN 4
    END;


PROMPT ================================================
PROMPT REPORT 2: LATEST RISK PER INSPECTION
PROMPT ================================================

SELECT
    INSPECTION_ID,
    RISK_SCORE,
    RISK_LEVEL,
    ASSESSMENT_METHOD,
    ASSESSED_AT
FROM (
    SELECT
        R.*,
        ROW_NUMBER() OVER (
            PARTITION BY INSPECTION_ID
            ORDER BY ASSESSED_AT DESC, ASSESSMENT_ID DESC
        ) AS RN
    FROM RISK_ASSESSMENTS R
)
WHERE RN = 1
ORDER BY RISK_SCORE DESC;


PROMPT ================================================
PROMPT REPORT 3: HIGH-PRIORITY FINDINGS
PROMPT ================================================

SELECT
    F.FINDING_ID,
    F.INSPECTION_ID,
    F.FINDING_CATEGORY,
    F.SEVERITY,
    F.FINDING_STATUS,
    F.REQUIRES_ACTION
FROM INSPECTION_FINDINGS F
WHERE F.SEVERITY IN ('HIGH', 'CRITICAL')
ORDER BY
    CASE F.SEVERITY
        WHEN 'CRITICAL' THEN 1
        WHEN 'HIGH' THEN 2
    END,
    F.FINDING_ID;


PROMPT ================================================
PROMPT REPORT 4: OUTSTANDING CORRECTIVE ACTIONS
PROMPT ================================================

SELECT
    ACTION_ID,
    FINDING_ID,
    ACTION_STATUS,
    ASSIGNED_DATE,
    DUE_DATE,
    COMPLETION_DATE
FROM CORRECTIVE_ACTIONS
WHERE COMPLETION_DATE IS NULL
ORDER BY DUE_DATE;


PROMPT ================================================
PROMPT REPORT 5: FIRE SAFETY FINDING CATEGORIES
PROMPT ================================================

SELECT
    FINDING_CATEGORY,
    COUNT(*) AS TOTAL_FINDINGS,
    SUM(CASE WHEN SEVERITY = 'CRITICAL'
        THEN 1 ELSE 0 END) AS CRITICAL_COUNT,
    SUM(CASE WHEN SEVERITY = 'HIGH'
        THEN 1 ELSE 0 END) AS HIGH_COUNT
FROM INSPECTION_FINDINGS
GROUP BY FINDING_CATEGORY
ORDER BY TOTAL_FINDINGS DESC;


PROMPT ================================================
PROMPT REPORT 6: INSPECTION MANAGEMENT SUMMARY
PROMPT ================================================

SELECT
    COUNT(*) AS TOTAL_INSPECTIONS,
    SUM(CASE WHEN INSPECTION_STATUS = 'COMPLETED'
        THEN 1 ELSE 0 END) AS COMPLETED_INSPECTIONS,
    SUM(CASE WHEN INSPECTION_STATUS = 'IN_PROGRESS'
        THEN 1 ELSE 0 END) AS IN_PROGRESS_INSPECTIONS,
    SUM(CASE WHEN INSPECTION_STATUS = 'SCHEDULED'
        THEN 1 ELSE 0 END) AS SCHEDULED_INSPECTIONS
FROM INSPECTIONS;


PROMPT ================================================
PROMPT END OF ANALYTICS REPORTS
PROMPT ================================================

/*
============================================================
PART 15: MANAGEMENT ACTION RECOMMENDATIONS
Purpose: Convert risk and inspection results into
actionable management recommendations.
============================================================*/

SET PAGESIZE 50
SET LINESIZE 160

PROMPT ================================================
PROMPT MANAGEMENT ACTION RECOMMENDATIONS
PROMPT ================================================

SELECT
    I.INSPECTION_ID,
    F.FINDING_CATEGORY,
    F.SEVERITY,
    F.FINDING_STATUS,
    C.ACTION_STATUS,
    C.DUE_DATE,
    CASE
        WHEN F.SEVERITY = 'CRITICAL'
            THEN 'URGENT: Escalate for immediate management review'
        WHEN F.SEVERITY = 'HIGH'
            THEN 'PRIORITY: Resolve the finding and verify corrective action'
        WHEN F.SEVERITY = 'MEDIUM'
            THEN 'SCHEDULE: Assign corrective action and monitor progress'
        ELSE
            'MONITOR: Include in the next inspection review'
    END AS MANAGEMENT_RECOMMENDATION
FROM INSPECTIONS I
JOIN INSPECTION_FINDINGS F
    ON I.INSPECTION_ID = F.INSPECTION_ID
LEFT JOIN CORRECTIVE_ACTIONS C
    ON F.FINDING_ID = C.FINDING_ID
ORDER BY
    CASE F.SEVERITY
        WHEN 'CRITICAL' THEN 1
        WHEN 'HIGH' THEN 2
        WHEN 'MEDIUM' THEN 3
        ELSE 4
    END,
    I.INSPECTION_ID;

PROMPT ================================================
PROMPT END OF PART 15
PROMPT ================================================

/*
============================================================
PART 16: ESTABLISHMENT DISTRIBUTION BY DISTRICT
Purpose: Identify districts with the largest numbers
of registered establishments in the 2017 census.
============================================================*/

SET PAGESIZE 100
SET LINESIZE 120

PROMPT ================================================
PROMPT ESTABLISHMENT DISTRIBUTION BY DISTRICT
PROMPT ================================================

SELECT
    DISTRICT_CODE,
    COUNT(*) AS ESTABLISHMENT_COUNT,
    ROUND(
        COUNT(*) * 100.0 /
        (SELECT COUNT(*) FROM ESTABLISHMENTS_CLEAN),
        2
    ) AS PERCENTAGE_OF_TOTAL
FROM ESTABLISHMENTS_CLEAN
WHERE DISTRICT_CODE IS NOT NULL
GROUP BY DISTRICT_CODE
ORDER BY ESTABLISHMENT_COUNT DESC;

PROMPT ================================================
PROMPT END OF PART 16
PROMPT ================================================


PROMPT ================================================
PROMPT TOP 5 PROVINCES BY ESTABLISHMENT COUNT
PROMPT ================================================

SELECT *
FROM (
    SELECT
        PROVINCE_CODE,
        COUNT(*) AS ESTABLISHMENT_COUNT,
        ROUND(
            COUNT(*) * 100.0 /
            (SELECT COUNT(*) FROM ESTABLISHMENTS_CLEAN),
            2
        ) AS PERCENTAGE_OF_TOTAL
    FROM ESTABLISHMENTS_CLEAN
    WHERE PROVINCE_CODE IS NOT NULL
    GROUP BY PROVINCE_CODE
    ORDER BY COUNT(*) DESC
)
WHERE ROWNUM <= 5;

PROMPT ================================================
PROMPT END OF PART 17
PROMPT ================================================

SET LINESIZE 100
SET PAGESIZE 30

COLUMN ACTIVITY_CODE FORMAT A15
COLUMN ESTABLISHMENT_COUNT FORMAT 999,999
COLUMN PERCENTAGE FORMAT 990.99

PROMPT ================================================
PROMPT TOP 10 ECONOMIC ACTIVITY CODES
PROMPT ================================================

SELECT *
FROM (
    SELECT
        SUBSTR(TRIM(ECONOMIC_ACTIVITY_CODE), 1, 15)
            AS ACTIVITY_CODE,
        COUNT(*) AS ESTABLISHMENT_COUNT,
        ROUND(
            COUNT(*) * 100 /
            (SELECT COUNT(*) FROM ESTABLISHMENTS_CLEAN),
            2
        ) AS PERCENTAGE
    FROM ESTABLISHMENTS_CLEAN
    WHERE ECONOMIC_ACTIVITY_CODE IS NOT NULL
    GROUP BY ECONOMIC_ACTIVITY_CODE
    ORDER BY COUNT(*) DESC
)
WHERE ROWNUM <= 10;

PROMPT ================================================
PROMPT END OF PART 18
PROMPT ================================================

/*
============================================================
PART 19: ESTABLISHMENT SIZE DISTRIBUTION
============================================================*/

SET LINESIZE 100
SET PAGESIZE 30

COLUMN SIZE_CATEGORY FORMAT A15

PROMPT ================================================
PROMPT ESTABLISHMENT SIZE DISTRIBUTION
PROMPT ================================================

SELECT
    CASE SIZE2
        WHEN '1' THEN 'MICRO'
        WHEN '2' THEN 'SMALL'
        WHEN '3' THEN 'MEDIUM'
        WHEN '4' THEN 'LARGE'
        WHEN '9999' THEN 'UNKNOWN'
        ELSE 'OTHER'
    END AS SIZE_CATEGORY,
    COUNT(*) AS ESTABLISHMENT_COUNT,
    ROUND(
        COUNT(*) * 100 /
        (SELECT COUNT(*) FROM ESTABLISHMENTS_CLEAN),
        2
    ) AS PERCENTAGE
FROM CENSUS_STAGING
GROUP BY
    CASE SIZE2
        WHEN '1' THEN 'MICRO'
        WHEN '2' THEN 'SMALL'
        WHEN '3' THEN 'MEDIUM'
        WHEN '4' THEN 'LARGE'
        WHEN '9999' THEN 'UNKNOWN'
        ELSE 'OTHER'
    END
ORDER BY ESTABLISHMENT_COUNT DESC;

PROMPT ================================================
PROMPT END OF PART 19
PROMPT ================================================

PROMPT ================================================
PROMPT CHECK ACTUAL SIZE2 VALUES
PROMPT ================================================

SELECT
    NVL(TRIM(TO_CHAR(SIZE2)), 'NULL') AS STORED_SIZE_CODE,
    COUNT(*) AS RECORD_COUNT
FROM CENSUS_STAGING
GROUP BY NVL(TRIM(TO_CHAR(SIZE2)), 'NULL')
ORDER BY RECORD_COUNT DESC;

PROMPT ================================================
PROMPT END OF SIZE2 CHECK
PROMPT ================================================


SET LINESIZE 100
SET PAGESIZE 30

COLUMN SIZE_CATEGORY FORMAT A15

PROMPT ================================================
PROMPT ESTABLISHMENT SIZE DISTRIBUTION
PROMPT ================================================

SELECT
    CASE TRIM(TO_CHAR(SIZE2))
        WHEN '1.0' THEN 'MICRO'
        WHEN '2.0' THEN 'SMALL'
        WHEN '3.0' THEN 'MEDIUM'
        WHEN '4.0' THEN 'LARGE'
        WHEN '9999.0' THEN 'UNKNOWN'
        ELSE 'OTHER'
    END AS SIZE_CATEGORY,
    COUNT(*) AS ESTABLISHMENT_COUNT,
    ROUND(
        COUNT(*) * 100 /
        (SELECT COUNT(*) FROM CENSUS_STAGING),
        2
    ) AS PERCENTAGE
FROM CENSUS_STAGING
GROUP BY
    CASE TRIM(TO_CHAR(SIZE2))
        WHEN '1.0' THEN 'MICRO'
        WHEN '2.0' THEN 'SMALL'
        WHEN '3.0' THEN 'MEDIUM'
        WHEN '4.0' THEN 'LARGE'
        WHEN '9999.0' THEN 'UNKNOWN'
        ELSE 'OTHER'
    END
ORDER BY ESTABLISHMENT_COUNT DESC;

PROMPT ================================================
PROMPT END OF PART 19
PROMPT ================================================

/*
============================================================
PART 20: MANAGER SEX CODE DISTRIBUTION
============================================================*/

SET LINESIZE 100
SET PAGESIZE 30

PROMPT ================================================
PROMPT MANAGER SEX CODE DISTRIBUTION
PROMPT ================================================

SELECT
    MANAGER_SEX_CODE,
    COUNT(*) AS ESTABLISHMENT_COUNT,
    ROUND(
        COUNT(*) * 100 /
        (SELECT COUNT(*) FROM ESTABLISHMENTS_CLEAN),
        2
    ) AS PERCENTAGE
FROM ESTABLISHMENTS_CLEAN
GROUP BY MANAGER_SEX_CODE
ORDER BY ESTABLISHMENT_COUNT DESC;

PROMPT ================================================
PROMPT END OF PART 20
PROMPT ================================================

/*
============================================================
PART 21: MANAGER AGE DISTRIBUTION
============================================================*/

SET LINESIZE 110
SET PAGESIZE 30

PROMPT ================================================
PROMPT MANAGER AGE DISTRIBUTION
PROMPT ================================================

SELECT
    AGE_GROUP,
    COUNT(*) AS ESTABLISHMENT_COUNT,
    ROUND(
        COUNT(*) * 100 /
        (SELECT COUNT(*) FROM ESTABLISHMENTS_CLEAN),
        2
    ) AS PERCENTAGE
FROM (
    SELECT
        CASE
            WHEN MANAGER_AGE = 9 THEN 'SPECIAL CODE 9'
            WHEN MANAGER_AGE BETWEEN 18 AND 29 THEN '18-29'
            WHEN MANAGER_AGE BETWEEN 30 AND 39 THEN '30-39'
            WHEN MANAGER_AGE BETWEEN 40 AND 49 THEN '40-49'
            WHEN MANAGER_AGE BETWEEN 50 AND 59 THEN '50-59'
            WHEN MANAGER_AGE >= 60 THEN '60+'
            ELSE 'OTHER / MISSING'
        END AS AGE_GROUP
    FROM ESTABLISHMENTS_CLEAN
)
GROUP BY AGE_GROUP
ORDER BY
    CASE AGE_GROUP
        WHEN '18-29' THEN 1
        WHEN '30-39' THEN 2
        WHEN '40-49' THEN 3
        WHEN '50-59' THEN 4
        WHEN '60+' THEN 5
        WHEN 'SPECIAL CODE 9' THEN 6
        ELSE 7
    END;

PROMPT ================================================
PROMPT END OF PART 21
PROMPT ================================================
