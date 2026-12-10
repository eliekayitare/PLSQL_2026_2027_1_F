CREATE OR REPLACE TRIGGER LG_TRG_USER_HISTORY
AFTER INSERT OR UPDATE OF ACCOUNT_STATUS
ON LG_USERS
FOR EACH ROW
DECLARE
    v_action VARCHAR2(20);
    v_old_value VARCHAR2(4000);
    v_new_value VARCHAR2(4000);
BEGIN
    IF INSERTING THEN
        v_action := 'INSERT';
        v_new_value :=
            'USERNAME=' || :NEW.USERNAME ||
            '; STATUS=' || :NEW.ACCOUNT_STATUS;

    ELSIF UPDATING THEN
        v_action := 'UPDATE';

        v_old_value :=
            'USERNAME=' || :OLD.USERNAME ||
            '; STATUS=' || :OLD.ACCOUNT_STATUS;

        v_new_value :=
            'USERNAME=' || :NEW.USERNAME ||
            '; STATUS=' || :NEW.ACCOUNT_STATUS;
    END IF;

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
        'USER_ACCOUNT_CHANGE',
        'LG_USERS',
        TO_CHAR(:NEW.USER_ID),
        v_action,
        v_old_value,
        v_new_value,
        SYS_CONTEXT('LOANGUARD_CTX', 'USERNAME'),
        SYS_CONTEXT('USERENV', 'SESSION_USER'),
        SYSTIMESTAMP
    );
END;
/