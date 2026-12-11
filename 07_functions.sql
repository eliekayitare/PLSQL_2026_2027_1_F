-- ============================================================
-- Rwanda Pharmacy Stock & Reservation System
-- Standalone Function
-- ============================================================

CREATE OR REPLACE FUNCTION get_total_pharmacy_stock(p_pharmacy_id IN NUMBER) 
RETURN NUMBER IS
    v_total_stock NUMBER;
BEGIN
    SELECT NVL(SUM(quantity), 0) INTO v_total_stock 
    FROM inventory 
    WHERE pharmacy_id = p_pharmacy_id;
    
    RETURN v_total_stock;
END;
/