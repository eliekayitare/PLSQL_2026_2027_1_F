------------------------------------
trigger:TRG_PRODUCTION_VALIDATE
------------------------------------

CREATE OR REPLACE TRIGGER TRG_PRODUCTION_VALIDATE
BEFORE INSERT OR UPDATE ON PRODUCTION_RECORD
FOR EACH ROW
BEGIN
    IF NVL(:NEW.QUANTITY_HARVESTED_KG, 0) < 0 THEN
        RAISE_APPLICATION_ERROR(
            -20001,
            'Harvested quantity cannot be negative.'
        );
    END IF;

    IF NVL(:NEW.REMAINING_QUANTITY_KG, 0) < 0 THEN
        RAISE_APPLICATION_ERROR(
            -20002,
            'Remaining quantity cannot be negative.'
        );
    END IF;
END;
/
----------------------------------------------
--trigger:TRG_SEASON_VALIDATE
--------------------------------------------
CREATE OR REPLACE TRIGGER TRG_SEASON_VALIDATE
BEFORE INSERT OR UPDATE ON AGRICULTURAL_SEASON
FOR EACH ROW
BEGIN
    IF :NEW.START_DATE IS NOT NULL
       AND :NEW.END_DATE IS NOT NULL
       AND :NEW.END_DATE <= :NEW.START_DATE THEN

        RAISE_APPLICATION_ERROR(
            -20003,
            'Season end date must be later than start date.'
        );
    END IF;
END;
/
----------------------------------------------------
--trigger:TRG_WAREHOUSE_VALIDATE
---------------------------------------------------
CREATE OR REPLACE TRIGGER TRG_WAREHOUSE_VALIDATE
BEFORE INSERT OR UPDATE ON WAREHOUSE
FOR EACH ROW
BEGIN
    IF :NEW.STORAGE_CAPACITY_KG IS NOT NULL
       AND :NEW.STORAGE_CAPACITY_KG <= 0 THEN

        RAISE_APPLICATION_ERROR(
            -20004,
            'Warehouse capacity must be greater than zero.'
        );
    END IF;
END;
/
-------------------------------------------------------
--trigger:TRG_STOCK_MOVEMENT_VALIDATE
----------------------------------------------------
CREATE OR REPLACE TRIGGER TRG_STOCK_MOVEMENT_VALIDATE
BEFORE INSERT OR UPDATE ON STOCK_MOVEMENT
FOR EACH ROW
BEGIN
    IF :NEW.QUANTITY_KG <= 0 THEN
        RAISE_APPLICATION_ERROR(
            -20005,
            'Stock movement quantity must be greater than zero.'
        );
    END IF;

    IF UPPER(:NEW.MOVEMENT_TYPE) NOT IN ('IN', 'OUT') THEN
        RAISE_APPLICATION_ERROR(
            -20006,
            'Movement type must be IN or OUT.'
        );
    END IF;

    :NEW.MOVEMENT_TYPE := UPPER(:NEW.MOVEMENT_TYPE);

    IF :NEW.MOVEMENT_DATE IS NULL THEN
        :NEW.MOVEMENT_DATE := SYSDATE;
    END IF;
END;
/
---------------------------------------------
--trigger:TRG_STOCK_CAPACITY_CHECK
--------------------------------------------

CREATE OR REPLACE TRIGGER TRG_STOCK_CAPACITY_CHECK
AFTER INSERT OR UPDATE OR DELETE ON STOCK_MOVEMENT
DECLARE
    V_TOTAL_STOCK NUMBER;
BEGIN

    -- Check warehouse storage capacity
    FOR W IN (
        SELECT
            WH.WAREHOUSE_ID,
            WH.STORAGE_CAPACITY_KG,
            NVL(SUM(
                CASE
                    WHEN SM.MOVEMENT_TYPE = 'IN'
                    THEN SM.QUANTITY_KG
                    WHEN SM.MOVEMENT_TYPE = 'OUT'
                    THEN -SM.QUANTITY_KG
                    ELSE 0
                END
            ), 0) AS CURRENT_STOCK
        FROM WAREHOUSE WH
        LEFT JOIN STOCK_MOVEMENT SM
            ON WH.WAREHOUSE_ID = SM.WAREHOUSE_ID
        GROUP BY
            WH.WAREHOUSE_ID,
            WH.STORAGE_CAPACITY_KG
    )
    LOOP
        IF W.CURRENT_STOCK < 0 THEN
            RAISE_APPLICATION_ERROR(
                -20007,
                'Insufficient warehouse stock.'
            );
        END IF;

        IF W.CURRENT_STOCK > W.STORAGE_CAPACITY_KG THEN
            RAISE_APPLICATION_ERROR(
                -20008,
                'Warehouse storage capacity exceeded.'
            );
        END IF;
    END LOOP;

