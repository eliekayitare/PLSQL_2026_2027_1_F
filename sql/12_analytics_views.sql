-- =====================================================================
--  12_analytics_views.sql   (run as FOOTREF - Day 8)
--  UCL Referee & Discipline Analytics - INSY 8311
--  Sharangabo Marvin Joseph - 29729
--
--  BASE VIEWS (one row per club-match / player-match)
--    v_club_match_cards     cards each club got in each match + referee
--    v_player_appearances   players who actually played + their cards
--  ANALYSIS VIEWS
--    v_referee_strictness   cards per match per referee vs the average
--    v_club_discipline      cards per match per club and season, trend
--    v_player_discipline    most-carded players, cards per 90 minutes
--    v_player_card_streaks  players carded in 3+ appearances in a row
--    v_suspension_watch     UEFA yellow-card accumulation (3rd, 5th, 7th)
-- =====================================================================


-- ---------------------------------------------------------------------
-- 1. BASE: cards per club per played match, with the main referee
-- ---------------------------------------------------------------------
CREATE OR REPLACE VIEW v_club_match_cards AS
WITH sides AS (
    SELECT match_id, home_club_id AS club_id, away_club_id AS opponent_id, 'HOME' AS side
    FROM   matches WHERE status = 'PLAYED'
    UNION ALL
    SELECT match_id, away_club_id, home_club_id, 'AWAY'
    FROM   matches WHERE status = 'PLAYED'
),
card_counts AS (
    SELECT l.match_id, l.club_id,
           COUNT(*)                                                               AS cards,
           SUM(CASE WHEN l.card_type = 'YELLOW' THEN 1 ELSE 0 END)                AS yellows,
           SUM(CASE WHEN l.card_type IN ('RED', 'SECOND_YELLOW') THEN 1 ELSE 0 END) AS sendoffs,
           SUM(CASE WHEN cr.reason_group = 'BEHAVIOUR' THEN 1 ELSE 0 END)         AS behaviour_cards
    FROM   referee_card_log l
    JOIN   card_reasons cr ON cr.reason_code = l.reason_code
    GROUP  BY l.match_id, l.club_id
)
SELECT s.match_id, m.season_id, m.match_date, m.stage_code, m.is_neutral,
       s.club_id, s.opponent_id, s.side, ra.referee_id,
       NVL(cc.cards, 0)           AS cards,
       NVL(cc.yellows, 0)         AS yellows,
       NVL(cc.sendoffs, 0)        AS sendoffs,
       NVL(cc.behaviour_cards, 0) AS behaviour_cards
FROM   sides s
JOIN   matches m               ON m.match_id  = s.match_id
JOIN   referee_appointments ra ON ra.match_id = s.match_id AND ra.ref_role = 'MAIN'
LEFT   JOIN card_counts cc     ON cc.match_id = s.match_id AND cc.club_id = s.club_id;


-- ---------------------------------------------------------------------
-- 2. BASE: players who really played (minutes > 0, or - when minutes are
--    unknown for untracked clubs - started or came on as a substitute)
-- ---------------------------------------------------------------------
CREATE OR REPLACE VIEW v_player_appearances AS
SELECT p.match_id, m.season_id, m.match_date, p.player_id, p.club_id,
       p.minutes_played, ra.referee_id,
       (SELECT COUNT(*) FROM referee_card_log l
        WHERE  l.match_id = p.match_id AND l.player_id = p.player_id) AS cards,
       (SELECT COUNT(*) FROM referee_card_log l
        WHERE  l.match_id = p.match_id AND l.player_id = p.player_id
        AND    l.card_type IN ('RED', 'SECOND_YELLOW'))                AS sendoffs
FROM   match_participation p
JOIN   matches m               ON m.match_id  = p.match_id
JOIN   referee_appointments ra ON ra.match_id = p.match_id AND ra.ref_role = 'MAIN'
WHERE  m.status = 'PLAYED'
AND   (p.minutes_played > 0
       OR (p.minutes_played IS NULL
           AND (p.lineup_role = 'STARTER'
                OR EXISTS (SELECT 1 FROM match_events e
                           WHERE  e.match_id = p.match_id
                           AND    e.event_type = 'SUB'
                           AND    e.related_player_id = p.player_id))));


