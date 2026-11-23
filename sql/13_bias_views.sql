-- =====================================================================
--  13_bias_views.sql   (run as FOOTREF - Day 9, after 12_analytics_views.sql)
--  UCL Referee & Discipline Analytics - INSY 8311
--  Sharangabo Marvin Joseph - 29729
--
--  BIAS MODULE v2 - flags are statistical, not opinions.
--
--  For referee r and club c:
--    expected E = n x club rate (without r) x referee rate (without c) / league rate
--    z          = (observed - E) / sqrt(E)          (Poisson)
--    shrunk     = (observed + 5) / (E + 5)          (stops tiny samples looking extreme)
--  Flag only when n >= 4 matches AND |z| >= 2.5.
--  2.5 not 2: we test thousands of pairs, so z >= 2 would flag ~2% of fair
--  pairs by pure chance (multiple comparisons).
--  Wording is always "REVIEW", never "BIASED".
-- =====================================================================


-- ---------------------------------------------------------------------
-- 1. Referee x club
-- ---------------------------------------------------------------------
CREATE OR REPLACE VIEW v_referee_club_bias AS
WITH base AS (
    SELECT referee_id, club_id, cards FROM v_club_match_cards
),
league AS (
    SELECT AVG(cards) AS league_rate FROM base            -- cards per team per match
),
club_tot AS (
    SELECT club_id, COUNT(*) AS n, SUM(cards) AS o FROM base GROUP BY club_id
),
ref_tot AS (
    SELECT referee_id, COUNT(*) AS n, SUM(cards) AS o FROM base GROUP BY referee_id
),
pair AS (
    SELECT referee_id, club_id, COUNT(*) AS n, SUM(cards) AS o
    FROM   base GROUP BY referee_id, club_id
),
calc AS (
    SELECT p.referee_id, p.club_id, p.n, p.o, l.league_rate,
           (c.o - p.o) / NULLIF(c.n - p.n, 0) AS club_rate,    -- club with everyone else
           (r.o - p.o) / NULLIF(r.n - p.n, 0) AS ref_rate      -- referee with everyone else
    FROM   pair p
    JOIN   club_tot c ON c.club_id    = p.club_id
    JOIN   ref_tot  r ON r.referee_id = p.referee_id
    CROSS  JOIN league l
),
expct AS (
    SELECT calc.*, n * club_rate * ref_rate / league_rate AS expected
    FROM   calc
),
scored AS (
    SELECT expct.*, (o - expected) / NULLIF(SQRT(expected), 0) AS z
    FROM   expct
)
SELECT s.referee_id,
       r.full_name                              AS referee,
       s.club_id,
       cl.club_name,
       s.n                                      AS matches_together,
       s.o                                      AS observed_cards,
       ROUND(s.expected, 2)                     AS expected_cards,
       ROUND(s.z, 2)                            AS z_score,
       ROUND((s.o + 5) / (s.expected + 5), 2)   AS shrunk_ratio,
       CASE WHEN s.n < 4 OR s.expected IS NULL THEN 'NOT ENOUGH DATA'
            WHEN s.z >=  2.5                   THEN 'REVIEW - HARSHER'
            WHEN s.z <= -2.5                   THEN 'REVIEW - SOFTER'
            ELSE 'NORMAL' END                   AS bias_flag
FROM   scored s
JOIN   referees r ON r.referee_id = s.referee_id
JOIN   clubs   cl ON cl.club_id   = s.club_id;


-- ---------------------------------------------------------------------
-- 2. Referee x player (only minutes we know; per 90 minutes)
--    expected = minutes/90 x player's card rate without r x referee strictness factor
-- ---------------------------------------------------------------------
CREATE OR REPLACE VIEW v_referee_player_bias AS
WITH base AS (
    SELECT player_id, referee_id, minutes_played AS mins, cards
    FROM   v_player_appearances
    WHERE  minutes_played > 0
),
ref_factor AS (
    SELECT referee_id, cards_per_match / NULLIF(league_cards_per_match, 0) AS factor
    FROM   v_referee_strictness
),
player_tot AS (
    SELECT player_id, SUM(mins) AS mins, SUM(cards) AS cards FROM base GROUP BY player_id
),
pair AS (
    SELECT player_id, referee_id, COUNT(*) AS n, SUM(mins) AS mins, SUM(cards) AS o
    FROM   base GROUP BY player_id, referee_id
),
expct AS (
    SELECT p.player_id, p.referee_id, p.n, p.mins, p.o,
           p.mins / 90
           * (t.cards - p.o) * 90 / NULLIF(t.mins - p.mins, 0)
           * f.factor AS expected
    FROM   pair p
    JOIN   player_tot t ON t.player_id  = p.player_id
    JOIN   ref_factor f ON f.referee_id = p.referee_id
),
scored AS (
    SELECT expct.*, (o - expected) / NULLIF(SQRT(expected), 0) AS z FROM expct
)
SELECT s.referee_id,
       r.full_name                              AS referee,
       s.player_id,
       pl.full_name                             AS player,
       s.n                                      AS matches_together,
       s.mins                                   AS minutes_together,
       s.o                                      AS observed_cards,
       ROUND(s.expected, 2)                     AS expected_cards,
       ROUND(s.z, 2)                            AS z_score,
       CASE WHEN s.n < 4 OR s.expected IS NULL  THEN 'NOT ENOUGH DATA'
            WHEN s.z >= 2.5 AND s.o >= 3        THEN 'REVIEW - HARSHER'
            ELSE 'NORMAL' END                   AS bias_flag
