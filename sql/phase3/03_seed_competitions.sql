-- =====================================================================
-- Tactical Intelligence System
-- Phase 3 / Task 3.4a (part 1) : Seed the 40 competitions in the data
--
--   22 main divisions  : fd_code = football-data.co.uk division code (E0 ...)
--   18 extra leagues   : fd_code = country file code (ARG ...); the name is
--                        EXACTLY the "League" text in the source file, which
--                        is how staged rows are matched to a competition.
--                        Two files hold a second competition (a league cup
--                        in Argentina, play-off matches in Switzerland), which
--                        get their own code (ARG_CUP, SWZ2).
--
-- tm_code (Transfermarkt) is set only for the Premier League: scope A.
-- tier = division level in its country (NULL for the cup).
--
-- Reference data describing the source files - no match data is created.
--
-- Run AS TACTICAL_ADMIN, from the project folder:
--     SQL> @sql/phase3/03_seed_competitions.sql
-- =====================================================================

WHENEVER SQLERROR EXIT SQL.SQLCODE ROLLBACK
SET ECHO ON
SET DEFINE OFF
SET SERVEROUTPUT ON
SET LINESIZE 200 PAGESIZE 100 TRIMSPOOL ON
COLUMN fd_code          FORMAT A8
COLUMN tm_code          FORMAT A7
COLUMN competition_name FORMAT A30
COLUMN country          FORMAT A12

SPOOL docs/evidence/phase3/phase3_step04a1_seed_competitions.txt

BEGIN
  IF SYS_CONTEXT('USERENV', 'CON_NAME') <> 'TACTICAL_INTELLIGENCE_SYSTEM'
     OR SYS_CONTEXT('USERENV', 'SESSION_USER') <> 'TACTICAL_ADMIN' THEN
    RAISE_APPLICATION_ERROR(-20900,
      'Run this as TACTICAL_ADMIN connected to TACTICAL_INTELLIGENCE_SYSTEM.');
  END IF;
END;
/

DECLARE
  PROCEDURE add(p_fd VARCHAR2, p_tm VARCHAR2, p_name VARCHAR2, p_country VARCHAR2, p_tier NUMBER) IS
  BEGIN
    INSERT INTO competitions (fd_code, tm_code, competition_name, country, tier)
    VALUES (p_fd, p_tm, p_name, p_country, p_tier);
  END;
BEGIN
  -- main divisions (football-data.co.uk mmz4281/<season>/<code>.csv)
  add('E0',  'GB1', 'Premier League',      'England',     1);
  add('E1',  NULL,  'Championship',        'England',     2);
  add('E2',  NULL,  'League One',          'England',     3);
  add('E3',  NULL,  'League Two',          'England',     4);
  add('EC',  NULL,  'National League',     'England',     5);
  add('SC0', NULL,  'Premiership',         'Scotland',    1);
  add('SC1', NULL,  'Championship',        'Scotland',    2);
  add('SC2', NULL,  'League One',          'Scotland',    3);
  add('SC3', NULL,  'League Two',          'Scotland',    4);
  add('D1',  NULL,  'Bundesliga',          'Germany',     1);
  add('D2',  NULL,  '2. Bundesliga',       'Germany',     2);
  add('I1',  NULL,  'Serie A',             'Italy',       1);
  add('I2',  NULL,  'Serie B',             'Italy',       2);
  add('SP1', NULL,  'La Liga',             'Spain',       1);
  add('SP2', NULL,  'Segunda Division',    'Spain',       2);
  add('F1',  NULL,  'Ligue 1',             'France',      1);
  add('F2',  NULL,  'Ligue 2',             'France',      2);
  add('N1',  NULL,  'Eredivisie',          'Netherlands', 1);
  add('B1',  NULL,  'Pro League',          'Belgium',     1);
  add('P1',  NULL,  'Primeira Liga',       'Portugal',    1);
  add('T1',  NULL,  'Super Lig',           'Turkey',      1);
  add('G1',  NULL,  'Super League',        'Greece',      1);
  -- extra leagues (football-data.co.uk new/<code>.csv); names = source "League" text
  add('ARG',     NULL, 'Liga Profesional',            'Argentina',   1);
  add('ARG_CUP', NULL, 'Copa De La Liga Profesional', 'Argentina',   NULL);
  add('AUT',     NULL, 'Bundesliga',                  'Austria',     1);
  add('BRA',     NULL, 'Serie A',                     'Brazil',      1);
  add('CHN',     NULL, 'Super League',                'China',       1);
  add('DNK',     NULL, 'Superliga',                   'Denmark',     1);
  add('FIN',     NULL, 'Veikkausliiga',               'Finland',     1);
  add('IRL',     NULL, 'Premier Division',            'Ireland',     1);
  add('JPN',     NULL, 'J1 League',                   'Japan',       1);
  add('MEX',     NULL, 'Liga MX',                     'Mexico',      1);
  add('NOR',     NULL, 'Eliteserien',                 'Norway',      1);
  add('POL',     NULL, 'Ekstraklasa',                 'Poland',      1);
  add('ROU',     NULL, 'Superliga',                   'Romania',     1);
  add('RUS',     NULL, 'Premier League',              'Russia',      1);
  add('SWE',     NULL, 'Allsvenskan',                 'Sweden',      1);
  add('SWZ',     NULL, 'Super League',                'Switzerland', 1);
  add('SWZ2',    NULL, 'Challenge League',            'Switzerland', 2);
  add('USA',     NULL, 'MLS',                         'USA',         1);
END;
/
COMMIT;

SELECT fd_code, tm_code, competition_name, country, tier
FROM   competitions
ORDER  BY country, tier NULLS LAST, fd_code;

SELECT COUNT(*) AS competitions, COUNT(tm_code) AS with_transfermarkt_code FROM competitions;

SPOOL OFF