-- ---------------------------------------------------------------------
-- 3. How strict is each referee compared to the league?
-- ---------------------------------------------------------------------
CREATE OR REPLACE VIEW v_referee_strictness AS
WITH per_ref AS (
    SELECT referee_id,
           COUNT(DISTINCT match_id) AS matches,
           SUM(cards)               AS cards,
           SUM(yellows)             AS yellows,
           SUM(sendoffs)            AS sendoffs,
           SUM(behaviour_cards)     AS behaviour_cards
    FROM   v_club_match_cards
    GROUP  BY referee_id
)
SELECT p.referee_id,
       r.full_name                                             AS referee,
       co.country_name                                         AS referee_country,
       p.matches, p.cards, p.yellows, p.sendoffs, p.behaviour_cards,
       ROUND(p.cards / p.matches, 2)                           AS cards_per_match,
       ROUND(p.behaviour_cards / p.matches, 2)                 AS behaviour_per_match,
       ROUND(SUM(p.cards) OVER () / SUM(p.matches) OVER (), 2) AS league_cards_per_match,
       ROUND(p.cards / p.matches
             - SUM(p.cards) OVER () / SUM(p.matches) OVER (), 2) AS diff_vs_league,
       CASE WHEN p.matches >= 10 THEN 'Y' ELSE 'N' END          AS enough_matches,
       RANK() OVER (ORDER BY p.cards / p.matches DESC)          AS strictness_rank
FROM   per_ref p
JOIN   referees r       ON r.referee_id  = p.referee_id
LEFT   JOIN countries co ON co.country_id = r.country_id;


-- ---------------------------------------------------------------------
-- 4. Club discipline per season, with the change from the club's
--    previous Champions League season (LAG) and its rank that season
-- ---------------------------------------------------------------------
CREATE OR REPLACE VIEW v_club_discipline AS
SELECT v.club_id,
       cl.club_name,
       co.country_name                                    AS club_country,
       v.season_id,
       COUNT(*)                                           AS matches,
       SUM(v.cards)                                       AS cards,
       SUM(v.sendoffs)                                    AS sendoffs,
       SUM(v.behaviour_cards)                             AS behaviour_cards,
       ROUND(SUM(v.cards) / COUNT(*), 2)                  AS cards_per_match,
       ROUND(LAG(SUM(v.cards) / COUNT(*))
             OVER (PARTITION BY v.club_id ORDER BY v.season_id), 2) AS prev_cards_per_match,
       RANK() OVER (PARTITION BY v.season_id
                    ORDER BY SUM(v.cards) / COUNT(*) DESC) AS season_rank
FROM   v_club_match_cards v
JOIN   clubs cl         ON cl.club_id    = v.club_id
LEFT   JOIN countries co ON co.country_id = cl.country_id
GROUP  BY v.club_id, cl.club_name, co.country_name, v.season_id;


-- ---------------------------------------------------------------------
-- 5. Player discipline (cards per 90 only where minutes are known)
-- ---------------------------------------------------------------------
CREATE OR REPLACE VIEW v_player_discipline AS
SELECT pl.player_id,
       pl.full_name                                       AS player,
       pl.position,
       COUNT(*)                                           AS appearances,
       SUM(a.minutes_played)                              AS known_minutes,
       SUM(a.cards)                                       AS cards,
       SUM(a.sendoffs)                                    AS sendoffs,
       ROUND(90 * SUM(CASE WHEN a.minutes_played IS NOT NULL THEN a.cards END)
                / NULLIF(SUM(a.minutes_played), 0), 3)    AS cards_per90,
       ROUND(SUM(a.cards) / COUNT(*), 3)                  AS cards_per_appearance,
       RANK() OVER (ORDER BY SUM(a.cards) DESC)           AS rank_most_cards
FROM   v_player_appearances a
JOIN   players pl ON pl.player_id = a.player_id
GROUP  BY pl.player_id, pl.full_name, pl.position;


-- ---------------------------------------------------------------------
-- 6. Repeat offenders: carded in 3+ appearances in a row
--    ("gaps and islands": consecutive carded games share the same
--     difference between two row numbers)
-- ---------------------------------------------------------------------
CREATE OR REPLACE VIEW v_player_card_streaks AS
WITH seq AS (
    SELECT player_id, match_id, match_date, SIGN(cards) AS carded,
           ROW_NUMBER() OVER (PARTITION BY player_id ORDER BY match_date, match_id) AS rn_all
    FROM   v_player_appearances
),
islands AS (
    SELECT player_id, match_date,
           rn_all - ROW_NUMBER() OVER (PARTITION BY player_id ORDER BY match_date, match_id) AS island
    FROM   seq
    WHERE  carded = 1
)
SELECT i.player_id,
       p.full_name          AS player,
       COUNT(*)             AS carded_in_a_row,
       MIN(i.match_date)    AS streak_from,
       MAX(i.match_date)    AS streak_to
