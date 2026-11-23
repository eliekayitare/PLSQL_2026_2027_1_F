-- =====================================================================
--  03_day1_test_data.sql   (run as FOOTREF - Day 1)
--  Small, hand-made sample to prove the schema works BEFORE real data.
--  Clubs use their real Transfermarkt ids; matches use test ids 990000xxx.
--  Players and results are invented for testing only.
--  On Day 4, re-run 01_core_schema.sql to wipe this before the real load.
-- =====================================================================

-- 1. Countries
INSERT INTO countries (country_name) VALUES ('Spain');
INSERT INTO countries (country_name) VALUES ('England');
INSERT INTO countries (country_name) VALUES ('Germany');
INSERT INTO countries (country_name) VALUES ('France');
INSERT INTO countries (country_name) VALUES ('Italy');
INSERT INTO countries (country_name) VALUES ('Poland');
INSERT INTO countries (country_name) VALUES ('Netherlands');

-- 2. Stadiums (capacities rounded, test values)
INSERT INTO stadiums (stadium_name, country_id, capacity)
SELECT 'Santiago Bernabeu', country_id, 78000 FROM countries WHERE country_name = 'Spain';
INSERT INTO stadiums (stadium_name, country_id, capacity)
SELECT 'Etihad Stadium', country_id, 53000 FROM countries WHERE country_name = 'England';
INSERT INTO stadiums (stadium_name, country_id, capacity)
SELECT 'Allianz Arena', country_id, 75000 FROM countries WHERE country_name = 'Germany';
INSERT INTO stadiums (stadium_name, country_id, capacity)
SELECT 'Parc des Princes', country_id, 48000 FROM countries WHERE country_name = 'France';
INSERT INTO stadiums (stadium_name, country_id, capacity)
SELECT 'San Siro', country_id, 75000 FROM countries WHERE country_name = 'Italy';
INSERT INTO stadiums (stadium_name, country_id, capacity)
SELECT 'Emirates Stadium', country_id, 60000 FROM countries WHERE country_name = 'England';

-- 3. Clubs (real Transfermarkt ids)
INSERT INTO clubs (club_id, club_name, country_id, home_stadium_id)
SELECT 418, 'Real Madrid', c.country_id, s.stadium_id
FROM countries c, stadiums s WHERE c.country_name = 'Spain' AND s.stadium_name = 'Santiago Bernabeu';
INSERT INTO clubs (club_id, club_name, country_id, home_stadium_id)
SELECT 281, 'Manchester City', c.country_id, s.stadium_id
FROM countries c, stadiums s WHERE c.country_name = 'England' AND s.stadium_name = 'Etihad Stadium';
INSERT INTO clubs (club_id, club_name, country_id, home_stadium_id)
SELECT 27, 'Bayern Munich', c.country_id, s.stadium_id
FROM countries c, stadiums s WHERE c.country_name = 'Germany' AND s.stadium_name = 'Allianz Arena';
INSERT INTO clubs (club_id, club_name, country_id, home_stadium_id)
SELECT 583, 'Paris Saint-Germain', c.country_id, s.stadium_id
FROM countries c, stadiums s WHERE c.country_name = 'France' AND s.stadium_name = 'Parc des Princes';
INSERT INTO clubs (club_id, club_name, country_id, home_stadium_id)
SELECT 46, 'Inter', c.country_id, s.stadium_id
FROM countries c, stadiums s WHERE c.country_name = 'Italy' AND s.stadium_name = 'San Siro';
INSERT INTO clubs (club_id, club_name, country_id, home_stadium_id)
SELECT 11, 'Arsenal', c.country_id, s.stadium_id
FROM countries c, stadiums s WHERE c.country_name = 'England' AND s.stadium_name = 'Emirates Stadium';

-- 4. Referees (+ one spelling variant)
INSERT INTO referees (full_name, country_id, country_src)
SELECT 'Szymon Marciniak', country_id, 'test data' FROM countries WHERE country_name = 'Poland';
INSERT INTO referees (full_name, country_id, country_src)
SELECT 'Danny Makkelie', country_id, 'test data' FROM countries WHERE country_name = 'Netherlands';
INSERT INTO referees (full_name, country_id, country_src)
SELECT 'Clement Turpin', country_id, 'test data' FROM countries WHERE country_name = 'France';
INSERT INTO referees (full_name, country_id, country_src)
SELECT 'Anthony Taylor', country_id, 'test data' FROM countries WHERE country_name = 'England';

