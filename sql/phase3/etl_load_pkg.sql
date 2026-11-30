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

  PROCEDURE say(p_label IN VARCHAR2, p_rows IN NUMBER) IS
  BEGIN
    DBMS_OUTPUT.PUT_LINE(RPAD(p_label, 45, '.') || LPAD(p_rows, 8) || ' new rows');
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

END etl_load_pkg;
/

SHOW ERRORS PACKAGE etl_load_pkg
SHOW ERRORS PACKAGE BODY etl_load_pkg
