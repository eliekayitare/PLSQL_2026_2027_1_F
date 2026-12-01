-- =====================================================================
-- Tactical Intelligence System
-- ETL_LOAD_PKG : validate staged rows and load them into the core tables
--
-- This file holds the COMPLETE package source and grows with each step
-- of Task 3.4 (CREATE OR REPLACE recompiles it). Run scripts call it:
--     sql/phase3/04_load_reference_data.sql   (step 3.4a)
--     sql/phase3/05_merge_team_spellings.sql  (step 3.4a, source spelling fixes)
--
-- Rules:
--   * only a RUNNING run of the right source is processed (ORA-20105)
--   * everything is idempotent (MERGE): running a step twice adds nothing
--   * the package never COMMITs - the run script decides
--
-- Run AS TACTICAL_ADMIN (normally through a run script).
-- =====================================================================

CREATE OR REPLACE PACKAGE etl_load_pkg AUTHID DEFINER AS

  e_wrong_run EXCEPTION;  PRAGMA EXCEPTION_INIT(e_wrong_run, -20105);

  e_team_in_use EXCEPTION;  PRAGMA EXCEPTION_INIT(e_team_in_use, -20106);

  -- Step 3.4a: seasons, teams, football-data team names, referees
  -- from a RUNNING FOOTBALL_DATA run.
  PROCEDURE load_reference_data(p_run_id IN NUMBER);

  -- One club spelled two ways by the source: keep p_keep_name as the team,
  -- make p_variant_name another spelling of it (TEAM_NAME_MAP) and remove
  -- the duplicate team. Idempotent. ORA-20106 if the duplicate is already
  -- used by matches (merging then would need a data migration).
  PROCEDURE merge_team_spelling(p_country      IN VARCHAR2,
                                p_keep_name    IN VARCHAR2,
                                p_variant_name IN VARCHAR2);

  -- Step 3.4b: every staged football-data row is either loaded into
  -- MATCHES (+ MATCH_TEAM_STATS, MATCH_ODDS) or written to
  -- REJECTED_RECORDS with its reason; then the run is closed as SUCCESS.
  -- The ETL_RUNS check constraint refuses SUCCESS unless
  -- rows_read = rows_loaded + rows_rejected, so no row can go missing.
  -- Phase 9: a row whose match is already SCHEDULED (an upcoming fixture)
  -- COMPLETES that match (score, result, status PLAYED) instead of adding
  -- a second one, so its predictions stay linked to it; odds are merged.
  PROCEDURE load_fd_matches(p_run_id IN NUMBER);

  -- Undo a SUCCESS run whose load was wrong: delete what it loaded
  -- (odds, statistics, matches, rejected records) and mark it FAILED with
  -- the reason, so the history stays honest. ORA-20108 unless SUCCESS.
  PROCEDURE void_run(p_run_id IN NUMBER, p_reason IN VARCHAR2);

  -- Delete the staging rows of every FAILED run (they are never processed).
  PROCEDURE purge_failed_staging;

  -- Step 3.4c: decide which football-data team each Transfermarkt club is,
  -- by VOTING over games (same date + same score), then record the club id
  -- on TEAMS, its Transfermarkt spellings in TEAM_NAME_MAP, and the
  -- Transfermarkt game id on each linked MATCH. ORA-20111 if any club is
  -- ambiguous (winner < 5 x runner-up) or two clubs claim the same team.
  PROCEDURE link_transfermarkt(p_run_id IN NUMBER);

  -- Step 3.4d: Transfermarkt players, appearances, lineups (started Y/N)
  -- and match events; every staged row of the run is loaded or rejected
  -- with a reason, then the run is closed as SUCCESS (balance enforced by
  -- CK_ETL_RUNS_BALANCE). Requires link_transfermarkt to have run.
  PROCEDURE load_tm_data(p_run_id IN NUMBER);

END etl_load_pkg;
/

