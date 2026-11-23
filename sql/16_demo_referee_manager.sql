-- =====================================================================
--  16_demo_referee_manager.sql   (run as FOOTREF - after 15)
--  The 10-minute demo: what the system does for a referee manager.
--    D1  Backtest: does the prediction beat a plain average?
--    D2  Bias flags + robustness check
--    D3  Context findings with significance (z)
--    D4  Referee report
--    D5  Live workflow on a demo fixture: suggest -> check -> appoint
-- =====================================================================

SET SERVEROUTPUT ON SIZE UNLIMITED

PROMPT ===== D1. BACKTEST (predict 2025/26 using only earlier matches) =====
BEGIN
    pkg_referee_analysis.run_backtest(2025);
END;
/

-- error by stage (where is the model better / worse?)
SELECT m.stage_code,
       COUNT(*)                                            AS matches,
       ROUND(AVG(ABS(b.predicted_cards - b.actual_cards)), 2) AS model_mae,
       ROUND(AVG(ABS(b.naive_cards     - b.actual_cards)), 2) AS naive_mae
FROM   prediction_backtest b JOIN matches m ON m.match_id = b.match_id
GROUP  BY m.stage_code
ORDER  BY matches DESC;


PROMPT ===== D2. BIAS FLAGS AND ROBUSTNESS =====
SELECT referee, club_name, matches_together, observed_cards, expected_cards, z_adjusted,
       pkg_referee_analysis.robust_flag(referee_id, club_id) AS robust_result
FROM   v_referee_club_bias
WHERE  bias_flag LIKE 'REVIEW%'
ORDER  BY z_adjusted DESC;


PROMPT ===== D3. CONTEXT FINDINGS WITH SIGNIFICANCE (|z| >= 2 = significant) =====
WITH g AS (
    SELECT SUM(CASE WHEN is_knockout = 'N' THEN cards END)               AS c_league,
           SUM(CASE WHEN is_knockout = 'N' THEN 1 END)                   AS n_league,
           SUM(CASE WHEN is_knockout = 'Y' AND stage_code <> 'FINAL' THEN cards END) AS c_ko,
           SUM(CASE WHEN is_knockout = 'Y' AND stage_code <> 'FINAL' THEN 1 END)     AS n_ko,
           SUM(CASE WHEN leg_no = 2 THEN cards END) AS c_leg2, SUM(CASE WHEN leg_no = 2 THEN 1 END) AS n_leg2,
           SUM(CASE WHEN leg_no = 1 THEN cards END) AS c_leg1, SUM(CASE WHEN leg_no = 1 THEN 1 END) AS n_leg1,
           SUM(CASE WHEN fill_ratio <  0.80 AND is_neutral = 'N' THEN cards END) AS c_half,
           SUM(CASE WHEN fill_ratio <  0.80 AND is_neutral = 'N' THEN 1 END)     AS n_half,
           SUM(CASE WHEN fill_ratio >= 0.95 AND is_neutral = 'N' THEN cards END) AS c_full,
           SUM(CASE WHEN fill_ratio >= 0.95 AND is_neutral = 'N' THEN 1 END)     AS n_full,
           SUM(CASE WHEN same_country = 'Y' THEN cards END) AS c_same, SUM(CASE WHEN same_country = 'Y' THEN 1 END) AS n_same,
           SUM(CASE WHEN same_country = 'N' THEN cards END) AS c_diff, SUM(CASE WHEN same_country = 'N' THEN 1 END) AS n_diff
    FROM   v_match_context
)
SELECT 'Knockout vs league phase' AS comparison,
       ROUND(c_ko / n_ko, 2) AS rate_a, ROUND(c_league / n_league, 2) AS rate_b,
       pkg_referee_analysis.rate_diff_z(c_ko, n_ko, c_league, n_league) AS z FROM g
UNION ALL
SELECT 'Second leg vs first leg', ROUND(c_leg2 / n_leg2, 2), ROUND(c_leg1 / n_leg1, 2),
       pkg_referee_analysis.rate_diff_z(c_leg2, n_leg2, c_leg1, n_leg1) FROM g
UNION ALL
SELECT 'Stadium <80% full vs 95%+ full', ROUND(c_half / n_half, 2), ROUND(c_full / n_full, 2),
       pkg_referee_analysis.rate_diff_z(c_half, n_half, c_full, n_full) FROM g
UNION ALL
SELECT 'Same-country tie vs other', ROUND(c_same / n_same, 2), ROUND(c_diff / n_diff, 2),
       pkg_referee_analysis.rate_diff_z(c_same, n_same, c_diff, n_diff) FROM g;


PROMPT ===== D4. REFEREE REPORT: Anthony Taylor =====
DECLARE
    v_id NUMBER;
BEGIN
    SELECT referee_id INTO v_id FROM referees WHERE full_name = 'Anthony Taylor';
    pkg_referee_analysis.referee_report(v_id);
END;
/


PROMPT ===== D5. LIVE WORKFLOW: FC Barcelona v Inter, 8 Dec 2026 (demo fixture) =====
DECLARE
    v_match  NUMBER := seq_local_match_id.NEXTVAL;

    FUNCTION ref_id (p_name VARCHAR2) RETURN NUMBER IS
        v NUMBER;
    BEGIN
        SELECT referee_id INTO v FROM referees WHERE full_name = p_name;
        RETURN v;
    END;
BEGIN
    INSERT INTO matches (match_id, season_id, stage_code, round_label, match_date,
                         home_club_id, away_club_id, source_url)
    VALUES (v_match, 2026, 'LEAGUE', 'DEMO', DATE '2026-12-08', 131, 46, 'DEMO');
    COMMIT;

    DBMS_OUTPUT.PUT_LINE('--- 1. Who can referee this match? ---');
    pkg_referee_analysis.suggest_referees(v_match, 5);

    DBMS_OUTPUT.PUT_LINE(CHR(10) || '--- 2. Manager considers Anthony Taylor (flagged with Barcelona) ---');
    pkg_referee_analysis.check_appointment(ref_id('Anthony Taylor'), v_match);

    DBMS_OUTPUT.PUT_LINE(CHR(10) || '--- 3. Manager tries a Spanish referee ---');
    pkg_referee_analysis.appoint_referee(ref_id('Jesús Gil Manzano'), v_match);

    DBMS_OUTPUT.PUT_LINE(CHR(10) || '--- 4. Manager appoints Slavko Vincic ---');
    pkg_referee_analysis.appoint_referee(ref_id('Slavko Vincic'), v_match);

    -- remove the demo fixture so the database holds only real matches
    DELETE FROM referee_appointments WHERE match_id = v_match;
    DELETE FROM matches              WHERE match_id = v_match;
    COMMIT;
    DBMS_OUTPUT.PUT_LINE(CHR(10) || '(demo fixture removed)');
END;
/

PROMPT ===== DONE =====
