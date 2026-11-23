-- =====================================================================
--  14_context_and_refinements.sql   (run as FOOTREF - Day 10)
--  UCL Referee & Discipline Analytics - INSY 8311
--  Sharangabo Marvin Joseph - 29729
--
--  PART A - statistical refinements of the bias module
--    f_poisson_tail        exact P(X >= k) for small counts
--    v_referee_club_bias   z adjusted for overdispersion (cards come in bursts)
--    v_referee_player_bias exact Poisson p-value instead of z
--  PART B - match context ("tension") analysis
--    v_match_context         one row per match: stage, leg, crowd, derby...
--    v_score_state_minutes   minutes each team spent leading / level / trailing
--    v_cards_by_score_state  cards per 90 minutes in each score state
-- =====================================================================


-- =====================================================================
-- PART A. REFINEMENTS
-- =====================================================================

-- exact Poisson tail: probability of seeing k or more cards when lambda are expected
CREATE OR REPLACE FUNCTION f_poisson_tail (p_k NUMBER, p_lambda NUMBER)
RETURN NUMBER DETERMINISTIC IS
    v_term  NUMBER;
    v_cdf   NUMBER := 0;
BEGIN
    IF p_lambda IS NULL OR p_lambda <= 0 THEN
        RETURN NULL;
    END IF;
    IF p_k <= 0 THEN
        RETURN 1;
    END IF;

    v_term := EXP(-p_lambda);                 -- P(X = 0)
    FOR i IN 0 .. p_k - 1 LOOP
        IF i > 0 THEN
            v_term := v_term * p_lambda / i;  -- P(X = i) from P(X = i-1)
        END IF;
        v_cdf := v_cdf + v_term;
    END LOOP;

    RETURN GREATEST(1 - v_cdf, 0);
END;
/


-- referee x club, now with the overdispersion correction
--   dispersion phi = variance / mean of cards per team-match (1.0 = pure Poisson)
--   z_adjusted     = z / sqrt(phi)   -> the flag uses z_adjusted
CREATE OR REPLACE VIEW v_referee_club_bias AS
WITH base AS (
    SELECT referee_id, club_id, cards FROM v_club_match_cards
),
league AS (
    SELECT AVG(cards) AS league_rate,
           VARIANCE(cards) / AVG(cards) AS phi
    FROM   base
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
    SELECT p.referee_id, p.club_id, p.n, p.o, l.league_rate, l.phi,
           (c.o - p.o) / NULLIF(c.n - p.n, 0) AS club_rate,
           (r.o - p.o) / NULLIF(r.n - p.n, 0) AS ref_rate
    FROM   pair p
    JOIN   club_tot c ON c.club_id    = p.club_id
    JOIN   ref_tot  r ON r.referee_id = p.referee_id
    CROSS  JOIN league l
),
expct AS (
    SELECT calc.*, n * club_rate * ref_rate / league_rate AS expected FROM calc
),
scored AS (
    SELECT expct.*,
           (o - expected) / NULLIF(SQRT(expected), 0)       AS z,
           (o - expected) / NULLIF(SQRT(expected * phi), 0) AS z_adj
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
       ROUND(s.phi, 2)                          AS dispersion,
       ROUND(s.z_adj, 2)                        AS z_adjusted,
       ROUND((s.o + 5) / (s.expected + 5), 2)   AS shrunk_ratio,
       CASE WHEN s.n < 4 OR s.expected IS NULL THEN 'NOT ENOUGH DATA'
            WHEN s.z_adj >=  2.5               THEN 'REVIEW - HARSHER'
            WHEN s.z_adj <= -2.5               THEN 'REVIEW - SOFTER'
            ELSE 'NORMAL' END                   AS bias_flag
FROM   scored s
JOIN   referees r ON r.referee_id = s.referee_id
JOIN   clubs   cl ON cl.club_id   = s.club_id;


-- referee x player, with the exact Poisson p-value (counts are too small for z)
-- flag only when p < 0.001: we test thousands of pairs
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
)
SELECT e.referee_id,
       r.full_name                              AS referee,
       e.player_id,
       pl.full_name                             AS player,
       e.n                                      AS matches_together,
       e.mins                                   AS minutes_together,
       e.o                                      AS observed_cards,
       ROUND(e.expected, 2)                     AS expected_cards,
       ROUND(f_poisson_tail(e.o, e.expected), 5) AS p_value,
       CASE WHEN e.n < 4 OR e.expected IS NULL OR e.expected = 0 THEN 'NOT ENOUGH DATA'
            WHEN f_poisson_tail(e.o, e.expected) < 0.001          THEN 'REVIEW - HARSHER'
            ELSE 'NORMAL' END                   AS bias_flag
