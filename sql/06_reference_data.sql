-- =====================================================================
--  06_reference_data.sql   (run as FOOTREF - Day 3)
--  Mapping tables built from the Day 2 profiling results:
--    1. round_map        : Transfermarkt round text -> our stage
--    2. stg_club_country : countries of the 5 clubs missing from clubs.csv
--  Safe to re-run.
-- =====================================================================

-- ---------------------------------------------------------------------
-- 1. ROUND MAP  (stored in CAPITALS: the source mixes "last 16" and "Last 16")
--    Note: from 2024/25 "Group Stage" is really the 36-team league phase.
-- ---------------------------------------------------------------------
DELETE FROM round_map;

INSERT INTO round_map VALUES ('GROUP A', 'GROUP');
INSERT INTO round_map VALUES ('GROUP B', 'GROUP');
INSERT INTO round_map VALUES ('GROUP C', 'GROUP');
INSERT INTO round_map VALUES ('GROUP D', 'GROUP');
INSERT INTO round_map VALUES ('GROUP E', 'GROUP');
INSERT INTO round_map VALUES ('GROUP F', 'GROUP');
INSERT INTO round_map VALUES ('GROUP G', 'GROUP');
INSERT INTO round_map VALUES ('GROUP H', 'GROUP');
INSERT INTO round_map VALUES ('GROUP STAGE', 'LEAGUE');
INSERT INTO round_map VALUES ('INTERMEDIATE STAGE 1ST LEG', 'PLAYOFF');
INSERT INTO round_map VALUES ('INTERMEDIATE STAGE 2ND LEG', 'PLAYOFF');
INSERT INTO round_map VALUES ('LAST 16 1ST LEG', 'R16');
INSERT INTO round_map VALUES ('LAST 16 2ND LEG', 'R16');
INSERT INTO round_map VALUES ('QUARTER-FINALS 1ST LEG', 'QF');
INSERT INTO round_map VALUES ('QUARTER-FINALS 2ND LEG', 'QF');
INSERT INTO round_map VALUES ('SEMI-FINALS 1ST LEG', 'SF');
INSERT INTO round_map VALUES ('SEMI-FINALS 2ND LEG', 'SF');
INSERT INTO round_map VALUES ('FINAL', 'FINAL');


-- ---------------------------------------------------------------------
-- 2. COUNTRIES OF THE 5 STUB CLUBS (club ids from profiling query P6)
-- ---------------------------------------------------------------------
DELETE FROM stg_club_country;

INSERT INTO stg_club_country VALUES ('10625', 'Qarabag FK',        'Azerbaijan', 'https://en.wikipedia.org/wiki/Qaraba%C4%9F_FK');
INSERT INTO stg_club_country VALUES ('540',   'Slovan Bratislava', 'Slovakia',   'https://en.wikipedia.org/wiki/%C5%A0K_Slovan_Bratislava');
INSERT INTO stg_club_country VALUES ('10482', 'Kairat Almaty',     'Kazakhstan', 'https://en.wikipedia.org/wiki/FC_Kairat');
INSERT INTO stg_club_country VALUES ('45457', 'Pafos FC',          'Cyprus',     'https://en.wikipedia.org/wiki/Pafos_FC');
INSERT INTO stg_club_country VALUES ('1064',  'Maccabi Haifa',     'Israel',     'https://en.wikipedia.org/wiki/Maccabi_Haifa_F.C.');

COMMIT;


-- ---------------------------------------------------------------------
-- 3. CHECK: every round in the data must map to a stage (expect 0 rows)
-- ---------------------------------------------------------------------
SELECT DISTINCT g.round AS unmapped_round
FROM   stg_games g
WHERE  NOT EXISTS (SELECT 1 FROM round_map r WHERE r.raw_round = UPPER(TRIM(g.round)));

SELECT stage_code, COUNT(*) AS labels FROM round_map GROUP BY stage_code ORDER BY stage_code;