END;
/
-------------------------------------------------------
--trigger:TRG_POST_HARVEST_LOSS
------------------------------------------------------

CREATE OR REPLACE TRIGGER TRG_POST_HARVEST_LOSS
BEFORE INSERT OR UPDATE ON POST_HARVEST_LOSS
FOR EACH ROW
DECLARE
    V_HARVESTED NUMBER;
BEGIN

    :NEW.TOTAL_LOSS_KG :=
          NVL(:NEW.INSECT_DAMAGE_KG, 0)
        + NVL(:NEW.ANIMAL_DAMAGE_KG, 0)
        + NVL(:NEW.FALLEN_CROP_KG, 0)
        + NVL(:NEW.HARVESTING_LOSS_KG, 0)
        + NVL(:NEW.TRANSPORTATION_LOSS_KG, 0);

    IF :NEW.TOTAL_LOSS_KG < 0 THEN
        RAISE_APPLICATION_ERROR(
            -20009,
            'Loss quantities cannot be negative.'
        );
    END IF;

    SELECT QUANTITY_HARVESTED_KG
    INTO V_HARVESTED
    FROM PRODUCTION_RECORD
    WHERE RECORD_ID = :NEW.RECORD_ID;

    IF :NEW.TOTAL_LOSS_KG > NVL(V_HARVESTED, 0) THEN
        RAISE_APPLICATION_ERROR(
            -20010,
            'Total post-harvest loss cannot exceed harvested quantity.'
        );
    END IF;

END;
/
--------------------------------------------------
--trigger:TRG_DISTRIBUTION_VALIDATE
-------------------------------------------------

CREATE OR REPLACE TRIGGER TRG_DISTRIBUTION_VALIDATE
BEFORE INSERT OR UPDATE ON DISTRIBUTION
FOR EACH ROW
DECLARE
    V_MOVEMENT_TYPE STOCK_MOVEMENT.MOVEMENT_TYPE%TYPE;
    V_MOVEMENT_DATE STOCK_MOVEMENT.MOVEMENT_DATE%TYPE;
    V_MOVEMENT_QTY STOCK_MOVEMENT.QUANTITY_KG%TYPE;
BEGIN

    IF :NEW.QUANTITY_DISTRIBUTED_KG <= 0 THEN
        RAISE_APPLICATION_ERROR(
            -20011,
            'Distribution quantity must be greater than zero.'
        );
    END IF;

    SELECT
        MOVEMENT_TYPE,
        MOVEMENT_DATE,
        QUANTITY_KG
    INTO
        V_MOVEMENT_TYPE,
        V_MOVEMENT_DATE,
        V_MOVEMENT_QTY
    FROM STOCK_MOVEMENT
    WHERE MOVEMENT_ID = :NEW.MOVEMENT_ID;

    IF V_MOVEMENT_TYPE <> 'OUT' THEN
        RAISE_APPLICATION_ERROR(
            -20012,
            'Distribution must reference an outgoing stock movement.'
        );
    END IF;

    IF :NEW.QUANTITY_DISTRIBUTED_KG > V_MOVEMENT_QTY THEN
        RAISE_APPLICATION_ERROR(
            -20013,
            'Distribution cannot exceed outgoing stock quantity.'
        );
    END IF;

    IF :NEW.DISTRIBUTION_DATE IS NULL THEN
        :NEW.DISTRIBUTION_DATE := SYSDATE;
    END IF;

    IF V_MOVEMENT_DATE IS NOT NULL
       AND :NEW.DISTRIBUTION_DATE < V_MOVEMENT_DATE THEN
        RAISE_APPLICATION_ERROR(
            -20014,
            'Distribution date cannot precede stock movement date.'
        );
    END IF;

END;
/
-------------------------------------------------------------------
--trigger:TRG_DISTRIBUTION_TOTAL_CHECK
-----------------------------------------------------------------

CREATE OR REPLACE TRIGGER TRG_DISTRIBUTION_TOTAL_CHECK
AFTER INSERT OR UPDATE OR DELETE ON DISTRIBUTION
DECLARE
BEGIN
    FOR D IN (
        SELECT
            SM.MOVEMENT_ID,
            SM.QUANTITY_KG,
            NVL(SUM(DI.QUANTITY_DISTRIBUTED_KG), 0) AS TOTAL_DISTRIBUTED
        FROM STOCK_MOVEMENT SM
        LEFT JOIN DISTRIBUTION DI
            ON SM.MOVEMENT_ID = DI.MOVEMENT_ID
        WHERE SM.MOVEMENT_TYPE = 'OUT'
        GROUP BY SM.MOVEMENT_ID, SM.QUANTITY_KG
    )
    LOOP
        IF D.TOTAL_DISTRIBUTED > D.QUANTITY_KG THEN
            RAISE_APPLICATION_ERROR(
                -20015,
                'Total distributions exceed outgoing stock quantity.'
            );
        END IF;
    END LOOP;