INSERT INTO referee_aliases (alias_name, referee_id)
SELECT 'Danny Desmond Makkelie', referee_id FROM referees WHERE full_name = 'Danny Makkelie';

-- 5. Players: two invented players per club (ids 9100xxx)
INSERT INTO players (player_id, full_name, position) VALUES (9100001, 'Test Madrid Defender',  'Defender');
INSERT INTO players (player_id, full_name, position) VALUES (9100002, 'Test Madrid Midfielder','Midfield');
INSERT INTO players (player_id, full_name, position) VALUES (9100003, 'Test City Defender',    'Defender');
INSERT INTO players (player_id, full_name, position) VALUES (9100004, 'Test City Midfielder',  'Midfield');
INSERT INTO players (player_id, full_name, position) VALUES (9100005, 'Test Bayern Defender',  'Defender');
INSERT INTO players (player_id, full_name, position) VALUES (9100006, 'Test Bayern Midfielder','Midfield');
INSERT INTO players (player_id, full_name, position) VALUES (9100007, 'Test PSG Defender',     'Defender');
INSERT INTO players (player_id, full_name, position) VALUES (9100008, 'Test PSG Midfielder',   'Midfield');
INSERT INTO players (player_id, full_name, position) VALUES (9100009, 'Test Inter Defender',   'Defender');
INSERT INTO players (player_id, full_name, position) VALUES (9100010, 'Test Inter Midfielder', 'Midfield');
INSERT INTO players (player_id, full_name, position, is_stub) VALUES (9100011, 'Test Arsenal Defender',  'Defender', 'Y');
INSERT INTO players (player_id, full_name, position, is_stub) VALUES (9100012, 'Test Arsenal Midfielder','Midfield', 'Y');

-- 6. Matches: 6 league games, a two-legged quarter-final, 1 scheduled game
--    (match_id, season, stage, round, leg, date, home, away, stadium, attendance, hg, ag, neutral, status)
INSERT INTO matches VALUES (990000001, 2024, 'LEAGUE', 'League Phase', NULL, DATE '2024-10-01', 418, 11,
    (SELECT stadium_id FROM stadiums WHERE stadium_name = 'Santiago Bernabeu'), 76000, 2, 1, 'N', 'PLAYED', NULL);
INSERT INTO matches VALUES (990000002, 2024, 'LEAGUE', 'League Phase', NULL, DATE '2024-10-22', 11, 27,
    (SELECT stadium_id FROM stadiums WHERE stadium_name = 'Emirates Stadium'), 59500, 0, 0, 'N', 'PLAYED', NULL);
INSERT INTO matches VALUES (990000003, 2024, 'LEAGUE', 'League Phase', NULL, DATE '2024-11-05', 583, 11,
    (SELECT stadium_id FROM stadiums WHERE stadium_name = 'Parc des Princes'), 47000, 1, 2, 'N', 'PLAYED', NULL);
INSERT INTO matches VALUES (990000004, 2024, 'LEAGUE', 'League Phase', NULL, DATE '2024-11-26', 46, 281,
    (SELECT stadium_id FROM stadiums WHERE stadium_name = 'San Siro'), 73000, 1, 1, 'N', 'PLAYED', NULL);
INSERT INTO matches VALUES (990000005, 2024, 'LEAGUE', 'League Phase', NULL, DATE '2024-12-10', 281, 418,
    (SELECT stadium_id FROM stadiums WHERE stadium_name = 'Etihad Stadium'), 52800, 3, 3, 'N', 'PLAYED', NULL);
INSERT INTO matches VALUES (990000006, 2024, 'LEAGUE', 'League Phase', NULL, DATE '2025-01-21', 27, 583,
    (SELECT stadium_id FROM stadiums WHERE stadium_name = 'Allianz Arena'), NULL, 1, 0, 'N', 'PLAYED', NULL);
INSERT INTO matches VALUES (990000007, 2024, 'QF', 'Quarter-Finals', 1, DATE '2025-04-08', 11, 418,
    (SELECT stadium_id FROM stadiums WHERE stadium_name = 'Emirates Stadium'), 60000, 3, 0, 'N', 'PLAYED', NULL);
