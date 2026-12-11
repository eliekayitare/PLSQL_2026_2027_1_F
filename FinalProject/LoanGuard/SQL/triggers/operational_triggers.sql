
-- TRIGGER 1:
-- Automatically derives REVIEW_REQUIRED from the two quality flags.

CREATE OR REPLACE TRIGGER LG_TRG_QUALITY_ENFORCE
BEFORE INSERT OR UPDATE OF
    DTI_QUALITY_FLAG,
    INCOME_QUALITY_FLAG,
    REVIEW_REQUIRED
ON LG_DATA_QUALITY
FOR EACH ROW
BEGIN
    IF NVL(:NEW.DTI_QUALITY_FLAG, 'REVIEW') = 'OK'
       AND NVL(:NEW.INCOME_QUALITY_FLAG, 'REVIEW') = 'OK'
    THEN
        :NEW.REVIEW_REQUIRED := 'N';
    ELSE
        :NEW.REVIEW_REQUIRED := 'Y';
    END IF;
END;
/

-- TRIGGER 2:
-- Blocks approval or rejection when the loan requires manual review.

CREATE OR REPLACE TRIGGER LG_TRG_DECISION_GUARD
BEFORE INSERT OR UPDATE OF LOAN_ID, DECISION_STATUS
ON LG_LOAN_DECISIONS
FOR EACH ROW
DECLARE
    v_review_required LG_DATA_QUALITY.REVIEW_REQUIRED%TYPE;
BEGIN
    IF :NEW.DECISION_STATUS IN ('APPROVED', 'REJECTED') THEN
        BEGIN
            SELECT REVIEW_REQUIRED
            INTO v_review_required
            FROM LG_DATA_QUALITY
            WHERE LOAN_ID = :NEW.LOAN_ID;
        EXCEPTION
            WHEN NO_DATA_FOUND THEN
                RAISE_APPLICATION_ERROR(
                    -20031,
                    'Decision blocked: loan has no data-quality assessment.'
                );
        END;

        IF v_review_required = 'Y' THEN
            RAISE_APPLICATION_ERROR(
                -20032,
                'Decision blocked: loan requires manual review.'
            );
        END IF;
    END IF;
END;
/

-- TRIGGER 3:
-- Automatically queues every newly inserted MANUAL_REVIEW decision.

CREATE OR REPLACE TRIGGER LG_TRG_REVIEW_QUEUE
AFTER INSERT ON LG_LOAN_DECISIONS
FOR EACH ROW
WHEN (NEW.DECISION_STATUS = 'MANUAL_REVIEW')
BEGIN
    INSERT INTO LG_REVIEW_QUEUE (
        DECISION_ID,
        LOAN_ID
    )
    VALUES (
        :NEW.DECISION_ID,
        :NEW.LOAN_ID
    );
END;
/

-- TRIGGER 4:
-- Automatically creates an alert for model predictions classified
-- as BAD_RISK_FLAG. The model's configured classification threshold
-- determines that classification.

CREATE OR REPLACE TRIGGER LG_TRG_RISK_ALERT
AFTER INSERT ON LG_PREDICTION_HISTORY
FOR EACH ROW
WHEN (NEW.PREDICTED_CLASS = 'BAD_RISK_FLAG')
BEGIN
    INSERT INTO LG_RISK_ALERTS (
        PREDICTION_ID,
        LOAN_ID,
        BAD_PROBABILITY,
        ALERT_LEVEL
    )
    VALUES (
        :NEW.PREDICTION_ID,
        :NEW.LOAN_ID,
        :NEW.BAD_LOAN_PROBABILITY,
        CASE
            WHEN :NEW.BAD_LOAN_PROBABILITY >= 0.50
            THEN 'HIGH'
            ELSE 'ELEVATED'
        END
    );
END;
/
