---------------------------------------------------
procedure_name:PR_RECORD_PRODUCTION
--------------------------------------------------
CREATE OR REPLACE PROCEDURE PR_RECORD_PRODUCTION (
    P_RECORD_ID          IN NUMBER,
    P_PLAN_ID            IN NUMBER,
    P_QUANTITY_HARVESTED IN NUMBER,
    P_REMAINING_QUANTITY IN NUMBER DEFAULT 0
)
IS
    V_PLAN_COUNT NUMBER;
BEGIN
    -- Validate the production plan
    SELECT COUNT(*)
    INTO V_PLAN_COUNT
    FROM PRODUCTION_PLAN
    WHERE PLAN_ID = P_PLAN_ID;

    IF V_PLAN_COUNT = 0 THEN
        RAISE_APPLICATION_ERROR(
            -20001,
            'Production plan does not exist.'
        );
    END IF;

    -- Validate harvested quantity
    IF P_QUANTITY_HARVESTED < 0
       OR P_REMAINING_QUANTITY < 0 THEN
        RAISE_APPLICATION_ERROR(
            -20002,
            'Production quantities cannot be negative.'
        );
    END IF;

    -- Insert production record
    INSERT INTO PRODUCTION_RECORD (
        RECORD_ID,
        PLAN_ID,
        QUANTITY_HARVESTED_KG,
        REMAINING_QUANTITY_KG
    )
    VALUES (
        P_RECORD_ID,
        P_PLAN_ID,
        P_QUANTITY_HARVESTED,
        P_REMAINING_QUANTITY
    );

    DBMS_OUTPUT.PUT_LINE(
        'Production record successfully created.'
    );

END PR_RECORD_PRODUCTION;
/
--------------------------------------------
procedure_name: PR_UPDATE_PRODUCTION
--------------------------------------------
CREATE OR REPLACE PROCEDURE PR_UPDATE_PRODUCTION (
    P_RECORD_ID          IN NUMBER,
    P_QUANTITY_HARVESTED IN NUMBER,
    P_REMAINING_QUANTITY IN NUMBER
)
IS
    V_COUNT NUMBER;
BEGIN
    IF P_QUANTITY_HARVESTED < 0 OR P_REMAINING_QUANTITY < 0 THEN
        RAISE_APPLICATION_ERROR(-20010, 'Quantities cannot be negative.');
    END IF;

    SELECT COUNT(*)
    INTO V_COUNT
    FROM PRODUCTION_RECORD
    WHERE RECORD_ID = P_RECORD_ID;

    IF V_COUNT = 0 THEN
        RAISE_APPLICATION_ERROR(-20011, 'Production record not found.');
    END IF;

    UPDATE PRODUCTION_RECORD
    SET QUANTITY_HARVESTED_KG = P_QUANTITY_HARVESTED,
        REMAINING_QUANTITY_KG = P_REMAINING_QUANTITY
    WHERE RECORD_ID = P_RECORD_ID;

    DBMS_OUTPUT.PUT_LINE('Production record updated successfully.');

END PR_UPDATE_PRODUCTION;
/
-------------------------------------------
procedure_name:PR_RECEIVE_STOCK
------------------------------------------
CREATE OR REPLACE PROCEDURE PR_RECEIVE_STOCK (
    P_MOVEMENT_ID IN NUMBER,
    P_WAREHOUSE_ID IN NUMBER,
    P_CROP_ID IN NUMBER,
    P_USER_ID IN NUMBER,
    P_QUANTITY_KG IN NUMBER
)
IS
    V_CAPACITY NUMBER;
    V_CURRENT_STOCK NUMBER;
BEGIN
    IF P_QUANTITY_KG <= 0 THEN
        RAISE_APPLICATION_ERROR(-20020, 'Quantity must be greater than zero.');
    END IF;

    SELECT STORAGE_CAPACITY_KG
    INTO V_CAPACITY
    FROM WAREHOUSE
    WHERE WAREHOUSE_ID = P_WAREHOUSE_ID;

    SELECT NVL(SUM(
        CASE
            WHEN MOVEMENT_TYPE = 'IN' THEN QUANTITY_KG
            WHEN MOVEMENT_TYPE = 'OUT' THEN -QUANTITY_KG
            ELSE 0
        END
    ), 0)
    INTO V_CURRENT_STOCK
    FROM STOCK_MOVEMENT
    WHERE WAREHOUSE_ID = P_WAREHOUSE_ID;

    IF V_CAPACITY IS NOT NULL
       AND V_CURRENT_STOCK + P_QUANTITY_KG > V_CAPACITY THEN
        RAISE_APPLICATION_ERROR(-20021, 'Warehouse capacity exceeded.');
    END IF;

    INSERT INTO STOCK_MOVEMENT (
        MOVEMENT_ID,
        WAREHOUSE_ID,
        CROP_ID,
        USER_ID,
        MOVEMENT_TYPE,
        QUANTITY_KG,
        MOVEMENT_DATE
    )
    VALUES (
        P_MOVEMENT_ID,
        P_WAREHOUSE_ID,
        P_CROP_ID,
        P_USER_ID,
        'IN',
        P_QUANTITY_KG,
        SYSDATE
    );

    DBMS_OUTPUT.PUT_LINE('Stock received successfully.');

