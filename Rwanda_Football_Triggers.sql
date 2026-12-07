-- Trigger 1: Suspended Player Match Guard
CREATE OR REPLACE TRIGGER trg_suspended_player_guard
BEFORE INSERT ON match_events
FOR EACH ROW
DECLARE
    v_status player.status%TYPE;
BEGIN
    SELECT status INTO v_status
    FROM player
    WHERE player_id = :NEW.player_id;

    IF v_status = 'SUSPENDED' THEN
        RAISE_APPLICATION_ERROR(-20001, 'RULE VIOLATION: Cannot record match event. Player ID ' || :NEW.player_id || ' is currently SUSPENDED.');
    END IF;
END;
/

-- Trigger 2: Red-Card & 3-Yellow Auto-Suspension
CREATE OR REPLACE TRIGGER trg_auto_suspension
FOR INSERT ON match_events
COMPOUND TRIGGER

    TYPE t_player_ids IS TABLE OF NUMBER INDEX BY PLS_INTEGER;
    v_players_to_check t_player_ids;
    v_idx PLS_INTEGER := 0;

    AFTER EACH ROW IS
    BEGIN
        IF :NEW.event_type IN ('RED_CARD', 'YELLOW') THEN
            v_idx := v_idx + 1;
            v_players_to_check(v_idx) := :NEW.player_id;
        END IF;
    END AFTER EACH ROW;

    AFTER STATEMENT IS
        v_yellow_count NUMBER;
        v_red_count    NUMBER;
    BEGIN
        FOR i IN 1 .. v_players_to_check.COUNT LOOP
            SELECT COUNT(*) INTO v_red_count
            FROM match_events
            WHERE player_id = v_players_to_check(i)
              AND event_type = 'RED_CARD';

            SELECT COUNT(*) INTO v_yellow_count
            FROM match_events
            WHERE player_id = v_players_to_check(i)
              AND event_type = 'YELLOW';

            IF v_red_count >= 1 OR (MOD(v_yellow_count, 3) = 0 AND v_yellow_count > 0) THEN
                UPDATE player
                SET status = 'SUSPENDED'
                WHERE player_id = v_players_to_check(i);
            END IF;
        END LOOP;
    END AFTER STATEMENT;

END trg_auto_suspension;
/

-- Trigger 3: Stadium Ticket Capacity Lock
CREATE OR REPLACE TRIGGER trg_stadium_capacity_lock
BEFORE INSERT ON ticket_sales
FOR EACH ROW
DECLARE
    v_max_capacity stadium.max_capacity%TYPE;
    v_sold_count   NUMBER;
BEGIN
    SELECT s.max_capacity INTO v_max_capacity
    FROM matches m
    JOIN stadium s ON m.stadium_id = s.stadium_id
    WHERE m.match_id = :NEW.match_id;

    SELECT COUNT(*) INTO v_sold_count
    FROM ticket_sales
    WHERE match_id = :NEW.match_id;

    IF v_sold_count >= v_max_capacity THEN
        RAISE_APPLICATION_ERROR(-20002, 'CAPACITY REACHED: Stadium is sold out (' || v_max_capacity || ' tickets max).');
    END IF;
END;
/

-- Trigger 4: Automatic League Points Update
CREATE OR REPLACE TRIGGER trg_auto_league_points
AFTER UPDATE OF status ON matches
FOR EACH ROW
WHEN (OLD.status != 'COMPLETED' AND NEW.status = 'COMPLETED')
BEGIN
    IF :NEW.home_goals > :NEW.away_goals THEN
        UPDATE clubs SET league_points = league_points + 3 WHERE club_id = :NEW.home_club_id;
    ELSIF :NEW.away_goals > :NEW.home_goals THEN
        UPDATE clubs SET league_points = league_points + 3 WHERE club_id = :NEW.away_club_id;
    ELSE
        UPDATE clubs SET league_points = league_points + 1 WHERE club_id IN (:NEW.home_club_id, :NEW.away_club_id);
    END IF;
END;
/