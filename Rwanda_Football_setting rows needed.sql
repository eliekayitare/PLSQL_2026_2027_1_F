SET SERVEROUTPUT ON;

-- Clear previous 5,507 rows so we start fresh
TRUNCATE TABLE match_events;
TRUNCATE TABLE events_rejected;

ALTER TRIGGER trg_suspended_player_guard DISABLE;
ALTER TRIGGER trg_auto_suspension DISABLE;

EXEC load_clean_kaggle_events;

ALTER TRIGGER trg_suspended_player_guard ENABLE;
ALTER TRIGGER trg_auto_suspension ENABLE;

-- Confirm exact count is 10,000
SELECT COUNT(*) AS total_clean_events FROM match_events;