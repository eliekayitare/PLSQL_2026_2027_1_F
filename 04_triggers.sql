-- ============================================================
-- Rwanda Pharmacy Stock & Reservation System
-- Automatic Actions (Triggers)
-- ============================================================

-- Trigger 1: Audit History (Logs every inventory change)
CREATE OR REPLACE TRIGGER trg_audit_inventory
AFTER UPDATE ON inventory
FOR EACH ROW
BEGIN
    INSERT INTO audit_log (table_name, operation, record_id, changed_by, change_time, old_value, new_value)
    VALUES ('INVENTORY', 'UPDATE', :NEW.inventory_id, USER, SYSDATE, 
            'Qty: ' || :OLD.quantity, 'Qty: ' || :NEW.quantity);
END;
/

-- Trigger 2: Low Stock Alert (Creates an alert if stock drops below 10)
CREATE OR REPLACE TRIGGER trg_low_stock_alert
AFTER UPDATE OF quantity ON inventory
FOR EACH ROW
WHEN (NEW.quantity < 10 AND OLD.quantity >= 10)
BEGIN
    INSERT INTO stock_alerts (inventory_id, alert_type, message)
    VALUES (:NEW.inventory_id, 'LOW_STOCK', 'Warning: Stock has dropped below 10 units.');
END;
/

-- Trigger 3: Auto-Create Delivery Record (If reservation is for DELIVERY)
CREATE OR REPLACE TRIGGER trg_create_delivery
AFTER INSERT ON reservations
FOR EACH ROW
WHEN (NEW.fulfillment_type = 'DELIVERY')
BEGIN
    INSERT INTO deliveries (reservation_id, delivery_status)
    VALUES (:NEW.reservation_id, 'PENDING');
END;
/

-- Trigger 4: Block Backward Status (Prevents changing a completed/cancelled reservation)
CREATE OR REPLACE TRIGGER trg_block_backward_status
BEFORE UPDATE OF status ON reservations
FOR EACH ROW
BEGIN
    IF :OLD.status = 'DELIVERED' AND :NEW.status != 'DELIVERED' THEN
        RAISE_APPLICATION_ERROR(-20020, 'Cannot change status of a completed delivery.');
    ELSIF :OLD.status = 'CANCELLED' AND :NEW.status != 'CANCELLED' THEN
        RAISE_APPLICATION_ERROR(-20021, 'Cannot change status of a cancelled reservation.');
    END IF;
END;
/