END;
/
------------------------------------------------------
--trigger:TRG_TOTAL_LOSS_CHECK
-----------------------------------------------------

CREATE OR REPLACE TRIGGER TRG_TOTAL_LOSS_CHECK
AFTER INSERT OR UPDATE OR DELETE ON POST_HARVEST_LOSS
DECLARE
BEGIN
    FOR L IN (
        SELECT
            PR.RECORD_ID,
            NVL(PR.QUANTITY_HARVESTED_KG, 0) AS HARVESTED,
            NVL(SUM(PH.TOTAL_LOSS_KG), 0) AS TOTAL_LOSS
        FROM PRODUCTION_RECORD PR
        LEFT JOIN POST_HARVEST_LOSS PH
            ON PR.RECORD_ID = PH.RECORD_ID
        GROUP BY PR.RECORD_ID, PR.QUANTITY_HARVESTED_KG
    )
    LOOP
        IF L.TOTAL_LOSS > L.HARVESTED THEN
            RAISE_APPLICATION_ERROR(
                -20016,
                'Combined post-harvest losses exceed harvested quantity.'
            );
        END IF;
    END LOOP;
END;
/
--------------------------------------------------------
--trigger:PRODUCTION_AUDIT
-------------------------------------------------------

CREATE TABLE PRODUCTION_AUDIT (
    AUDIT_ID NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    RECORD_ID NUMBER,
    ACTION_TYPE VARCHAR2(20),
    OLD_QUANTITY NUMBER(14,2),
    NEW_QUANTITY NUMBER(14,2),
    CHANGED_BY VARCHAR2(100),
    CHANGE_DATE DATE DEFAULT SYSDATE
);
--- trigger

CREATE OR REPLACE TRIGGER TRG_PRODUCTION_AUDIT
AFTER INSERT OR UPDATE OR DELETE ON PRODUCTION_RECORD
FOR EACH ROW
BEGIN

    IF INSERTING THEN
        INSERT INTO PRODUCTION_AUDIT (
            RECORD_ID,
            ACTION_TYPE,
            NEW_QUANTITY,
            CHANGED_BY
        )
        VALUES (
            :NEW.RECORD_ID,
            'INSERT',
            :NEW.QUANTITY_HARVESTED_KG,
            SYS_CONTEXT('USERENV', 'SESSION_USER')
        );

    ELSIF UPDATING THEN
        INSERT INTO PRODUCTION_AUDIT (
            RECORD_ID,
            ACTION_TYPE,
            OLD_QUANTITY,
            NEW_QUANTITY,
            CHANGED_BY
        )
        VALUES (
            :NEW.RECORD_ID,
            'UPDATE',
            :OLD.QUANTITY_HARVESTED_KG,
            :NEW.QUANTITY_HARVESTED_KG,
            SYS_CONTEXT('USERENV', 'SESSION_USER')
        );

    ELSIF DELETING THEN
        INSERT INTO PRODUCTION_AUDIT (
            RECORD_ID,
            ACTION_TYPE,
            OLD_QUANTITY,
            CHANGED_BY
        )
        VALUES (
            :OLD.RECORD_ID,
            'DELETE',
            :OLD.QUANTITY_HARVESTED_KG,
            SYS_CONTEXT('USERENV', 'SESSION_USER')
        );
    END IF;

END;
/
----------------------------------------------------
--trigger:STOCK_AUDIT 
---------------------------------------------------
CREATE TABLE STOCK_AUDIT (
    AUDIT_ID NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    MOVEMENT_ID NUMBER,
    ACTION_TYPE VARCHAR2(20),
    OLD_QUANTITY NUMBER(14,2),
    NEW_QUANTITY NUMBER(14,2),
    CHANGED_BY VARCHAR2(100),
    CHANGE_DATE DATE DEFAULT SYSDATE
);
--trigger