CREATE OR REPLACE PACKAGE BODY etl_load_pkg AS

  -- ORA-20105 unless the run exists, is RUNNING and belongs to p_source
  PROCEDURE assert_run(p_run_id IN NUMBER, p_source IN VARCHAR2) IS
    v_status etl_runs.status%TYPE;
    v_source etl_runs.source%TYPE;
  BEGIN
    SELECT status, source INTO v_status, v_source FROM etl_runs WHERE run_id = p_run_id;
    IF v_status <> 'RUNNING' OR v_source <> p_source THEN
      RAISE_APPLICATION_ERROR(-20105,
        'Run ' || p_run_id || ' is a ' || v_status || ' ' || v_source
        || ' run; this step needs a RUNNING ' || p_source || ' run.');
    END IF;
  EXCEPTION
    WHEN NO_DATA_FOUND THEN
      RAISE_APPLICATION_ERROR(-20105, 'Run ' || p_run_id || ' does not exist.');
  END assert_run;

  PROCEDURE say(p_label IN VARCHAR2, p_rows IN NUMBER, p_what IN VARCHAR2 DEFAULT 'new rows') IS
  BEGIN
    DBMS_OUTPUT.PUT_LINE(RPAD(p_label, 45, '.') || LPAD(p_rows, 8) || ' ' || p_what);
  END say;

  -- -------------------------------------------------------------------
  -- Step 3.4a
  -- -------------------------------------------------------------------
  PROCEDURE load_reference_data(p_run_id IN NUMBER) IS
  BEGIN
    assert_run(p_run_id, 'FOOTBALL_DATA');

    -- Seasons: main files carry the season in their folder name
    -- (football_data/0001/E0.csv = 2000/01); extra files in a column
    -- ('2012/2013' = split season, '2012' = calendar season).
    MERGE INTO seasons s
    USING (
      SELECT DISTINCT start_year, end_year FROM (
        SELECT 2000 + TO_NUMBER(SUBSTR(source_file, 15, 2)) AS start_year,
               2001 + TO_NUMBER(SUBSTR(source_file, 15, 2)) AS end_year
        FROM   stg_fd_matches
        WHERE  run_id = p_run_id AND parse_error IS NULL
        AND    REGEXP_LIKE(source_file, '^football_data/[0-9]{4}/')
        UNION
        SELECT TO_NUMBER(SUBSTR(TRIM(season), 1, 4)),
               TO_NUMBER(SUBSTR(TRIM(season), 1, 4))
                 + CASE WHEN INSTR(season, '/') > 0 THEN 1 ELSE 0 END
        FROM   stg_fd_extra_matches
        WHERE  run_id = p_run_id AND parse_error IS NULL
        AND    REGEXP_LIKE(TRIM(season), '^[0-9]{4}(/[0-9]{4})?$'))) src
    ON (s.start_year = src.start_year AND s.end_year = src.end_year)
    WHEN NOT MATCHED THEN
      INSERT (season_label, start_year, end_year)
      VALUES (CASE WHEN src.end_year = src.start_year THEN TO_CHAR(src.start_year)
                   ELSE src.start_year || '/' || SUBSTR(TO_CHAR(src.end_year), 3, 2) END,
              src.start_year, src.end_year);
    say('seasons', SQL%ROWCOUNT);

    -- Teams: one per (name, country). The country comes from the
    -- competition (main files) or from the file's Country column (extra).
    MERGE INTO teams t
    USING (
      SELECT names.team_name, names.country FROM (
      SELECT DISTINCT team_name, country FROM (
        SELECT TRIM(s.home_team) AS team_name, c.country
        FROM   stg_fd_matches s JOIN competitions c ON c.fd_code = TRIM(s.div)
        WHERE  s.run_id = p_run_id AND s.parse_error IS NULL
        UNION ALL
        SELECT TRIM(s.away_team), c.country
        FROM   stg_fd_matches s JOIN competitions c ON c.fd_code = TRIM(s.div)
        WHERE  s.run_id = p_run_id AND s.parse_error IS NULL
        UNION ALL
        SELECT TRIM(home_team), TRIM(country)
        FROM   stg_fd_extra_matches WHERE run_id = p_run_id AND parse_error IS NULL
        UNION ALL
        SELECT TRIM(away_team), TRIM(country)
        FROM   stg_fd_extra_matches WHERE run_id = p_run_id AND parse_error IS NULL)
      WHERE team_name IS NOT NULL AND country IS NOT NULL) names
      -- a spelling already known in TEAM_NAME_MAP (e.g. a merged variant)
      -- belongs to an existing team: never create a second team for it
      WHERE NOT EXISTS (SELECT 1 FROM team_name_map m
                        WHERE  m.source = 'FOOTBALL_DATA' AND m.country = names.country
                        AND    m.source_name = names.team_name)) src
    ON (t.team_name = src.team_name AND t.country = src.country)
    WHEN NOT MATCHED THEN
      INSERT (team_name, country) VALUES (src.team_name, src.country);
    say('teams', SQL%ROWCOUNT);

    -- How football-data.co.uk spells each team (the canonical name IS the
    -- football-data spelling; Transfermarkt spellings are added in 3.4c)
    MERGE INTO team_name_map m
    USING (SELECT 'FOOTBALL_DATA' AS source, country, team_name AS source_name, team_id
           FROM   teams) src
    ON (m.source = src.source AND m.country = src.country AND m.source_name = src.source_name)
    WHEN NOT MATCHED THEN
      INSERT (source, country, source_name, team_id)
      VALUES (src.source, src.country, src.source_name, src.team_id);
    say('team_name_map (FOOTBALL_DATA spellings)', SQL%ROWCOUNT);

    -- Referees (football-data.co.uk records them for English/Scottish leagues)
    MERGE INTO referees r
    USING (SELECT DISTINCT TRIM(referee) AS referee_name
           FROM   stg_fd_matches
           WHERE  run_id = p_run_id AND parse_error IS NULL AND TRIM(referee) IS NOT NULL) src
    ON (r.referee_name = src.referee_name)
    WHEN NOT MATCHED THEN
      INSERT (referee_name) VALUES (src.referee_name);
    say('referees', SQL%ROWCOUNT);
  END load_reference_data;

  PROCEDURE merge_team_spelling(p_country      IN VARCHAR2,
                                p_keep_name    IN VARCHAR2,
                                p_variant_name IN VARCHAR2) IS
    v_keep_id    teams.team_id%TYPE;
    v_variant_id teams.team_id%TYPE;
    v_used       NUMBER;
  BEGIN
    SELECT team_id INTO v_keep_id
    FROM   teams WHERE country = p_country AND team_name = p_keep_name;

    BEGIN
      SELECT team_id INTO v_variant_id
      FROM   teams WHERE country = p_country AND team_name = p_variant_name;
    EXCEPTION
      WHEN NO_DATA_FOUND THEN v_variant_id := NULL;     -- already merged
    END;

    IF v_variant_id IS NOT NULL THEN
      SELECT COUNT(*) INTO v_used FROM matches
      WHERE  home_team_id = v_variant_id OR away_team_id = v_variant_id;
      IF v_used > 0 THEN
        RAISE_APPLICATION_ERROR(-20106, 'Team "' || p_variant_name || '" is already used by '
          || v_used || ' matches; merge spellings before loading matches.');
      END IF;
      -- every spelling of the duplicate now points to the kept team
      UPDATE team_name_map SET team_id = v_keep_id WHERE team_id = v_variant_id;
      DELETE FROM teams WHERE team_id = v_variant_id;
    END IF;

    -- make sure the variant spelling is mapped to the kept team
    MERGE INTO team_name_map m
    USING (SELECT 'FOOTBALL_DATA' AS source, p_country AS country,
                  p_variant_name AS source_name FROM dual) src
    ON (m.source = src.source AND m.country = src.country AND m.source_name = src.source_name)
    WHEN NOT MATCHED THEN
      INSERT (source, country, source_name, team_id)
      VALUES (src.source, src.country, src.source_name, v_keep_id);

    DBMS_OUTPUT.PUT_LINE('merged: ' || p_country || ' "' || p_variant_name || '" -> "'
                         || p_keep_name || '" (team ' || v_keep_id || ')'
                         || CASE WHEN v_variant_id IS NULL THEN ' - already merged' END);
  EXCEPTION
    WHEN NO_DATA_FOUND THEN
      RAISE_APPLICATION_ERROR(-20106, 'Team to keep "' || p_keep_name || '" (' || p_country
                              || ') does not exist.');
  END merge_team_spelling;

  -- -------------------------------------------------------------------
  -- Step 3.4b
  -- -------------------------------------------------------------------
  PROCEDURE load_fd_matches(p_run_id IN NUMBER) IS
    v_read      NUMBER;
    v_in_files  NUMBER;
    v_work      NUMBER;
    v_rejected  NUMBER;
    v_loaded    NUMBER;
    v_stats     NUMBER;
    v_odds      NUMBER;
    v_parts     NUMBER;
    v_completed NUMBER;
  BEGIN
    assert_run(p_run_id, 'FOOTBALL_DATA');

    -- 1. Check every staged row ONCE (functions, joins, duplicate ranking)
    INSERT INTO etl_fd_work
    SELECT * FROM v_fd_all_checked WHERE run_id = p_run_id;
    v_work := SQL%ROWCOUNT;
    say('rows checked', v_work, 'rows');

    -- 2. Invalid MATCH rows -> REJECTED_RECORDS, raw line kept unchanged
    INSERT INTO rejected_records (run_id, source_file, source_line, target_table,
                                  raw_record, reason_code, reason_text)
    SELECT run_id, source_file, source_line, 'MATCHES',
           raw_record, final_reason, etl_util_pkg.reason_text(final_reason)
    FROM   etl_fd_work
    WHERE  final_reason IS NOT NULL;
    v_rejected := SQL%ROWCOUNT;
    say('rejected_records (whole row)', v_rejected);

    -- 2b. Valid matches whose SECONDARY data is invalid: the match is loaded,
    --     only the statistics / that bookmaker's odds are rejected and logged
    INSERT INTO rejected_records (run_id, source_file, source_line, target_table,
                                  raw_record, reason_code, reason_text)
    SELECT run_id, source_file, source_line, target_table, raw_record, issue,
           etl_util_pkg.reason_text(issue)
    FROM  (SELECT w.run_id, w.source_file, w.source_line, w.raw_record,
                  'MATCH_TEAM_STATS' AS target_table, w.stats_issue AS issue
           FROM   etl_fd_work w WHERE w.final_reason IS NULL AND w.stats_issue IS NOT NULL
           UNION ALL
           SELECT w.run_id, w.source_file, w.source_line, w.raw_record,
                  'MATCH_ODDS', w.odds1_issue
           FROM   etl_fd_work w WHERE w.final_reason IS NULL AND w.odds1_issue IS NOT NULL
           UNION ALL
           SELECT w.run_id, w.source_file, w.source_line, w.raw_record,
                  'MATCH_ODDS', w.odds2_issue
           FROM   etl_fd_work w WHERE w.final_reason IS NULL AND w.odds2_issue IS NOT NULL);
    v_parts := SQL%ROWCOUNT;
    say('rejected_records (statistics/odds part)', v_parts);

    -- 3a. Fixtures loaded earlier as SCHEDULED are now played: complete them
    --     (one UPDATE sets score, result and status together, as
    --     CK_MATCHES_STATUS_SCORE requires; the Phase 6 triggers fire)
    UPDATE matches m
    SET   (season_id, kickoff_time, referee_id, home_goals, away_goals, ht_home_goals, ht_away_goals,
           result, match_status, attendance, source_file, etl_run_id) =
          (SELECT w.season_id, NVL(w.kickoff_time, m.kickoff_time),
                  NVL((SELECT r.referee_id FROM referees r WHERE r.referee_name = w.referee_name), m.referee_id),
                  w.home_goals, w.away_goals, w.ht_home_goals, w.ht_away_goals,
                  w.result, 'PLAYED', w.attendance, w.source_file, p_run_id
           FROM   etl_fd_work w
           WHERE  w.final_reason IS NULL
           AND    w.competition_id = m.competition_id AND w.match_date = m.match_date
           AND    w.home_team_id = m.home_team_id     AND w.away_team_id = m.away_team_id)
    WHERE  m.match_status = 'SCHEDULED'
    AND    EXISTS (SELECT 1 FROM etl_fd_work w
                   WHERE  w.final_reason IS NULL
                   AND    w.competition_id = m.competition_id AND w.match_date = m.match_date
                   AND    w.home_team_id = m.home_team_id     AND w.away_team_id = m.away_team_id);
    v_completed := SQL%ROWCOUNT;
    say('matches (scheduled -> played)', v_completed, 'completed rows');

    -- 3b. All other valid rows -> new MATCHES
    INSERT INTO matches (competition_id, season_id, match_date, kickoff_time,
                         home_team_id, away_team_id, referee_id,
                         home_goals, away_goals, ht_home_goals, ht_away_goals,
                         result, match_status, attendance, source_file, etl_run_id)
    SELECT w.competition_id, w.season_id, w.match_date, w.kickoff_time,
           w.home_team_id, w.away_team_id,
           (SELECT r.referee_id FROM referees r WHERE r.referee_name = w.referee_name),
           w.home_goals, w.away_goals, w.ht_home_goals, w.ht_away_goals,
           w.result, 'PLAYED', w.attendance, w.source_file, p_run_id
    FROM   etl_fd_work w
    WHERE  w.final_reason IS NULL
    AND    NOT EXISTS (SELECT 1 FROM matches m
                       WHERE  m.competition_id = w.competition_id AND m.match_date = w.match_date
                       AND    m.home_team_id = w.home_team_id     AND m.away_team_id = w.away_team_id);
    v_loaded := SQL%ROWCOUNT;
    say('matches', v_loaded);
    v_loaded := v_loaded + v_completed;

    -- 4. Team statistics: one row per side, only when the file has any
    INSERT INTO match_team_stats (match_id, team_id, is_home, shots, shots_on_target,
                                  fouls, corners, yellow_cards, red_cards, expected_goals)
    SELECT m.match_id, x.team_id, x.is_home, x.shots, x.sot, x.fouls, x.corners,
           x.yellows, x.reds, x.xg
    FROM  (SELECT w.competition_id, w.match_date, w.home_team_id, w.away_team_id,
                  w.home_team_id AS team_id, 'Y' AS is_home,
                  w.home_shots AS shots, w.home_sot AS sot, w.home_fouls AS fouls,
                  w.home_corners AS corners, w.home_yellows AS yellows, w.home_reds AS reds,
                  w.home_xg AS xg
           FROM   etl_fd_work w WHERE w.final_reason IS NULL AND w.stats_issue IS NULL
           UNION ALL
           SELECT w.competition_id, w.match_date, w.home_team_id, w.away_team_id,
                  w.away_team_id, 'N',
                  w.away_shots, w.away_sot, w.away_fouls, w.away_corners,
                  w.away_yellows, w.away_reds, w.away_xg
           FROM   etl_fd_work w WHERE w.final_reason IS NULL AND w.stats_issue IS NULL) x
    JOIN   matches m
      ON   m.competition_id = x.competition_id AND m.match_date = x.match_date
     AND   m.home_team_id = x.home_team_id     AND m.away_team_id = x.away_team_id
    WHERE  COALESCE(x.shots, x.sot, x.fouls, x.corners, x.yellows, x.reds, x.xg) IS NOT NULL;
    v_stats := SQL%ROWCOUNT;
    say('match_team_stats', v_stats);

    -- 5. Odds: a bookmaker row only when all three prices are present
    --    (MERGE: a completed fixture already has the prices from its fixtures file)
    MERGE INTO match_odds t
    USING (
    SELECT m.match_id, o.bookmaker, o.h, o.d, o.a
    FROM  (SELECT w.competition_id, w.match_date, w.home_team_id, w.away_team_id,
                  w.odds1_bookmaker AS bookmaker, w.odds1_home AS h, w.odds1_draw AS d, w.odds1_away AS a
           FROM   etl_fd_work w WHERE w.final_reason IS NULL AND w.odds1_issue IS NULL
           UNION ALL
           SELECT w.competition_id, w.match_date, w.home_team_id, w.away_team_id,
                  w.odds2_bookmaker, w.odds2_home, w.odds2_draw, w.odds2_away
           FROM   etl_fd_work w WHERE w.final_reason IS NULL AND w.odds2_issue IS NULL) o
    JOIN   matches m
      ON   m.competition_id = o.competition_id AND m.match_date = o.match_date
     AND   m.home_team_id = o.home_team_id     AND m.away_team_id = o.away_team_id
    WHERE  o.h IS NOT NULL AND o.d IS NOT NULL AND o.a IS NOT NULL) s
    ON    (t.match_id = s.match_id AND t.bookmaker = s.bookmaker)
    WHEN MATCHED THEN UPDATE SET t.home_odds = s.h, t.draw_odds = s.d, t.away_odds = s.a
    WHEN NOT MATCHED THEN INSERT (match_id, bookmaker, home_odds, draw_odds, away_odds)
                          VALUES (s.match_id, s.bookmaker, s.h, s.d, s.a);
    v_odds := SQL%ROWCOUNT;
    say('match_odds', v_odds);

    -- 6. Close the run. Two independent counts must agree:
    --    rows staged in Oracle, and rows the loader registered per file.
    SELECT (SELECT COUNT(*) FROM stg_fd_matches       WHERE run_id = p_run_id)
         + (SELECT COUNT(*) FROM stg_fd_extra_matches WHERE run_id = p_run_id)
    INTO   v_read FROM dual;
    SELECT NVL(SUM(rows_read), 0) INTO v_in_files FROM etl_run_files WHERE run_id = p_run_id;
    IF v_read <> v_in_files OR v_read <> v_work THEN
      RAISE_APPLICATION_ERROR(-20107, 'Row counts disagree: staged ' || v_read
        || ', registered by the loader ' || v_in_files || ', checked ' || v_work || '.');
    END IF;

    UPDATE etl_runs
    SET    status        = 'SUCCESS',
           finished_at   = SYSTIMESTAMP,
           rows_read     = v_read,
           rows_loaded   = v_loaded,
           rows_rejected = v_rejected
    WHERE  run_id = p_run_id;       -- CK_ETL_RUNS_BALANCE checks read = loaded + rejected

    DBMS_OUTPUT.PUT_LINE('Run ' || p_run_id || ' SUCCESS: ' || v_read || ' read = '
                         || v_loaded || ' loaded + ' || v_rejected || ' rejected  ('
                         || v_parts || ' statistics/odds parts of loaded matches rejected; '
                         || v_completed || ' scheduled fixtures completed)');
  END load_fd_matches;

  PROCEDURE void_run(p_run_id IN NUMBER, p_reason IN VARCHAR2) IS
    v_status etl_runs.status%TYPE;
  BEGIN
    SELECT status INTO v_status FROM etl_runs WHERE run_id = p_run_id FOR UPDATE;
    IF v_status <> 'SUCCESS' OR TRIM(p_reason) IS NULL THEN
      RAISE_APPLICATION_ERROR(-20108, 'Only a SUCCESS run can be voided, and a reason is required (run '
                              || p_run_id || ' is ' || v_status || ').');
    END IF;

    DELETE FROM match_odds
    WHERE  match_id IN (SELECT match_id FROM matches WHERE etl_run_id = p_run_id);
    say('voided match_odds', SQL%ROWCOUNT, 'deleted rows');
    DELETE FROM match_team_stats
    WHERE  match_id IN (SELECT match_id FROM matches WHERE etl_run_id = p_run_id);
    say('voided match_team_stats', SQL%ROWCOUNT, 'deleted rows');
    DELETE FROM matches WHERE etl_run_id = p_run_id;
    say('voided matches', SQL%ROWCOUNT, 'deleted rows');
    DELETE FROM rejected_records WHERE run_id = p_run_id;
    say('voided rejected_records', SQL%ROWCOUNT, 'deleted rows');

    UPDATE etl_runs
    SET    status = 'FAILED', rows_loaded = 0, rows_rejected = 0,
           error_message = SUBSTR('VOIDED after SUCCESS: ' || p_reason, 1, 4000)
    WHERE  run_id = p_run_id;
  EXCEPTION
    WHEN NO_DATA_FOUND THEN
      RAISE_APPLICATION_ERROR(-20108, 'Run ' || p_run_id || ' does not exist.');
  END void_run;

  PROCEDURE purge_failed_staging IS
  BEGIN
    DELETE FROM stg_fd_matches       WHERE run_id IN (SELECT run_id FROM etl_runs WHERE status = 'FAILED');
    say('purged stg_fd_matches', SQL%ROWCOUNT, 'deleted rows');
    DELETE FROM stg_fd_extra_matches WHERE run_id IN (SELECT run_id FROM etl_runs WHERE status = 'FAILED');
    say('purged stg_fd_extra_matches', SQL%ROWCOUNT, 'deleted rows');
    DELETE FROM stg_tm_clubs         WHERE run_id IN (SELECT run_id FROM etl_runs WHERE status = 'FAILED');
    DELETE FROM stg_tm_games         WHERE run_id IN (SELECT run_id FROM etl_runs WHERE status = 'FAILED');
    DELETE FROM stg_tm_players       WHERE run_id IN (SELECT run_id FROM etl_runs WHERE status = 'FAILED');
    DELETE FROM stg_tm_appearances   WHERE run_id IN (SELECT run_id FROM etl_runs WHERE status = 'FAILED');
    DELETE FROM stg_tm_lineups       WHERE run_id IN (SELECT run_id FROM etl_runs WHERE status = 'FAILED');
    DELETE FROM stg_tm_events        WHERE run_id IN (SELECT run_id FROM etl_runs WHERE status = 'FAILED');
  END purge_failed_staging;

  -- -------------------------------------------------------------------
  -- Step 3.4c
  -- -------------------------------------------------------------------
  PROCEDURE link_transfermarkt(p_run_id IN NUMBER) IS
    v_comp_id  competitions.competition_id%TYPE;
    v_tm_code  competitions.tm_code%TYPE;
    v_country  competitions.country%TYPE;
    v_bad      NUMBER;
    v_games    NUMBER;
    v_linked   NUMBER;
  BEGIN
    assert_run(p_run_id, 'TRANSFERMARKT');
    SELECT competition_id, tm_code, country INTO v_comp_id, v_tm_code, v_country
    FROM   competitions WHERE tm_code IS NOT NULL;      -- scope A: exactly one (GB1)

    -- 1. Votes: same date + same score => this club is that team
    INSERT INTO etl_tm_club_map (club_id, team_id, votes, runner_up_votes)
    WITH g AS (SELECT * FROM v_tm_games_typed
               WHERE  run_id = p_run_id AND parse_error IS NULL AND competition_code = v_tm_code),
         m AS (SELECT match_date, home_team_id, away_team_id, home_goals, away_goals
               FROM   matches WHERE competition_id = v_comp_id),
         v AS (SELECT club_id, team_id, COUNT(*) AS n FROM (
                 SELECT g.home_club_id AS club_id, m.home_team_id AS team_id
                 FROM   g JOIN m ON m.match_date = g.game_date
                               AND m.home_goals = g.home_goals AND m.away_goals = g.away_goals
                 UNION ALL
                 SELECT g.away_club_id, m.away_team_id
                 FROM   g JOIN m ON m.match_date = g.game_date
                               AND m.home_goals = g.home_goals AND m.away_goals = g.away_goals)
               GROUP BY club_id, team_id),
         r AS (SELECT club_id, team_id, n,
                      ROW_NUMBER() OVER (PARTITION BY club_id ORDER BY n DESC, team_id) AS rn,
                      LEAD(n)      OVER (PARTITION BY club_id ORDER BY n DESC, team_id) AS next_n
               FROM v)
    SELECT club_id, team_id, n, NVL(next_n, 0) FROM r WHERE rn = 1;
    say('Transfermarkt clubs voted on', SQL%ROWCOUNT, 'clubs');

    -- the club's name: from the clubs file, else as written in its games
    UPDATE etl_tm_club_map x
    SET    club_name = COALESCE(
             (SELECT MAX(TRIM(c.club_name)) FROM stg_tm_clubs c
              WHERE  c.run_id = p_run_id AND TO_NUMBER(TRIM(c.club_id) DEFAULT NULL ON CONVERSION ERROR) = x.club_id),
             (SELECT MAX(g.home_club_name) FROM v_tm_games_typed g
              WHERE  g.run_id = p_run_id AND g.home_club_id = x.club_id));

    -- 2. Refuse any doubtful decision
    SELECT COUNT(*) INTO v_bad FROM etl_tm_club_map WHERE votes < 5 * GREATEST(runner_up_votes, 1);
    IF v_bad > 0 THEN
      RAISE_APPLICATION_ERROR(-20111, v_bad || ' Transfermarkt club(s) have no clear winner (votes < 5 x runner-up).');
    END IF;
    SELECT COUNT(*) INTO v_bad FROM (SELECT team_id FROM etl_tm_club_map GROUP BY team_id HAVING COUNT(*) > 1);
    IF v_bad > 0 THEN
      RAISE_APPLICATION_ERROR(-20111, v_bad || ' team(s) claimed by more than one Transfermarkt club.');
    END IF;
    SELECT COUNT(*) INTO v_bad
    FROM   etl_tm_club_map x JOIN teams t ON t.team_id = x.team_id
    WHERE  t.tm_club_id IS NOT NULL AND t.tm_club_id <> x.club_id;
    IF v_bad > 0 THEN
      RAISE_APPLICATION_ERROR(-20111, v_bad || ' team(s) already linked to a DIFFERENT Transfermarkt club.');
    END IF;

    -- 3. Record the decision
    UPDATE teams t
    SET    t.tm_club_id = (SELECT x.club_id FROM etl_tm_club_map x WHERE x.team_id = t.team_id)
    WHERE  t.team_id IN (SELECT team_id FROM etl_tm_club_map)
    AND    t.tm_club_id IS NULL;
    say('teams given their Transfermarkt club id', SQL%ROWCOUNT);

    MERGE INTO team_name_map nm
    USING (SELECT DISTINCT x.team_id, n.source_name
           FROM   etl_tm_club_map x
           JOIN  (SELECT home_club_id AS club_id, home_club_name AS source_name
                  FROM   v_tm_games_typed WHERE run_id = p_run_id
                  UNION
                  SELECT away_club_id, away_club_name
                  FROM   v_tm_games_typed WHERE run_id = p_run_id
                  UNION
                  SELECT TO_NUMBER(TRIM(club_id) DEFAULT NULL ON CONVERSION ERROR), TRIM(club_name)
                  FROM   stg_tm_clubs WHERE run_id = p_run_id) n
             ON  n.club_id = x.club_id
           WHERE  n.source_name IS NOT NULL) src
    ON (nm.source = 'TRANSFERMARKT' AND nm.country = v_country AND nm.source_name = src.source_name)
    WHEN NOT MATCHED THEN
      INSERT (source, country, source_name, team_id)
      VALUES ('TRANSFERMARKT', v_country, src.source_name, src.team_id);
    say('team_name_map (TRANSFERMARKT spellings)', SQL%ROWCOUNT);

    -- 4. Link each game to its match: same date, same teams AND same score
    MERGE INTO matches mt
    USING (SELECT g.game_id, g.game_date, th.team_id AS home_team_id, ta.team_id AS away_team_id,
                  g.home_goals, g.away_goals
           FROM   v_tm_games_typed g
           JOIN   teams th ON th.tm_club_id = g.home_club_id
           JOIN   teams ta ON ta.tm_club_id = g.away_club_id
           WHERE  g.run_id = p_run_id AND g.parse_error IS NULL AND g.competition_code = v_tm_code) src
    ON (mt.competition_id = v_comp_id AND mt.match_date = src.game_date
        AND mt.home_team_id = src.home_team_id AND mt.away_team_id = src.away_team_id
        AND mt.home_goals = src.home_goals AND mt.away_goals = src.away_goals)
    WHEN MATCHED THEN
      UPDATE SET mt.tm_game_id = src.game_id
      WHERE  mt.tm_game_id IS NULL;
    say('matches linked to their Transfermarkt game', SQL%ROWCOUNT);

    SELECT COUNT(*) INTO v_games FROM v_tm_games_typed
    WHERE  run_id = p_run_id AND parse_error IS NULL AND competition_code = v_tm_code;
    SELECT COUNT(*) INTO v_linked FROM matches
    WHERE  tm_game_id IN (SELECT game_id FROM v_tm_games_typed WHERE run_id = p_run_id);
    DBMS_OUTPUT.PUT_LINE('Linked ' || v_linked || ' of ' || v_games || ' Transfermarkt games; '
                         || (v_games - v_linked) || ' not linked.');
  END link_transfermarkt;

  -- -------------------------------------------------------------------
  -- Step 3.4d
  -- -------------------------------------------------------------------
  PROCEDURE load_tm_data(p_run_id IN NUMBER) IS
    v_n         NUMBER;
    v_loaded    NUMBER := 0;
    v_rejected  NUMBER := 0;
    v_parts     NUMBER;
    v_read      NUMBER;
    v_in_files  NUMBER;

    PROCEDURE reject(p_label IN VARCHAR2, p_rows IN NUMBER) IS
    BEGIN
      v_rejected := v_rejected + p_rows;
      say('  rejected ' || p_label, p_rows, 'rows');
    END reject;

    PROCEDURE loaded(p_label IN VARCHAR2, p_rows IN NUMBER) IS
    BEGIN
      v_loaded := v_loaded + p_rows;
      say('  loaded   ' || p_label, p_rows, 'rows');
    END loaded;
  BEGIN
    assert_run(p_run_id, 'TRANSFERMARKT');
    SELECT COUNT(*) INTO v_n FROM matches WHERE tm_game_id IS NOT NULL;
    IF v_n = 0 THEN
      RAISE_APPLICATION_ERROR(-20105, 'No match is linked to Transfermarkt yet: run link_transfermarkt first.');
    END IF;

    -- 1. Clubs: a row is "loaded" when the club is linked to a team
    INSERT INTO rejected_records (run_id, source_file, source_line, target_table, raw_record, reason_code, reason_text)
    SELECT run_id, source_file, source_line, 'TEAMS', raw_record, reject_reason, etl_util_pkg.reason_text(reject_reason)
    FROM   v_tm_clubs_checked WHERE run_id = p_run_id AND reject_reason IS NOT NULL;
    reject('clubs', SQL%ROWCOUNT);
    SELECT COUNT(*) INTO v_n FROM v_tm_clubs_checked WHERE run_id = p_run_id AND reject_reason IS NULL;
    loaded('clubs (linked to a team)', v_n);

    -- 2. Games: a row is "loaded" when it is linked to a match
    INSERT INTO rejected_records (run_id, source_file, source_line, target_table, raw_record, reason_code, reason_text)
    SELECT run_id, source_file, source_line, 'MATCHES', raw_record, reject_reason, etl_util_pkg.reason_text(reject_reason)
    FROM   v_tm_games_checked WHERE run_id = p_run_id AND reject_reason IS NOT NULL;
    reject('games', SQL%ROWCOUNT);
    SELECT COUNT(*) INTO v_n FROM v_tm_games_checked WHERE run_id = p_run_id AND reject_reason IS NULL;
    loaded('games (linked to a match)', v_n);

    -- 3. Players (+ secondary values rejected per part)
    INSERT INTO rejected_records (run_id, source_file, source_line, target_table, raw_record, reason_code, reason_text)
    SELECT run_id, source_file, source_line, 'PLAYERS', raw_record, reject_reason, etl_util_pkg.reason_text(reject_reason)
    FROM   v_tm_players_checked WHERE run_id = p_run_id AND reject_reason IS NOT NULL;
    reject('players', SQL%ROWCOUNT);

    INSERT INTO rejected_records (run_id, source_file, source_line, target_table, raw_record, reason_code, reason_text)
    SELECT run_id, source_file, source_line, 'PLAYERS', raw_record, issue, etl_util_pkg.reason_text(issue)
    FROM  (SELECT p.*, p.dob_issue AS issue FROM v_tm_players_checked p
           WHERE  p.run_id = p_run_id AND p.reject_reason IS NULL AND p.dob_issue IS NOT NULL
           UNION ALL
           SELECT p.*, p.height_issue FROM v_tm_players_checked p
           WHERE  p.run_id = p_run_id AND p.reject_reason IS NULL AND p.height_issue IS NOT NULL
           UNION ALL
           SELECT p.*, p.position_issue FROM v_tm_players_checked p
           WHERE  p.run_id = p_run_id AND p.reject_reason IS NULL AND p.position_issue IS NOT NULL);
    v_parts := SQL%ROWCOUNT;

    INSERT INTO players (tm_player_id, full_name, date_of_birth, position, sub_position,
                         preferred_foot, height_cm, nationality, current_team_id)
    SELECT tm_player_id, full_name, date_of_birth, position, sub_position,
           preferred_foot, height_cm, nationality, current_team_id
    FROM   v_tm_players_checked WHERE run_id = p_run_id AND reject_reason IS NULL;
    loaded('players', SQL%ROWCOUNT);

    -- 4. Appearances (the view now sees the players just loaded)
    INSERT INTO rejected_records (run_id, source_file, source_line, target_table, raw_record, reason_code, reason_text)
    SELECT run_id, source_file, source_line, 'PLAYER_APPEARANCES', raw_record, reject_reason,
           etl_util_pkg.reason_text(reject_reason)
    FROM   v_tm_appearances_checked WHERE run_id = p_run_id AND reject_reason IS NOT NULL;
    reject('appearances', SQL%ROWCOUNT);

    INSERT INTO player_appearances (match_id, player_id, team_id, minutes_played, goals, assists,
                                    yellow_cards, red_cards, tm_appearance_id)
    SELECT match_id, player_id, team_id, minutes_played, NVL(goals, 0), NVL(assists, 0),
           NVL(yellow_cards, 0), NVL(red_cards, 0), tm_appearance_id
    FROM   v_tm_appearances_checked WHERE run_id = p_run_id AND reject_reason IS NULL;
    loaded('appearances', SQL%ROWCOUNT);

    -- 5. Lineups: set started = Y (starting XI) / N (came on)
    INSERT INTO rejected_records (run_id, source_file, source_line, target_table, raw_record, reason_code, reason_text)
    SELECT run_id, source_file, source_line, 'PLAYER_APPEARANCES', raw_record, reject_reason,
           etl_util_pkg.reason_text(reject_reason)
    FROM   v_tm_lineups_checked WHERE run_id = p_run_id AND reject_reason IS NOT NULL;
    reject('lineup rows', SQL%ROWCOUNT);

    MERGE INTO player_appearances pa
    USING (SELECT appearance_id, started FROM v_tm_lineups_checked
           WHERE  run_id = p_run_id AND reject_reason IS NULL) src
    ON (pa.appearance_id = src.appearance_id)
    WHEN MATCHED THEN UPDATE SET pa.started = src.started;
    loaded('lineup rows (started Y/N set)', SQL%ROWCOUNT);

    -- 6. Match events (card text parsed in the view)
    INSERT INTO rejected_records (run_id, source_file, source_line, target_table, raw_record, reason_code, reason_text)
    SELECT run_id, source_file, source_line, 'MATCH_EVENTS', raw_record, reject_reason,
           etl_util_pkg.reason_text(reject_reason)
    FROM   v_tm_events_checked WHERE run_id = p_run_id AND reject_reason IS NOT NULL;
    reject('events', SQL%ROWCOUNT);

    INSERT INTO match_events (match_id, team_id, player_id, player_in_id, event_minute, event_type,
                              description_raw, card_type, card_reason, season_card_number, tm_event_id)
    SELECT match_id, team_id, player_id,
           CASE WHEN event_type = 'SUBSTITUTION' THEN player_in_id END,
           event_minute, event_type, description_raw, card_type, card_reason, season_card_number, tm_event_id
    FROM   v_tm_events_checked WHERE run_id = p_run_id AND reject_reason IS NULL;
    loaded('events', SQL%ROWCOUNT);

    -- 7. Close the run: staged = registered by the loader = loaded + rejected
    SELECT (SELECT COUNT(*) FROM stg_tm_clubs       WHERE run_id = p_run_id)
         + (SELECT COUNT(*) FROM stg_tm_games       WHERE run_id = p_run_id)
         + (SELECT COUNT(*) FROM stg_tm_players     WHERE run_id = p_run_id)
         + (SELECT COUNT(*) FROM stg_tm_appearances WHERE run_id = p_run_id)
         + (SELECT COUNT(*) FROM stg_tm_lineups     WHERE run_id = p_run_id)
         + (SELECT COUNT(*) FROM stg_tm_events      WHERE run_id = p_run_id)
    INTO   v_read FROM dual;
    SELECT NVL(SUM(rows_read), 0) INTO v_in_files FROM etl_run_files WHERE run_id = p_run_id;
    IF v_read <> v_in_files THEN
      RAISE_APPLICATION_ERROR(-20107, 'Row counts disagree: staged ' || v_read
        || ', registered by the loader ' || v_in_files || '.');
    END IF;

    UPDATE etl_runs
    SET    status = 'SUCCESS', finished_at = SYSTIMESTAMP,
           rows_read = v_read, rows_loaded = v_loaded, rows_rejected = v_rejected
    WHERE  run_id = p_run_id;       -- CK_ETL_RUNS_BALANCE: read = loaded + rejected

    DBMS_OUTPUT.PUT_LINE('Run ' || p_run_id || ' SUCCESS: ' || v_read || ' read = '
                         || v_loaded || ' loaded + ' || v_rejected || ' rejected  ('
                         || v_parts || ' player values stored as unknown and logged)');
  END load_tm_data;

END etl_load_pkg;
/

SHOW ERRORS PACKAGE etl_load_pkg
SHOW ERRORS PACKAGE BODY etl_load_pkg
