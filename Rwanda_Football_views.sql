-- 1. Automated Rwandan Premier League Standings
CREATE OR REPLACE VIEW vw_league_standings AS
SELECT
    RANK() OVER (ORDER BY c.league_points DESC, (NVL(gf.goals_for, 0) - NVL(ga.goals_against, 0)) DESC, c.club_name) AS position,
    c.club_name,
    c.division,
    NVL(mp.matches_played, 0) AS played,
    NVL(gf.goals_for, 0)      AS gf,
    NVL(ga.goals_against, 0)  AS ga,
    (NVL(gf.goals_for, 0) - NVL(ga.goals_against, 0)) AS gd,
    c.league_points           AS pts
FROM clubs c
LEFT JOIN (
    SELECT club_id, COUNT(*) AS matches_played
    FROM (
        SELECT home_club_id AS club_id FROM matches WHERE status = 'COMPLETED'
        UNION ALL
        SELECT away_club_id AS club_id FROM matches WHERE status = 'COMPLETED'
    )
    GROUP BY club_id
) mp ON c.club_id = mp.club_id
LEFT JOIN (
    SELECT club_id, SUM(goals) AS goals_for
    FROM (
        SELECT home_club_id AS club_id, home_goals AS goals FROM matches WHERE status = 'COMPLETED'
        UNION ALL
        SELECT away_club_id AS club_id, away_goals AS goals FROM matches WHERE status = 'COMPLETED'
    )
    GROUP BY club_id
) gf ON c.club_id = gf.club_id
LEFT JOIN (
    SELECT club_id, SUM(goals) AS goals_against
    FROM (
        SELECT home_club_id AS club_id, away_goals AS goals FROM matches WHERE status = 'COMPLETED'
        UNION ALL
        SELECT away_club_id AS club_id, home_goals AS goals FROM matches WHERE status = 'COMPLETED'
    )
    GROUP BY club_id
) ga ON c.club_id = ga.club_id
WITH READ ONLY;

-- 2. Player Performance & Conversion Rate (Top Scorers)
CREATE OR REPLACE VIEW vw_player_performance AS
SELECT
    p.player_id,
    p.full_name,
    c.club_name,
    FLOOR(MONTHS_BETWEEN(SYSDATE, p.date_of_birth) / 12) AS age,
    p.status,
    COUNT(CASE WHEN e.event_type = 'GOAL' THEN 1 END)     AS goals,
    COUNT(CASE WHEN e.event_type = 'SHOT' THEN 1 END)     AS shots,
    ROUND(
        COUNT(CASE WHEN e.event_type = 'GOAL' THEN 1 END) * 100.0 /
        NULLIF(COUNT(CASE WHEN e.event_type IN ('GOAL', 'SHOT') THEN 1 END), 0),
        2
    ) AS shot_conversion_pct
FROM player p
JOIN clubs c ON p.club_id = c.club_id
LEFT JOIN match_events e ON p.player_id = e.player_id
GROUP BY p.player_id, p.full_name, c.club_name, p.date_of_birth, p.status
ORDER BY goals DESC, shot_conversion_pct DESC
WITH READ ONLY;

-- 3. Discipline & Suspension Risk Report
CREATE OR REPLACE VIEW vw_discipline_report AS
SELECT
    p.full_name,
    c.club_name,
    p.status,
    COUNT(CASE WHEN e.event_type = 'YELLOW' THEN 1 END)   AS yellow_cards,
    COUNT(CASE WHEN e.event_type = 'RED_CARD' THEN 1 END) AS red_cards,
    CASE
        WHEN COUNT(CASE WHEN e.event_type = 'RED_CARD' THEN 1 END) >= 1 THEN 'HIGH RISK (RED CARD)'
        WHEN MOD(COUNT(CASE WHEN e.event_type = 'YELLOW' THEN 1 END), 3) = 2 THEN '1 YELLOW FROM SUSPENSION'
        ELSE 'NORMAL'
    END AS discipline_flag
FROM player p
JOIN clubs c ON p.club_id = c.club_id
LEFT JOIN match_events e ON p.player_id = e.player_id
GROUP BY p.full_name, c.club_name, p.status
ORDER BY red_cards DESC, yellow_cards DESC
WITH READ ONLY;

-- 4. Stadium Ticketing & Revenue Summary
CREATE OR REPLACE VIEW vw_stadium_revenue AS
SELECT
    s.stadium_name,
    pd.district_name,
    s.max_capacity,
    COUNT(t.ticket_id)         AS tickets_sold,
    NVL(SUM(t.price_rwf), 0)   AS total_revenue_rwf,
    ROUND(COUNT(t.ticket_id) * 100.0 / s.max_capacity, 2) AS utilization_pct
FROM stadium s
JOIN province_district pd ON s.district_id = pd.district_id
LEFT JOIN matches m ON s.stadium_id = m.stadium_id
LEFT JOIN ticket_sales t ON m.match_id = t.match_id
GROUP BY s.stadium_name, pd.district_name, s.max_capacity
ORDER BY total_revenue_rwf DESC
WITH READ ONLY;

-- 5. Match Outcome Prediction Metrics (Attacking Strength Index per Club)
CREATE OR REPLACE VIEW vw_club_prediction_metrics AS
SELECT
    c.club_id,
    c.club_name,
    c.league_points,
    COUNT(CASE WHEN e.event_type = 'GOAL' THEN 1 END) AS total_goals_logged,
    COUNT(CASE WHEN e.event_type = 'SHOT' THEN 1 END) AS total_shots_logged,
    COUNT(CASE WHEN e.event_type IN ('YELLOW', 'RED_CARD') THEN 1 END) AS total_cards,
    ROUND(
        (COUNT(CASE WHEN e.event_type = 'GOAL' THEN 1 END) * 3.0) +
        (COUNT(CASE WHEN e.event_type = 'SHOT' THEN 1 END) * 0.2) -
        (COUNT(CASE WHEN e.event_type = 'RED_CARD' THEN 1 END) * 2.0),
        2
    ) AS attacking_power_index
FROM clubs c
LEFT JOIN player p ON c.club_id = p.club_id
LEFT JOIN match_events e ON p.player_id = e.player_id
GROUP BY c.club_id, c.club_name, c.league_points
ORDER BY attacking_power_index DESC
WITH READ ONLY;