FROM   islands i
JOIN   players p ON p.player_id = i.player_id
GROUP  BY i.player_id, p.full_name, i.island
HAVING COUNT(*) >= 3;


-- ---------------------------------------------------------------------
-- 7. UEFA yellow-card accumulation, per player and season
--    Rule: ban after the 3rd yellow, then the 5th, 7th...; single yellows
--    are wiped after the quarter-finals. Yellows from a match where the
--    player was sent off for two yellows do not count.
-- ---------------------------------------------------------------------
CREATE OR REPLACE VIEW v_suspension_watch AS
WITH y AS (
    SELECT l.player_id, m.season_id,
           CASE WHEN s.stage_order >= 6 THEN 'SEMI-FINAL ON' ELSE 'UP TO QUARTER-FINAL' END AS phase,
           MAX(l.club_id) KEEP (DENSE_RANK LAST ORDER BY m.match_date) OVER
               (PARTITION BY l.player_id, m.season_id)                AS club_id,
           MAX(m.match_date) OVER (PARTITION BY l.player_id, m.season_id) AS last_yellow
    FROM   referee_card_log l
    JOIN   matches m ON m.match_id   = l.match_id
    JOIN   stages  s ON s.stage_code = m.stage_code
    WHERE  l.card_type = 'YELLOW'
    AND    l.player_id IS NOT NULL
    AND    NOT EXISTS (SELECT 1 FROM referee_card_log x
                       WHERE  x.match_id  = l.match_id
                       AND    x.player_id = l.player_id
                       AND    x.card_type = 'SECOND_YELLOW')
),
counted AS (
    SELECT player_id, season_id, phase, MAX(club_id) AS club_id,
           MAX(last_yellow) AS last_yellow, COUNT(*) AS yellows
    FROM   y
    GROUP  BY player_id, season_id, phase
)
SELECT c.season_id, c.phase, p.full_name AS player, cl.club_name, c.yellows,
       CASE WHEN c.yellows >= 3 THEN FLOOR((c.yellows - 3) / 2) + 1 ELSE 0 END AS bans_triggered,
       CASE WHEN c.yellows < 3        THEN 3 - c.yellows
            WHEN MOD(c.yellows, 2) = 1 THEN 2
            ELSE 1 END                                                       AS yellows_to_next_ban,
       c.last_yellow
FROM   counted c
JOIN   players p ON p.player_id = c.player_id
JOIN   clubs  cl ON cl.club_id  = c.club_id;


-- ---------------------------------------------------------------------
-- CHECKS AND FIRST LOOK
-- ---------------------------------------------------------------------
SELECT view_name FROM user_views ORDER BY view_name;

-- 1. strictest referees with 10+ matches
SELECT strictness_rank, referee, referee_country, matches, cards_per_match,
       behaviour_per_match, league_cards_per_match, diff_vs_league
FROM   v_referee_strictness
WHERE  enough_matches = 'Y'
ORDER  BY cards_per_match DESC
FETCH  FIRST 10 ROWS ONLY;

-- 2. most and least disciplined clubs in 2025/26
SELECT season_rank, club_name, club_country, matches, cards_per_match, prev_cards_per_match
FROM   v_club_discipline
WHERE  season_id = 2025
ORDER  BY season_rank
FETCH  FIRST 10 ROWS ONLY;

-- 3. most-carded players (at least 10 appearances)
SELECT rank_most_cards, player, position, appearances, cards, sendoffs, cards_per90
FROM   v_player_discipline
WHERE  appearances >= 10
ORDER  BY cards DESC
FETCH  FIRST 10 ROWS ONLY;

-- 4. longest card streaks
SELECT player, carded_in_a_row, streak_from, streak_to
FROM   v_player_card_streaks
ORDER  BY carded_in_a_row DESC, streak_to DESC
FETCH  FIRST 10 ROWS ONLY;

-- 5. suspensions triggered per season (yellow-card accumulation)
SELECT season_id, SUM(bans_triggered) AS bans,
       SUM(CASE WHEN yellows_to_next_ban = 1 THEN 1 ELSE 0 END) AS players_one_yellow_from_ban
FROM   v_suspension_watch
GROUP  BY season_id
ORDER  BY season_id;
