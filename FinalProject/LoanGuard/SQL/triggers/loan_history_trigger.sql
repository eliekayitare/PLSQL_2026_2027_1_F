CREATE OR REPLACE TRIGGER LG_TRG_LOAN_HISTORY
AFTER INSERT OR UPDATE OR DELETE
ON LG_LOANS
FOR EACH ROW
DECLARE
    v_action VARCHAR2(20);
    v_old_value VARCHAR2(4000);
    v_new_value VARCHAR2(4000);
    v_changed_by VARCHAR2(50);
BEGIN
    IF INSERTING THEN
        v_action := 'INSERT';

        v_new_value :=
            'AMOUNT=' || :NEW.LOAN_AMNT ||
            '; RATE=' || :NEW.INT_RATE ||
            '; INSTALLMENT=' || :NEW.INSTALLMENT;

    ELSIF UPDATING THEN
        v_action := 'UPDATE';

        v_old_value :=
            'AMOUNT=' || :OLD.LOAN_AMNT ||
            '; RATE=' || :OLD.INT_RATE ||
            '; INSTALLMENT=' || :OLD.INSTALLMENT;

        v_new_value :=
            'AMOUNT=' || :NEW.LOAN_AMNT ||
            '; RATE=' || :NEW.INT_RATE ||
            '; INSTALLMENT=' || :NEW.INSTALLMENT;

    ELSE
        v_action := 'DELETE';

        v_old_value :=
            'AMOUNT=' || :OLD.LOAN_AMNT ||
            '; RATE=' || :OLD.INT_RATE ||
            '; INSTALLMENT=' || :OLD.INSTALLMENT;
    END IF;

    v_changed_by :=
        SYS_CONTEXT('LOANGUARD_CTX', 'USERNAME');

    INSERT INTO LG_EVENT_HISTORY (
        EVENT_TYPE,
        TABLE_NAME,
        RECORD_ID,
        ACTION_TYPE,
        OLD_VALUE,
        NEW_VALUE,
        CHANGED_BY,
        DB_SESSION_USER,
        CHANGED_AT
    )
    VALUES (
        'LOAN_CHANGE',
        'LG_LOANS',
        CASE
            WHEN DELETING THEN TO_CHAR(:OLD.LOAN_ID)
            ELSE TO_CHAR(:NEW.LOAN_ID)
        END,
        v_action,
        v_old_value,
        v_new_value,
        v_changed_by,
        SYS_CONTEXT('USERENV', 'SESSION_USER'),
        SYSTIMESTAMP
    );
END;
/