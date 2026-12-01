-- =====================================================================
-- Tactical Intelligence System
-- TIS_DISCIPLINE_PKG source (re-runnable: CREATE OR REPLACE)
-- Included by sql/phase6/01_create_discipline_triggers.sql and
-- sql/phase6/02_apply_card_rules_history.sql. Rule details: see script 01.
-- =====================================================================

-- =====================================================================
CREATE OR REPLACE PACKAGE tis_discipline_pkg AUTHID DEFINER AS

  -- Rule 4 for one appearance (idempotent: never creates the same ban twice).
  -- p_create_alert = FALSE when replaying HISTORY: a ban served years ago
  -- must not raise a current warning for coaches.
  PROCEDURE apply_card_rules(p_appearance_id IN NUMBER, p_create_alert IN BOOLEAN DEFAULT TRUE);

  -- Recompute matches_served of every ACTIVE suspension (idempotent)
  PROCEDURE serve_active_suspensions;

END tis_discipline_pkg;
/

CREATE OR REPLACE PACKAGE BODY tis_discipline_pkg AS

  FUNCTION rule(p_code IN VARCHAR2) RETURN NUMBER IS
    v NUMBER;
  BEGIN
    SELECT rule_value INTO v FROM business_rules WHERE rule_code = p_code;
    RETURN v;
  END rule;

  -- one ban + its SUSPENSION alert (skipped if this appearance already caused it)
  PROCEDURE add_suspension(p_player_id IN NUMBER, p_appearance_id IN NUMBER, p_season_id IN NUMBER,
                           p_team_id IN NUMBER, p_match_id IN NUMBER,
                           p_reason IN VARCHAR2, p_banned IN NUMBER, p_message IN VARCHAR2,
                           p_create_alert IN BOOLEAN) IS
    v_exists NUMBER;
    v_open   NUMBER;
  BEGIN
    SELECT COUNT(*) INTO v_exists FROM suspensions
    WHERE  appearance_id = p_appearance_id AND reason = p_reason;
    IF v_exists > 0 THEN
      RETURN;
    END IF;
    INSERT INTO suspensions (player_id, appearance_id, season_id, reason, matches_banned)
    VALUES (p_player_id, p_appearance_id, p_season_id, p_reason, p_banned);

    IF NOT p_create_alert THEN
      RETURN;
    END IF;
    SELECT COUNT(*) INTO v_open FROM alerts
    WHERE  alert_type = 'SUSPENSION' AND player_id = p_player_id AND status = 'OPEN';
    IF v_open = 0 THEN                         -- one open SUSPENSION alert per player
      INSERT INTO alerts (alert_type, severity, team_id, player_id, match_id, message)
      VALUES ('SUSPENSION', 'WARNING', p_team_id, p_player_id, p_match_id, SUBSTR(p_message, 1, 500));
    END IF;
  END add_suspension;

  PROCEDURE apply_card_rules(p_appearance_id IN NUMBER, p_create_alert IN BOOLEAN DEFAULT TRUE) IS
    v_player    player_appearances.player_id%TYPE;
    v_team      player_appearances.team_id%TYPE;
    v_match     player_appearances.match_id%TYPE;
    v_yellow    player_appearances.yellow_cards%TYPE;
    v_red       player_appearances.red_cards%TYPE;
    v_date      matches.match_date%TYPE;
    v_season    matches.season_id%TYPE;
    v_name      players.full_name%TYPE;
    v_limit     NUMBER := rule('YELLOW_CARD_LIMIT');
    v_red_limit NUMBER := rule('RED_CARD_LIMIT');
    v_before    NUMBER;
    v_after     NUMBER;
  BEGIN
    SELECT a.player_id, a.team_id, a.match_id, a.yellow_cards, a.red_cards, m.match_date, m.season_id, p.full_name
    INTO   v_player, v_team, v_match, v_yellow, v_red, v_date, v_season, v_name
    FROM   player_appearances a
    JOIN   matches m ON m.match_id = a.match_id
    JOIN   players p ON p.player_id = a.player_id
    WHERE  a.appearance_id = p_appearance_id;

    -- sent off: a red card, or two yellows in the same match
    IF v_red >= v_red_limit OR v_yellow >= 2 THEN
      add_suspension(v_player, p_appearance_id, v_season, v_team, v_match, 'RED_CARD', rule('RED_BAN_MATCHES'),
        v_name || ' was sent off on ' || TO_CHAR(v_date, 'DD Mon YYYY')
        || CASE WHEN v_red >= v_red_limit THEN ' (red card)' ELSE ' (second yellow card)' END
        || ': suspended for ' || rule('RED_BAN_MATCHES') || ' match(es).', p_create_alert);
    END IF;

    -- yellow accumulation in the season (a 2-yellow sending-off does not count)
    IF v_yellow = 1 THEN
      SELECT NVL(SUM(CASE WHEN a.yellow_cards = 1 THEN 1 ELSE 0 END), 0)
      INTO   v_before
      FROM   player_appearances a JOIN matches m ON m.match_id = a.match_id
      WHERE  a.player_id = v_player AND m.season_id = v_season
      AND   (m.match_date < v_date OR (m.match_date = v_date AND a.appearance_id < p_appearance_id));
      v_after := v_before + 1;
      IF TRUNC(v_after / v_limit) > TRUNC(v_before / v_limit) THEN
        add_suspension(v_player, p_appearance_id, v_season, v_team, v_match, 'YELLOW_LIMIT', rule('YELLOW_BAN_MATCHES'),
          v_name || ' reached ' || v_after || ' yellow cards this season on ' || TO_CHAR(v_date, 'DD Mon YYYY')
          || ' (limit ' || v_limit || '): suspended for ' || rule('YELLOW_BAN_MATCHES') || ' match(es).', p_create_alert);
      END IF;
    END IF;

    tis_squad_pkg.refresh_player_status(v_player);
  END apply_card_rules;

  PROCEDURE serve_active_suspensions IS
  BEGIN
    -- served = PLAYED matches of the player's team (at the time of the card)
    --          after the match that caused the ban, capped at the ban length
    FOR s IN (SELECT s.suspension_id, s.player_id, s.matches_banned,
                     LEAST(s.matches_banned,
                           (SELECT COUNT(*) FROM matches m2
                            WHERE  m2.match_status = 'PLAYED'
                            AND    a.team_id IN (m2.home_team_id, m2.away_team_id)
                            AND    m2.match_date > m.match_date)) AS served
              FROM   suspensions s
              JOIN   player_appearances a ON a.appearance_id = s.appearance_id
              JOIN   matches m            ON m.match_id = a.match_id
              WHERE  s.status = 'ACTIVE') LOOP
      UPDATE suspensions
      SET    matches_served = s.served,
             status = CASE WHEN s.served = s.matches_banned THEN 'SERVED' ELSE 'ACTIVE' END
      WHERE  suspension_id = s.suspension_id;
      IF s.served = s.matches_banned THEN
        tis_squad_pkg.refresh_player_status(s.player_id);
      END IF;
    END LOOP;
  END serve_active_suspensions;

END tis_discipline_pkg;
/

SHOW ERRORS PACKAGE tis_discipline_pkg
SHOW ERRORS PACKAGE BODY tis_discipline_pkg