END PR_RECEIVE_STOCK;
/
------------------------------------
procedure_name: PR_ISSUE_STOCK
-----------------------------------
CREATE OR REPLACE PROCEDURE PR_ISSUE_STOCK (
    P_MOVEMENT_ID IN NUMBER,
    P_WAREHOUSE_ID IN NUMBER,
    P_CROP_ID IN NUMBER,
    P_USER_ID IN NUMBER,
    P_QUANTITY_KG IN NUMBER
)
IS
    V_AVAILABLE_STOCK NUMBER;
BEGIN
    IF P_QUANTITY_KG <= 0 THEN
        RAISE_APPLICATION_ERROR(-20030, 'Quantity must be greater than zero.');
    END IF;

    SELECT NVL(SUM(
        CASE
            WHEN MOVEMENT_TYPE = 'IN' THEN QUANTITY_KG
            WHEN MOVEMENT_TYPE = 'OUT' THEN -QUANTITY_KG
            ELSE 0
        END
    ), 0)
    INTO V_AVAILABLE_STOCK
    FROM STOCK_MOVEMENT
    WHERE WAREHOUSE_ID = P_WAREHOUSE_ID
      AND CROP_ID = P_CROP_ID;

    IF P_QUANTITY_KG > V_AVAILABLE_STOCK THEN
        RAISE_APPLICATION_ERROR(-20031, 'Insufficient available stock.');
    END IF;

    INSERT INTO STOCK_MOVEMENT (
        MOVEMENT_ID,
        WAREHOUSE_ID,
        CROP_ID,
        USER_ID,
        MOVEMENT_TYPE,
        QUANTITY_KG,
        MOVEMENT_DATE
    )
    VALUES (
        P_MOVEMENT_ID,
        P_WAREHOUSE_ID,
        P_CROP_ID,
        P_USER_ID,
        'OUT',
        P_QUANTITY_KG,
        SYSDATE
    );

    DBMS_OUTPUT.PUT_LINE('Stock issued successfully.');

END PR_ISSUE_STOCK;
/
-------------------------------
procedure_name:PR_RECORD_POST_HARVEST_LOSS
-------------------------------------
CREATE OR REPLACE PROCEDURE PR_RECORD_POST_HARVEST_LOSS (
    P_LOSS_ID IN NUMBER,
    P_RECORD_ID IN NUMBER,
    P_INSECT_DAMAGE_KG IN NUMBER DEFAULT 0,
    P_ANIMAL_DAMAGE_KG IN NUMBER DEFAULT 0,
    P_FALLEN_CROP_KG IN NUMBER DEFAULT 0,
    P_HARVESTING_LOSS_KG IN NUMBER DEFAULT 0,
    P_TRANSPORTATION_LOSS_KG IN NUMBER DEFAULT 0
)
IS
    V_TOTAL_LOSS NUMBER(14,2);
    V_HARVESTED NUMBER(14,2);
    V_COUNT NUMBER;
BEGIN
    IF NVL(P_INSECT_DAMAGE_KG, 0) < 0
       OR NVL(P_ANIMAL_DAMAGE_KG, 0) < 0
       OR NVL(P_FALLEN_CROP_KG, 0) < 0
       OR NVL(P_HARVESTING_LOSS_KG, 0) < 0
       OR NVL(P_TRANSPORTATION_LOSS_KG, 0) < 0 THEN
        RAISE_APPLICATION_ERROR(-20040, 'Loss quantities cannot be negative.');
    END IF;

    SELECT COUNT(*)
    INTO V_COUNT
    FROM PRODUCTION_RECORD
    WHERE RECORD_ID = P_RECORD_ID;

    IF V_COUNT = 0 THEN
        RAISE_APPLICATION_ERROR(-20041, 'Production record not found.');
    END IF;

    SELECT COUNT(*)
    INTO V_COUNT
    FROM POST_HARVEST_LOSS
    WHERE RECORD_ID = P_RECORD_ID;

    IF V_COUNT > 0 THEN
        RAISE_APPLICATION_ERROR(-20042, 'Loss record already exists.');
    END IF;

    SELECT NVL(QUANTITY_HARVESTED_KG, 0)
    INTO V_HARVESTED
    FROM PRODUCTION_RECORD
    WHERE RECORD_ID = P_RECORD_ID;

    V_TOTAL_LOSS :=
          NVL(P_INSECT_DAMAGE_KG, 0)
        + NVL(P_ANIMAL_DAMAGE_KG, 0)
        + NVL(P_FALLEN_CROP_KG, 0)
        + NVL(P_HARVESTING_LOSS_KG, 0)
        + NVL(P_TRANSPORTATION_LOSS_KG, 0);

    IF V_TOTAL_LOSS > V_HARVESTED THEN
        RAISE_APPLICATION_ERROR(-20043, 'Total losses exceed harvested quantity.');
    END IF;

    INSERT INTO POST_HARVEST_LOSS (
        LOSS_ID,
        RECORD_ID,
        TOTAL_LOSS_KG,
        INSECT_DAMAGE_KG,
        ANIMAL_DAMAGE_KG,
        FALLEN_CROP_KG,
        HARVESTING_LOSS_KG,
        TRANSPORTATION_LOSS_KG
    )
    VALUES (
        P_LOSS_ID,
        P_RECORD_ID,
        V_TOTAL_LOSS,
        P_INSECT_DAMAGE_KG,
        P_ANIMAL_DAMAGE_KG,
        P_FALLEN_CROP_KG,
        P_HARVESTING_LOSS_KG,
        P_TRANSPORTATION_LOSS_KG
    );

    DBMS_OUTPUT.PUT_LINE('Post-harvest loss recorded successfully.');