FROM   expct e
JOIN   referees r  ON r.referee_id = e.referee_id
JOIN   players  pl ON pl.player_id = e.player_id;


-- =====================================================================
-- PART B. MATCH CONTEXT
-- =====================================================================

-- one row per played match with everything that describes its "tension"
CREATE OR REPLACE VIEW v_match_context AS
SELECT m.match_id,
       m.season_id,
       m.stage_code,
       s.is_knockout,
       m.leg_no,
       m.is_neutral,
       m.attendance,
       st.capacity,
       -- crowd fill (unknown when attendance is impossible for the stadium)
       CASE WHEN m.attendance <= 1.05 * st.capacity
            THEN ROUND(LEAST(m.attendance / st.capacity, 1), 3) END        AS fill_ratio,
       CASE WHEN h.country_id = a.country_id THEN 'Y' ELSE 'N' END          AS same_country,
       ABS(m.home_goals - m.away_goals)                                     AS final_margin,
       (SELECT COUNT(*) FROM referee_card_log l WHERE l.match_id = m.match_id) AS cards,
       (SELECT COUNT(*) FROM referee_card_log l
        JOIN   card_reasons cr ON cr.reason_code = l.reason_code
        WHERE  l.match_id = m.match_id AND cr.reason_group = 'BEHAVIOUR')    AS behaviour_cards
FROM   matches m
JOIN   stages s         ON s.stage_code  = m.stage_code
JOIN   clubs h          ON h.club_id     = m.home_club_id
JOIN   clubs a          ON a.club_id     = m.away_club_id
LEFT   JOIN stadiums st ON st.stadium_id = m.stadium_id
WHERE  m.status = 'PLAYED';


-- minutes of each match spent with the home side leading / level / trailing
-- (built from the goal minutes; a match lasts 120 if anything happened after 90)
CREATE OR REPLACE VIEW v_score_state_minutes AS
WITH goals AS (
    SELECT e.match_id, e.minute,
           CASE WHEN e.club_id = m.home_club_id THEN 1 ELSE -1 END AS delta
    FROM   match_events e
    JOIN   matches m ON m.match_id = e.match_id
    WHERE  e.event_type = 'GOAL' AND e.minute IS NOT NULL
),
match_end AS (
    SELECT match_id, CASE WHEN MAX(minute) > 90 THEN 120 ELSE 90 END AS end_minute
    FROM   match_events
    GROUP  BY match_id
),
points AS (
    SELECT match_id, minute, delta FROM goals
    UNION ALL
    SELECT match_id, 0, 0 FROM matches WHERE status = 'PLAYED'
    UNION ALL
    SELECT match_id, end_minute, 0 FROM match_end
),
running AS (
    SELECT match_id, minute,
           SUM(delta) OVER (PARTITION BY match_id ORDER BY minute, delta
                            ROWS UNBOUNDED PRECEDING)                AS home_diff,
           LEAD(minute) OVER (PARTITION BY match_id ORDER BY minute, delta) AS next_minute
    FROM   points
)
SELECT match_id,
       SUM(CASE WHEN home_diff > 0 THEN next_minute - minute ELSE 0 END) AS home_leading_min,
       SUM(CASE WHEN home_diff = 0 THEN next_minute - minute ELSE 0 END) AS level_min,
       SUM(CASE WHEN home_diff < 0 THEN next_minute - minute ELSE 0 END) AS home_trailing_min
