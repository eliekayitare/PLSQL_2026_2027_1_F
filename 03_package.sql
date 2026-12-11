-- ============================================================
-- Rwanda Pharmacy Stock & Reservation System
-- PL/SQL Package: Business Rules & Custom Exceptions
-- ============================================================

CREATE OR REPLACE PACKAGE pharmacy_pkg AS
    e_inactive_user EXCEPTION;
    e_insufficient_stock EXCEPTION;

    PROCEDURE reserve_medicine(
        p_user_id IN NUMBER,
        p_pharmacy_id IN NUMBER,
        p_medicine_id IN NUMBER,
        p_quantity IN NUMBER,
        p_fulfillment_type IN VARCHAR2,
        p_delivery_address IN VARCHAR2 DEFAULT NULL -- NEW: Added delivery address
    );
END pharmacy_pkg;
/

CREATE OR REPLACE PACKAGE BODY pharmacy_pkg AS
    PROCEDURE reserve_medicine(
        p_user_id IN NUMBER,
        p_pharmacy_id IN NUMBER,
        p_medicine_id IN NUMBER,
        p_quantity IN NUMBER,
        p_fulfillment_type IN VARCHAR2,
        p_delivery_address IN VARCHAR2 DEFAULT NULL
    ) IS
        v_is_active CHAR(1);
        v_role_id NUMBER;
        v_stock NUMBER;
    BEGIN
        -- Rule 1: Check if user exists and is active
        BEGIN
            SELECT is_active, role_id INTO v_is_active, v_role_id 
            FROM users WHERE user_id = p_user_id;
        EXCEPTION
            WHEN NO_DATA_FOUND THEN
                RAISE_APPLICATION_ERROR(-20010, 'User does not exist.');
        END;

        IF v_is_active = 'N' THEN
            RAISE e_inactive_user;
        END IF;

        -- Rule 2: Only Patients (Role 1) can reserve
        IF v_role_id != 1 THEN
            RAISE_APPLICATION_ERROR(-20013, 'Only Patients can make reservations.');
        END IF;

        -- Rule 3: Check stock availability (Lock the row)
        BEGIN
            SELECT quantity INTO v_stock 
            FROM inventory 
            WHERE pharmacy_id = p_pharmacy_id AND medicine_id = p_medicine_id
            FOR UPDATE NOWAIT; 
        EXCEPTION
            WHEN NO_DATA_FOUND THEN
                RAISE_APPLICATION_ERROR(-20011, 'Medicine not found in this pharmacy.');
        END;

        IF v_stock < p_quantity THEN
            RAISE e_insufficient_stock;
        END IF;

        -- Rule 4: Delivery address is required if DELIVERY
        IF p_fulfillment_type = 'DELIVERY' AND (p_delivery_address IS NULL OR TRIM(p_delivery_address) = '') THEN
            RAISE_APPLICATION_ERROR(-20016, 'Delivery address is required for DELIVERY orders.');
        END IF;

        -- Insert the reservation (now with the delivery address)
        INSERT INTO reservations (user_id, pharmacy_id, medicine_id, quantity, fulfillment_type, delivery_address, status)
        VALUES (p_user_id, p_pharmacy_id, p_medicine_id, p_quantity, p_fulfillment_type, p_delivery_address, 'PENDING');

        -- Update inventory (reduce stock)
        UPDATE inventory 
        SET quantity = quantity - p_quantity, last_updated = SYSDATE
        WHERE pharmacy_id = p_pharmacy_id AND medicine_id = p_medicine_id;

        COMMIT;
        DBMS_OUTPUT.PUT_LINE('Success: Reservation created. Stock updated.');

    EXCEPTION
        WHEN e_inactive_user THEN
            ROLLBACK;
            RAISE_APPLICATION_ERROR(-20015, 'User account is inactive.');
        WHEN e_insufficient_stock THEN
            ROLLBACK;
            RAISE_APPLICATION_ERROR(-20012, 'Insufficient stock. Only ' || v_stock || ' available.');
        WHEN OTHERS THEN
            ROLLBACK;
            RAISE_APPLICATION_ERROR(-20099, 'Error: ' || SQLERRM);
    END reserve_medicine;
END pharmacy_pkg;
/