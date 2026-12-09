DECLARE
    v_household_id NUMBER;
BEGIN
    INSERT INTO households (
        household_name,
        address,
        city
    )
    VALUES (
        'UCI Sample Household',
        'Not provided in dataset',
        'Not provided'
    )
    RETURNING household_id INTO v_household_id;

    INSERT INTO meters (
        household_id,
        meter_number,
        meter_type,
        meter_status
    )
    VALUES (
        v_household_id,
        'UCI-METER-001',
        'DATASET',
        'ACTIVE'
    );

    COMMIT;
END;
/


SELECT
    h.household_id,
    h.household_name,
    m.meter_id,
    m.meter_number,
    m.meter_status
FROM households h
JOIN meters m
    ON h.household_id = m.household_id
WHERE m.meter_number = 'UCI-METER-001';