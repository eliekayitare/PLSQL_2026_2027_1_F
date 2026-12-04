-- =====================================================================
--  27b_fix_stoppage_minutes.sql   (run as FOOTREF - once, after 27)
--  UCL Referee & Discipline Analytics - INSY 8311
--  Sharangabo Marvin Joseph - 29729
--
--  Data fix found while drawing the charts:
--  4 cards of 2026/27 were shown in FIRST-half stoppage time ("45+2").
--  The first file turned "45+2" into minute 47, so the card log put them
--  in the 2nd half. Like Transfermarkt, first-half stoppage = minute 45.
--  Fixed in staging (so a reload stays right) and in the loaded tables.
--  (uefa_2026_cards.csv is corrected too, for a fresh import.)
-- =====================================================================

-- the 4 cards: match id, wrong minute, player
CREATE GLOBAL TEMPORARY TABLE tmp_fix_45 (
    source_id VARCHAR2(20), bad_minute NUMBER, person_name VARCHAR2(100)
) ON COMMIT PRESERVE ROWS;

INSERT INTO tmp_fix_45 VALUES ('74165978', 47, 'Yanik Spalt');
INSERT INTO tmp_fix_45 VALUES ('74166000', 49, 'Ramy Bensebaini');
INSERT INTO tmp_fix_45 VALUES ('74166002', 47, 'Gabriel Veiga');
INSERT INTO tmp_fix_45 VALUES ('74166034', 47, 'Renato Veiga');

-- 1. staging
UPDATE stg_uefa_cards s SET minute = '45'
WHERE  EXISTS (SELECT 1 FROM tmp_fix_45 f
               WHERE  f.source_id = s.source_id AND f.bad_minute = TO_NUMBER(s.minute)
               AND    f.person_name = TRIM(s.person_name));

-- 2. the card events
UPDATE match_events e SET minute = 45
WHERE  e.event_type = 'CARD'
AND    EXISTS (SELECT 1 FROM tmp_fix_45 f JOIN uefa_player_map m ON m.person_name = f.person_name
               WHERE  TO_NUMBER(f.source_id) = e.match_id AND f.bad_minute = e.minute
               AND    m.player_id = e.player_id);

-- 3. the card log (minute and half)
UPDATE referee_card_log l SET card_minute = 45, match_period = '1H'
WHERE  EXISTS (SELECT 1 FROM tmp_fix_45 f JOIN uefa_player_map m ON m.person_name = f.person_name
               WHERE  TO_NUMBER(f.source_id) = l.match_id AND f.bad_minute = l.card_minute
               AND    m.player_id = l.player_id);

-- keep a trace of the repair
INSERT INTO data_quality_log (source_table, source_key, issue_type, details, action_taken)
SELECT 'STG_UEFA_CARDS', source_id, 'STOPPAGE_MINUTE',
       person_name || ': 45+ was stored as ' || bad_minute || ', now 45 (1st half)', 'REPAIRED'
FROM   tmp_fix_45;

COMMIT;
TRUNCATE TABLE tmp_fix_45;   -- a temporary table must be empty before DROP
DROP TABLE tmp_fix_45 PURGE;

-- check: the 4 cards, now minute 45 in the 1st half
SELECT l.match_id, p.full_name, l.card_minute, l.match_period
FROM   referee_card_log l JOIN players p ON p.player_id = l.player_id
WHERE  l.match_id IN (74165978, 74166000, 74166002, 74166034) AND l.card_minute = 45;
