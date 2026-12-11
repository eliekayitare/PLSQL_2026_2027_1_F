-- ============================================================
-- Rwanda Pharmacy Stock & Reservation System
-- Standalone Procedure with Explicit Cursor
-- ============================================================

CREATE OR REPLACE PROCEDURE generate_low_stock_report IS
    -- Declare the Cursor
    CURSOR c_low_stock IS
        SELECT p.name AS pharmacy_name, m.name AS medicine_name, i.quantity
        FROM inventory i
        JOIN pharmacies p ON i.pharmacy_id = p.pharmacy_id
        JOIN medicines m ON i.medicine_id = m.medicine_id
        WHERE i.quantity < 10
        ORDER BY i.quantity ASC;
        
    -- Declare variables to hold the cursor data
    v_pharmacy_name pharmacies.name%TYPE;
    v_medicine_name medicines.name%TYPE;
    v_quantity inventory.quantity%TYPE;
    v_count NUMBER := 0;
BEGIN
    DBMS_OUTPUT.PUT_LINE('=========================================');
    DBMS_OUTPUT.PUT_LINE('   LOW STOCK ALERT REPORT (Below 10 units)');
    DBMS_OUTPUT.PUT_LINE('=========================================');

    -- Open the Cursor
    OPEN c_low_stock;
    
    -- Loop through the cursor
    LOOP
        FETCH c_low_stock INTO v_pharmacy_name, v_medicine_name, v_quantity;
        EXIT WHEN c_low_stock%NOTFOUND;
        
        DBMS_OUTPUT.PUT_LINE('Pharmacy: ' || v_pharmacy_name || 
                             ' | Medicine: ' || v_medicine_name || 
                             ' | Only ' || v_quantity || ' left!');
        v_count := v_count + 1;
    END LOOP;
    
    -- Close the Cursor
    CLOSE c_low_stock;
    
    IF v_count = 0 THEN
        DBMS_OUTPUT.PUT_LINE('All pharmacies have healthy stock levels.');
    ELSE
        DBMS_OUTPUT.PUT_LINE('Total low-stock items found: ' || v_count);
    END IF;
    DBMS_OUTPUT.PUT_LINE('=========================================');
END;
/