FROM   running
WHERE  next_minute IS NOT NULL
GROUP  BY match_id;


-- fair comparison: cards per 90 minutes spent in each state
-- (one team leads exactly when the other trails; level time counts for both teams)
CREATE OR REPLACE VIEW v_cards_by_score_state AS
WITH team_minutes AS (
    SELECT SUM(home_leading_min + home_trailing_min) AS leading_min,   -- someone leads
           SUM(home_leading_min + home_trailing_min) AS trailing_min,  -- someone trails
           2 * SUM(level_min)                        AS level_min
    FROM   v_score_state_minutes
),
cards AS (
    SELECT SUM(CASE WHEN score_diff_at_card > 0 THEN 1 ELSE 0 END) AS leading_cards,
           SUM(CASE WHEN score_diff_at_card = 0 THEN 1 ELSE 0 END) AS level_cards,
           SUM(CASE WHEN score_diff_at_card < 0 THEN 1 ELSE 0 END) AS trailing_cards
    FROM   referee_card_log
    WHERE  score_diff_at_card IS NOT NULL
)
SELECT 'LEADING' AS team_state, c.leading_cards AS cards, t.leading_min AS team_minutes,
       ROUND(90 * c.leading_cards / t.leading_min, 3) AS cards_per_90
FROM   cards c CROSS JOIN team_minutes t
UNION ALL
SELECT 'LEVEL', c.level_cards, t.level_min, ROUND(90 * c.level_cards / t.level_min, 3)
FROM   cards c CROSS JOIN team_minutes t
UNION ALL
SELECT 'TRAILING', c.trailing_cards, t.trailing_min, ROUND(90 * c.trailing_cards / t.trailing_min, 3)
FROM   cards c CROSS JOIN team_minutes t;


-- =====================================================================
-- RESULTS
-- =====================================================================

PROMPT ===== R1. How bursty are cards? (dispersion; 1.0 = no bursts) =====
SELECT DISTINCT dispersion FROM v_referee_club_bias;

PROMPT ===== R2. Referee-club flags after the correction =====
SELECT bias_flag, COUNT(*) AS pairs FROM v_referee_club_bias GROUP BY bias_flag ORDER BY pairs DESC;

SELECT referee, club_name, matches_together, observed_cards, expected_cards,
       z_score, z_adjusted, bias_flag
FROM   v_referee_club_bias
WHERE  matches_together >= 4
ORDER  BY z_adjusted DESC
FETCH  FIRST 5 ROWS ONLY;

PROMPT ===== R3. Per-match cards behind the top pair (one heated match or a pattern?) =====
SELECT m.match_date, h.club_name AS home, a.club_name AS away, v.cards AS cards_to_club,
       mc.cards AS cards_in_match
FROM   v_referee_club_bias b
JOIN   v_club_match_cards v ON v.referee_id = b.referee_id AND v.club_id = b.club_id
JOIN   matches m            ON m.match_id = v.match_id
JOIN   clubs h              ON h.club_id = m.home_club_id
JOIN   clubs a              ON a.club_id = m.away_club_id
JOIN   v_match_context mc   ON mc.match_id = v.match_id
WHERE  (b.referee_id, b.club_id) = (SELECT referee_id, club_id FROM v_referee_club_bias
                                    WHERE  matches_together >= 4
                                    ORDER  BY z_adjusted DESC FETCH FIRST 1 ROW ONLY)
ORDER  BY m.match_date;

PROMPT ===== R4. Referee-player flags with exact p-values =====
SELECT bias_flag, COUNT(*) AS pairs FROM v_referee_player_bias GROUP BY bias_flag;

SELECT referee, player, matches_together, observed_cards, expected_cards, p_value, bias_flag
FROM   v_referee_player_bias
WHERE  matches_together >= 4
ORDER  BY p_value
FETCH  FIRST 5 ROWS ONLY;