CREATE OR REPLACE TRIGGER TRG_STOCK_AUDIT
AFTER INSERT OR UPDATE OR DELETE ON STOCK_MOVEMENT
FOR EACH ROW
BEGIN

    IF INSERTING THEN
        INSERT INTO STOCK_AUDIT (
            MOVEMENT_ID,
            ACTION_TYPE,
            NEW_QUANTITY,
            CHANGED_BY
        )
        VALUES (
            :NEW.MOVEMENT_ID,
            'INSERT',
            :NEW.QUANTITY_KG,
            SYS_CONTEXT('USERENV', 'SESSION_USER')
        );

    ELSIF UPDATING THEN
        INSERT INTO STOCK_AUDIT (
            MOVEMENT_ID,
            ACTION_TYPE,
            OLD_QUANTITY,
            NEW_QUANTITY,
            CHANGED_BY
        )
        VALUES (
            :NEW.MOVEMENT_ID,
            'UPDATE',
            :OLD.QUANTITY_KG,
            :NEW.QUANTITY_KG,
            SYS_CONTEXT('USERENV', 'SESSION_USER')
        );

    ELSIF DELETING THEN
        INSERT INTO STOCK_AUDIT (
            MOVEMENT_ID,
            ACTION_TYPE,
            OLD_QUANTITY,
            CHANGED_BY
        )
        VALUES (
            :OLD.MOVEMENT_ID,
            'DELETE',
            :OLD.QUANTITY_KG,
            SYS_CONTEXT('USERENV', 'SESSION_USER')
        );
    END IF;

END;
/
-----------------------------------------------------
---trigger:TRG_WAREHOUSE_VALIDATE
----------------------------------------------------

CREATE OR REPLACE TRIGGER TRG_WAREHOUSE_VALIDATE
BEFORE INSERT OR UPDATE ON WAREHOUSE
FOR EACH ROW
DECLARE
    V_CURRENT_STOCK NUMBER;
BEGIN
    IF :NEW.STORAGE_CAPACITY_KG IS NOT NULL
       AND :NEW.STORAGE_CAPACITY_KG <= 0 THEN

        RAISE_APPLICATION_ERROR(
            -20017,
            'Warehouse capacity must be greater than zero.'
        );
    END IF;

    IF UPDATING THEN
        SELECT NVL(SUM(
            CASE
                WHEN MOVEMENT_TYPE = 'IN' THEN QUANTITY_KG
                WHEN MOVEMENT_TYPE = 'OUT' THEN -QUANTITY_KG
                ELSE 0
            END
        ), 0)
        INTO V_CURRENT_STOCK
        FROM STOCK_MOVEMENT
        WHERE WAREHOUSE_ID = :OLD.WAREHOUSE_ID;

        IF :NEW.STORAGE_CAPACITY_KG IS NOT NULL
           AND V_CURRENT_STOCK > :NEW.STORAGE_CAPACITY_KG THEN

            RAISE_APPLICATION_ERROR(
                -20018,
                'New capacity cannot be lower than current warehouse stock.'
            );
        END IF;
    END IF;
END;
/
------------------------------------
--trigger:TRG_POST_HARVEST_LOSS
------------------------------------------

CREATE OR REPLACE TRIGGER TRG_POST_HARVEST_LOSS
BEFORE INSERT OR UPDATE ON POST_HARVEST_LOSS
FOR EACH ROW
DECLARE
    V_HARVESTED NUMBER;
BEGIN
    IF NVL(:NEW.INSECT_DAMAGE_KG, 0) < 0
       OR NVL(:NEW.ANIMAL_DAMAGE_KG, 0) < 0
       OR NVL(:NEW.FALLEN_CROP_KG, 0) < 0
       OR NVL(:NEW.HARVESTING_LOSS_KG, 0) < 0
       OR NVL(:NEW.TRANSPORTATION_LOSS_KG, 0) < 0 THEN

        RAISE_APPLICATION_ERROR(
            -20019,
            'Individual loss quantities cannot be negative.'
        );
    END IF;

    :NEW.TOTAL_LOSS_KG :=
          NVL(:NEW.INSECT_DAMAGE_KG, 0)
        + NVL(:NEW.ANIMAL_DAMAGE_KG, 0)
        + NVL(:NEW.FALLEN_CROP_KG, 0)
        + NVL(:NEW.HARVESTING_LOSS_KG, 0)
        + NVL(:NEW.TRANSPORTATION_LOSS_KG, 0);

    SELECT QUANTITY_HARVESTED_KG
    INTO V_HARVESTED
    FROM PRODUCTION_RECORD
    WHERE RECORD_ID = :NEW.RECORD_ID;

    IF :NEW.TOTAL_LOSS_KG > NVL(V_HARVESTED, 0) THEN
        RAISE_APPLICATION_ERROR(
            -20010,
            'Total losses cannot exceed harvested quantity.'
        );
    END IF;
END;
/










