CREATE OR REPLACE TRIGGER trg_audit_readings
AFTER INSERT OR UPDATE OR DELETE
ON electricity_readings
FOR EACH ROW
BEGIN
    IF INSERTING THEN
        INSERT INTO audit_log (
            action_type,
            table_name,
            record_id,
            action_details,
            action_timestamp
        )
        VALUES (
            'INSERT',
            'ELECTRICITY_READINGS',
            :NEW.reading_id,
            'New electricity reading inserted.',
            SYSTIMESTAMP
        );

    ELSIF UPDATING THEN
        INSERT INTO audit_log (
            action_type,
            table_name,
            record_id,
            action_details,
            action_timestamp
        )
        VALUES (
            'UPDATE',
            'ELECTRICITY_READINGS',
            :NEW.reading_id,
            'Electricity reading updated.',
            SYSTIMESTAMP
        );

    ELSIF DELETING THEN
        INSERT INTO audit_log (
            action_type,
            table_name,
            record_id,
            action_details,
            action_timestamp
        )
        VALUES (
            'DELETE',
            'ELECTRICITY_READINGS',
            :OLD.reading_id,
            'Electricity reading deleted.',
            SYSTIMESTAMP
        );
    END IF;
END;
/

SELECT
    trigger_name,
    status,
    triggering_event,
    table_name
FROM user_triggers
WHERE trigger_name = 'TRG_AUDIT_READINGS';



CREATE OR REPLACE TRIGGER trg_audit_bills
AFTER INSERT OR UPDATE OR DELETE
ON electricity_bills
FOR EACH ROW
BEGIN
    IF INSERTING THEN
        INSERT INTO audit_log (
            action_type,
            table_name,
            record_id,
            action_details,
            action_timestamp
        )
        VALUES (
            'INSERT',
            'ELECTRICITY_BILLS',
            :NEW.bill_id,
            'New electricity bill generated.',
            SYSTIMESTAMP
        );

    ELSIF UPDATING THEN
        INSERT INTO audit_log (
            action_type,
            table_name,
            record_id,
            action_details,
            action_timestamp
        )
        VALUES (
            'UPDATE',
            'ELECTRICITY_BILLS',
            :NEW.bill_id,
            'Electricity bill updated.',
            SYSTIMESTAMP
        );

    ELSIF DELETING THEN
        INSERT INTO audit_log (
            action_type,
            table_name,
            record_id,
            action_details,
            action_timestamp
        )
        VALUES (
            'DELETE',
            'ELECTRICITY_BILLS',
            :OLD.bill_id,
            'Electricity bill deleted.',
            SYSTIMESTAMP
        );
    END IF;
END;
/


SELECT
    trigger_name,
    status,
    table_name
FROM user_triggers
WHERE trigger_name IN (
    'TRG_AUDIT_READINGS',
    'TRG_AUDIT_BILLS'
);