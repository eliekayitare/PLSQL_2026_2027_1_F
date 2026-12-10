CREATE OR REPLACE TRIGGER LG_TRG_ROLE_HISTORY
AFTER INSERT OR DELETE
ON LG_USER_ROLES
FOR EACH ROW
DECLARE
    v_action VARCHAR2(20);
    v_old_value VARCHAR2(4000);
    v_new_value VARCHAR2(4000);
    v_username VARCHAR2(50);
    v_role_name VARCHAR2(50);
BEGIN
    IF INSERTING THEN
        v_action := 'INSERT';

        SELECT USERNAME
        INTO v_username
        FROM LG_USERS
        WHERE USER_ID = :NEW.USER_ID;

        SELECT ROLE_NAME
        INTO v_role_name
        FROM LG_ROLES
        WHERE ROLE_ID = :NEW.ROLE_ID;

        v_new_value :=
            'USERNAME=' || v_username ||
            '; ROLE=' || v_role_name ||
            '; ROLE_ID=' || :NEW.ROLE_ID;

    ELSIF DELETING THEN
        v_action := 'DELETE';

        SELECT USERNAME
        INTO v_username
        FROM LG_USERS
        WHERE USER_ID = :OLD.USER_ID;

        SELECT ROLE_NAME
        INTO v_role_name
        FROM LG_ROLES
        WHERE ROLE_ID = :OLD.ROLE_ID;

        v_old_value :=
            'USERNAME=' || v_username ||
            '; ROLE=' || v_role_name ||
            '; ROLE_ID=' || :OLD.ROLE_ID;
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
        'ROLE_ASSIGNMENT_CHANGE',
        'LG_USER_ROLES',
        TO_CHAR(CASE WHEN INSERTING THEN :NEW.USER_ID
                     ELSE :OLD.USER_ID END),
        v_action,
        v_old_value,
        v_new_value,
        SYS_CONTEXT('LOANGUARD_CTX', 'USERNAME'),
        SYS_CONTEXT('USERENV', 'SESSION_USER'),
        SYSTIMESTAMP
    );
END;
/