END PR_RECORD_POST_HARVEST_LOSS;
/
----------------------------------------
procedure_name:PR_RECORD_DISTRIBUTION
--------------------------------------
CREATE OR REPLACE PROCEDURE PR_RECORD_DISTRIBUTION (
    P_DISTRIBUTION_ID IN NUMBER,
    P_MOVEMENT_ID IN NUMBER,
    P_DESTINATION_LOCATION_ID IN NUMBER,
    P_USER_ID IN NUMBER,
    P_QUANTITY_DISTRIBUTED IN NUMBER
)
IS
    V_MOVEMENT_TYPE VARCHAR2(10);
    V_MOVEMENT_QUANTITY NUMBER(14,2);
    V_WAREHOUSE_LOCATION NUMBER;
    V_COUNT NUMBER;
BEGIN
    IF P_QUANTITY_DISTRIBUTED <= 0 THEN
        RAISE_APPLICATION_ERROR(-20050, 'Distribution quantity must be positive.');
    END IF;

    SELECT COUNT(*)
    INTO V_COUNT
    FROM LOCATION
    WHERE LOCATION_ID = P_DESTINATION_LOCATION_ID;

    IF V_COUNT = 0 THEN
        RAISE_APPLICATION_ERROR(-20051, 'Destination location not found.');
    END IF;

    SELECT SM.MOVEMENT_TYPE,
           SM.QUANTITY_KG,
           W.LOCATION_ID
    INTO V_MOVEMENT_TYPE,
         V_MOVEMENT_QUANTITY,
         V_WAREHOUSE_LOCATION
    FROM STOCK_MOVEMENT SM
    JOIN WAREHOUSE W
        ON SM.WAREHOUSE_ID = W.WAREHOUSE_ID
    WHERE SM.MOVEMENT_ID = P_MOVEMENT_ID;

    IF V_MOVEMENT_TYPE <> 'OUT' THEN
        RAISE_APPLICATION_ERROR(-20052, 'Only outgoing movements can be distributed.');
    END IF;

    IF P_DESTINATION_LOCATION_ID = V_WAREHOUSE_LOCATION THEN
        RAISE_APPLICATION_ERROR(-20053, 'Destination must differ from warehouse location.');
    END IF;

    IF P_QUANTITY_DISTRIBUTED > V_MOVEMENT_QUANTITY THEN
        RAISE_APPLICATION_ERROR(-20054, 'Distribution exceeds outgoing quantity.');
    END IF;

    SELECT COUNT(*)
    INTO V_COUNT
    FROM DISTRIBUTION
    WHERE MOVEMENT_ID = P_MOVEMENT_ID;

    IF V_COUNT > 0 THEN
        RAISE_APPLICATION_ERROR(-20055, 'This movement has already been distributed.');
    END IF;

    INSERT INTO DISTRIBUTION (
        DISTRIBUTION_ID,
        MOVEMENT_ID,
        DESTINATION_LOCATION_ID,
        USER_ID,
        QUANTITY_DISTRIBUTED_KG,
        DISTRIBUTION_DATE
    )
    VALUES (
        P_DISTRIBUTION_ID,
        P_MOVEMENT_ID,
        P_DESTINATION_LOCATION_ID,
        P_USER_ID,
        P_QUANTITY_DISTRIBUTED,
        SYSDATE
    );

    DBMS_OUTPUT.PUT_LINE('Food distribution recorded successfully.');

END PR_RECORD_DISTRIBUTION;
/