INSERT INTO matches VALUES (990000008, 2024, 'QF', 'Quarter-Finals', 2, DATE '2025-04-16', 418, 11,
    (SELECT stadium_id FROM stadiums WHERE stadium_name = 'Santiago Bernabeu'), 78000, 1, 2, 'N', 'PLAYED', NULL);
INSERT INTO matches (match_id, season_id, stage_code, round_label, match_date, home_club_id, away_club_id)
VALUES (seq_local_match_id.NEXTVAL, 2025, 'LEAGUE', 'League Phase', DATE '2026-12-09', 27, 46);

-- 7. Main referees (+ one VAR) - Marciniak gets most Arsenal games on purpose
INSERT INTO referee_appointments (match_id, ref_role, referee_id)
SELECT m, 'MAIN', (SELECT referee_id FROM referees WHERE full_name = r)
FROM (SELECT 990000001 m, 'Szymon Marciniak' r FROM dual UNION ALL
      SELECT 990000002,   'Szymon Marciniak'   FROM dual UNION ALL
      SELECT 990000003,   'Szymon Marciniak'   FROM dual UNION ALL
      SELECT 990000004,   'Danny Makkelie'     FROM dual UNION ALL
      SELECT 990000005,   'Clement Turpin'     FROM dual UNION ALL
      SELECT 990000006,   'Anthony Taylor'     FROM dual UNION ALL
      SELECT 990000007,   'Szymon Marciniak'   FROM dual UNION ALL
      SELECT 990000008,   'Danny Makkelie'     FROM dual);

INSERT INTO referee_appointments (match_id, ref_role, referee_id)
SELECT 990000005, 'VAR', referee_id FROM referees WHERE full_name = 'Danny Makkelie';

-- 8. Participation: both test players of each club start and play 90'
INSERT INTO match_participation (match_id, player_id, club_id, lineup_role, minutes_played, minutes_source)
SELECT m.match_id, p.player_id, p.club_id, 'STARTER', 90, 'TM'
FROM   matches m
JOIN  (SELECT 9100001 player_id, 418 club_id FROM dual UNION ALL SELECT 9100002, 418 FROM dual UNION ALL
       SELECT 9100003, 281 FROM dual UNION ALL SELECT 9100004, 281 FROM dual UNION ALL
       SELECT 9100005,  27 FROM dual UNION ALL SELECT 9100006,  27 FROM dual UNION ALL
       SELECT 9100007, 583 FROM dual UNION ALL SELECT 9100008, 583 FROM dual UNION ALL
       SELECT 9100009,  46 FROM dual UNION ALL SELECT 9100010,  46 FROM dual UNION ALL
       SELECT 9100011,  11 FROM dual UNION ALL SELECT 9100012,  11 FROM dual) p
  ON  p.club_id IN (m.home_club_id, m.away_club_id)
WHERE  m.status = 'PLAYED';