PROMPT ===== R5. Cards per match: league phase vs knockouts vs final =====
SELECT CASE WHEN stage_code = 'FINAL' THEN 'FINAL'
            WHEN is_knockout = 'Y'    THEN 'KNOCKOUT'
            ELSE 'GROUP / LEAGUE' END    AS stage_type,
       COUNT(*)                          AS matches,
       ROUND(AVG(cards), 2)              AS cards_per_match,
       ROUND(AVG(behaviour_cards), 2)    AS behaviour_per_match
FROM   v_match_context
GROUP  BY CASE WHEN stage_code = 'FINAL' THEN 'FINAL'
               WHEN is_knockout = 'Y'    THEN 'KNOCKOUT'
               ELSE 'GROUP / LEAGUE' END
ORDER  BY cards_per_match;

PROMPT ===== R6. First leg vs second leg =====
SELECT leg_no, COUNT(*) AS matches, ROUND(AVG(cards), 2) AS cards_per_match
FROM   v_match_context
WHERE  leg_no IS NOT NULL
GROUP  BY leg_no ORDER BY leg_no;

PROMPT ===== R7. Crowd size and stadium fill =====
SELECT CASE WHEN attendance <  30000 THEN '1) under 30k'
            WHEN attendance <  50000 THEN '2) 30k-50k'
            WHEN attendance <  70000 THEN '3) 50k-70k'
            ELSE '4) 70k+' END          AS crowd,
       COUNT(*)                         AS matches,
       ROUND(AVG(cards), 2)             AS cards_per_match
FROM   v_match_context
WHERE  attendance IS NOT NULL AND is_neutral = 'N'
GROUP  BY CASE WHEN attendance <  30000 THEN '1) under 30k'
               WHEN attendance <  50000 THEN '2) 30k-50k'
               WHEN attendance <  70000 THEN '3) 50k-70k'
               ELSE '4) 70k+' END
ORDER  BY crowd;

SELECT CASE WHEN fill_ratio <  0.80 THEN '1) under 80% full'
            WHEN fill_ratio <  0.95 THEN '2) 80-95% full'
            ELSE '3) 95%+ full' END     AS stadium_fill,
       COUNT(*)                         AS matches,
       ROUND(AVG(cards), 2)             AS cards_per_match
FROM   v_match_context
WHERE  fill_ratio IS NOT NULL AND is_neutral = 'N'
GROUP  BY CASE WHEN fill_ratio <  0.80 THEN '1) under 80% full'
               WHEN fill_ratio <  0.95 THEN '2) 80-95% full'
               ELSE '3) 95%+ full' END
ORDER  BY stadium_fill;

PROMPT ===== R8. Same-country ties (e.g. two Spanish clubs) =====
SELECT same_country, COUNT(*) AS matches, ROUND(AVG(cards), 2) AS cards_per_match
FROM   v_match_context
GROUP  BY same_country;

PROMPT ===== R9. When are cards shown? (minute buckets) =====
SELECT CASE WHEN card_minute <= 30 THEN '1) 0-30'
            WHEN card_minute <= 60 THEN '2) 31-60'
            WHEN card_minute <= 75 THEN '3) 61-75'
            WHEN card_minute <= 90 THEN '4) 76-90'
            ELSE '5) extra time' END    AS minutes,
       COUNT(*)                         AS cards,
       ROUND(100 * RATIO_TO_REPORT(COUNT(*)) OVER (), 1) AS pct
FROM   referee_card_log
WHERE  card_minute IS NOT NULL
GROUP  BY CASE WHEN card_minute <= 30 THEN '1) 0-30'
               WHEN card_minute <= 60 THEN '2) 31-60'
               WHEN card_minute <= 75 THEN '3) 61-75'
               WHEN card_minute <= 90 THEN '4) 76-90'
               ELSE '5) extra time' END
ORDER  BY minutes;

PROMPT ===== R10. Leading / level / trailing - fair version (per 90 minutes in that state) =====
SELECT * FROM v_cards_by_score_state;

PROMPT ===== DONE =====