FROM   scored s
JOIN   referees r  ON r.referee_id = s.referee_id
JOIN   players  pl ON pl.player_id = s.player_id;


-- ---------------------------------------------------------------------
-- 3. Home / away: does a referee card away teams more than the league does?
--    binomial z = (A - T p0) / sqrt(T p0 (1 - p0)), finals excluded
-- ---------------------------------------------------------------------
CREATE OR REPLACE VIEW v_referee_home_away AS
WITH c AS (
    SELECT referee_id,
           COUNT(DISTINCT match_id)                            AS matches,
           SUM(cards)                                          AS total_cards,
           SUM(CASE WHEN side = 'AWAY' THEN cards ELSE 0 END)  AS away_cards
    FROM   v_club_match_cards
    WHERE  is_neutral = 'N'
    GROUP  BY referee_id
),
p AS (
    SELECT SUM(away_cards) / SUM(total_cards) AS p0 FROM c
),
z AS (
    SELECT c.*, p.p0,
           (c.away_cards - c.total_cards * p.p0)
           / NULLIF(SQRT(c.total_cards * p.p0 * (1 - p.p0)), 0) AS z_score
    FROM   c CROSS JOIN p
)
SELECT z.referee_id,
       r.full_name                                        AS referee,
       z.matches, z.total_cards, z.away_cards,
       ROUND(100 * z.away_cards / NULLIF(z.total_cards, 0), 1) AS pct_to_away,
       ROUND(100 * z.p0, 1)                                AS league_pct_to_away,
       ROUND(z.z_score, 2)                                 AS z_score,
       CASE WHEN z.total_cards < 30   THEN 'NOT ENOUGH DATA'
            WHEN z.z_score >=  2.5    THEN 'REVIEW - AWAY TEAMS CARDED MORE'
            WHEN z.z_score <= -2.5    THEN 'REVIEW - HOME TEAMS CARDED MORE'
            ELSE 'NORMAL' END                              AS home_away_flag
FROM   z
JOIN   referees r ON r.referee_id = z.referee_id;


-- ---------------------------------------------------------------------
-- 4. Strictness by the referee's country (do some referee schools card more?)
-- ---------------------------------------------------------------------
CREATE OR REPLACE VIEW v_strictness_by_ref_country AS
SELECT referee_country,
       COUNT(*)                              AS referees,
       SUM(matches)                          AS matches,
       ROUND(SUM(cards) / SUM(matches), 2)   AS cards_per_match,
       MAX(league_cards_per_match)           AS league_cards_per_match
FROM   v_referee_strictness
GROUP  BY referee_country;


-- ---------------------------------------------------------------------
-- RESULTS
-- ---------------------------------------------------------------------

-- A. Is the away-team effect real for the whole competition? (test vs 50/50)
SELECT SUM(total_cards)                                          AS cards,
       SUM(away_cards)                                           AS away_cards,
       ROUND(100 * SUM(away_cards) / SUM(total_cards), 1)        AS pct_away,
       ROUND((SUM(away_cards) - 0.5 * SUM(total_cards))
             / SQRT(0.25 * SUM(total_cards)), 2)                 AS z_vs_50_50
FROM   v_referee_home_away;

-- B. How many referee-club pairs fall in each flag?
SELECT bias_flag, COUNT(*) AS pairs
FROM   v_referee_club_bias
GROUP  BY bias_flag
ORDER  BY pairs DESC;

-- C. Pairs to review (the core output for the referee manager)
SELECT referee, club_name, matches_together, observed_cards, expected_cards,
       z_score, shrunk_ratio, bias_flag
FROM   v_referee_club_bias
WHERE  bias_flag LIKE 'REVIEW%'
ORDER  BY ABS(z_score) DESC;

-- D. Closest to a flag (top 10 by z among pairs with 4+ matches)
SELECT referee, club_name, matches_together, observed_cards, expected_cards, z_score, bias_flag
FROM   v_referee_club_bias
WHERE  matches_together >= 4
ORDER  BY z_score DESC
FETCH  FIRST 10 ROWS ONLY;

-- E. Referees whose home/away split differs from the league
SELECT referee, matches, total_cards, pct_to_away, league_pct_to_away, z_score, home_away_flag
FROM   v_referee_home_away
WHERE  total_cards >= 30
ORDER  BY ABS(z_score) DESC
FETCH  FIRST 10 ROWS ONLY;

-- F. Player pairs flagged
SELECT referee, player, matches_together, observed_cards, expected_cards, z_score, bias_flag
FROM   v_referee_player_bias
WHERE  bias_flag LIKE 'REVIEW%'
ORDER  BY z_score DESC;

-- G. Strictness by referee country (2+ referees)
SELECT * FROM v_strictness_by_ref_country
WHERE  referees >= 2
ORDER  BY cards_per_match DESC;