-- 9. Events, written like Transfermarkt descriptions
--    (source_key, match, club, player, type, minute, description)
INSERT INTO match_events (source_key, match_id, club_id, player_id, event_type, minute, description) VALUES ('TEST-01', 990000001,  11, 9100011, 'CARD', 23, '1. Yellow card  , Foul');
INSERT INTO match_events (source_key, match_id, club_id, player_id, event_type, minute, description) VALUES ('TEST-02', 990000001,  11, 9100012, 'CARD', 67, '1. Yellow card  , Time wasting');
INSERT INTO match_events (source_key, match_id, club_id, player_id, event_type, minute, description) VALUES ('TEST-03', 990000001, 418, 9100001, 'CARD', 80, '1. Yellow card  , Foul');
INSERT INTO match_events (source_key, match_id, club_id, player_id, event_type, minute, description) VALUES ('TEST-04', 990000002,  11, 9100011, 'CARD', 40, '2. Yellow card  , Arguing');
INSERT INTO match_events (source_key, match_id, club_id, player_id, event_type, minute, description) VALUES ('TEST-05', 990000002,  11, 9100011, 'CARD', 71, 'Second yellow  , Foul');
INSERT INTO match_events (source_key, match_id, club_id, player_id, event_type, minute, description) VALUES ('TEST-06', 990000002,  27, 9100005, 'CARD', 55, '1. Yellow card  , Foul');
INSERT INTO match_events (source_key, match_id, club_id, player_id, event_type, minute, description) VALUES ('TEST-07', 990000003,  11, 9100012, 'CARD', 12, '2. Yellow card  , Unsporting behavior');
INSERT INTO match_events (source_key, match_id, club_id, player_id, event_type, minute, description) VALUES ('TEST-08', 990000003,  11, NULL,    'CARD', 88, 'Yellow card  , Arguing');
INSERT INTO match_events (source_key, match_id, club_id, player_id, event_type, minute, description) VALUES ('TEST-09', 990000004,  46, 9100009, 'CARD', 30, '1. Yellow card  , Foul');
INSERT INTO match_events (source_key, match_id, club_id, player_id, event_type, minute, description) VALUES ('TEST-10', 990000004, 281, 9100004, 'CARD', 77, '1. Yellow card  , Handball');
INSERT INTO match_events (source_key, match_id, club_id, player_id, event_type, minute, description) VALUES ('TEST-11', 990000005, 281, 9100003, 'CARD', 61, '2. Yellow card  , Foul');
INSERT INTO match_events (source_key, match_id, club_id, player_id, event_type, minute, description) VALUES ('TEST-12', 990000006, 583, 9100008, 'CARD', 90, 'Red card  , Serious foul play');
INSERT INTO match_events (source_key, match_id, club_id, player_id, event_type, minute, description) VALUES ('TEST-13', 990000007, 418, 9100002, 'CARD', 58, '1. Yellow card  , Foul');
INSERT INTO match_events (source_key, match_id, club_id, player_id, event_type, minute, description) VALUES ('TEST-14', 990000007,  11, 9100012, 'CARD', 84, '3. Yellow card  , Time wasting');
INSERT INTO match_events (source_key, match_id, club_id, player_id, event_type, minute, description) VALUES ('TEST-15', 990000008, 418, 9100001, 'CARD', 33, '2. Yellow card  , Foul');
INSERT INTO match_events (source_key, match_id, club_id, player_id, event_type, minute, description) VALUES ('TEST-16', 990000001, 418, 9100002, 'GOAL', 15, 'Right-footed shot');
INSERT INTO match_events (source_key, match_id, club_id, player_id, event_type, minute, description) VALUES ('TEST-17', 990000001,  11, 9100012, 'GOAL', 50, 'Header');
INSERT INTO match_events (source_key, match_id, club_id, player_id, event_type, minute, description) VALUES ('TEST-18', 990000001, 418, 9100001, 'GOAL', 70, 'Penalty');

-- 10. Card log: same parsing rules the Day 6 trigger will use
INSERT INTO referee_card_log
    (event_id, match_id, referee_id, player_id, club_id, card_type, reason_code,
     card_minute, match_period, team_side)
SELECT e.event_id, e.match_id, ra.referee_id, e.player_id, e.club_id,
       CASE WHEN UPPER(e.description) LIKE '%SECOND YELLOW%' THEN 'SECOND_YELLOW'
            WHEN UPPER(e.description) LIKE '%RED CARD%'      THEN 'RED'
            ELSE 'YELLOW' END,
       CASE WHEN UPPER(e.description) LIKE '%HANDBALL%'      THEN 'HANDBALL'
            WHEN UPPER(e.description) LIKE '%FOUL%'          THEN 'FOUL'
            WHEN UPPER(e.description) LIKE '%ARGUING%'
              OR UPPER(e.description) LIKE '%DISSENT%'       THEN 'DISSENT'
            WHEN UPPER(e.description) LIKE '%TIME WASTING%'  THEN 'TIME_WASTING'
            WHEN UPPER(e.description) LIKE '%UNSPORTING%'    THEN 'UNSPORTING'
            ELSE 'OTHER' END,
       e.minute,
       CASE WHEN e.minute <= 45 THEN '1H' WHEN e.minute <= 90 THEN '2H' ELSE 'ET' END,
       CASE WHEN e.club_id = m.home_club_id THEN 'HOME' ELSE 'AWAY' END
FROM   match_events e
JOIN   matches m               ON m.match_id = e.match_id
JOIN   referee_appointments ra ON ra.match_id = e.match_id AND ra.ref_role = 'MAIN'
WHERE  e.event_type = 'CARD';

COMMIT;
