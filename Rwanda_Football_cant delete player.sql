CREATE OR REPLACE TRIGGER trg_block_player_delete
BEFORE DELETE ON player
FOR EACH ROW
BEGIN
    RAISE_APPLICATION_ERROR(
        -20110,
        'DELETE BLOCKED: Players cannot be permanently deleted (Player ID: ' || :OLD.player_id || '). Use a soft delete by updating STATUS to INACTIVE or RETIRED.'
    );
END;
/