
SET SERVEROUTPUT ON;

-- Trigger 1: Prevent invalid game information

CREATE OR REPLACE TRIGGER trg_game_rules
BEFORE INSERT OR UPDATE ON games
FOR EACH ROW
BEGIN
    IF :NEW.home_team_id = :NEW.away_team_id THEN
        RAISE_APPLICATION_ERROR(
            -20101,
            'A team cannot play against itself.'
        );
    END IF;

    IF :NEW.home_score < 0 OR :NEW.away_score < 0 THEN
        RAISE_APPLICATION_ERROR(
            -20102,
            'Game scores cannot be negative.'
        );
    END IF;

    IF (:NEW.home_score IS NULL AND :NEW.away_score IS NOT NULL)
       OR (:NEW.home_score IS NOT NULL AND :NEW.away_score IS NULL) THEN
        RAISE_APPLICATION_ERROR(
            -20103,
            'Both game scores must be entered together.'
        );
    END IF;
END;
/

-- Trigger 2: Validate player statistics

CREATE OR REPLACE TRIGGER trg_player_stats_rules
BEFORE INSERT OR UPDATE ON player_game_stats
FOR EACH ROW
BEGIN
    IF :NEW.points < 0
       OR :NEW.rebounds < 0
       OR :NEW.assists < 0
       OR :NEW.turnovers < 0
       OR :NEW.minutes_played < 0 THEN
        RAISE_APPLICATION_ERROR(
            -20104,
            'Player statistics cannot be negative.'
        );
    END IF;

    IF :NEW.field_goals_made > :NEW.field_goals_attempted THEN
        RAISE_APPLICATION_ERROR(
            -20105,
            'Made field goals cannot exceed attempts.'
        );
    END IF;

    IF :NEW.threes_made > :NEW.threes_attempted THEN
        RAISE_APPLICATION_ERROR(
            -20106,
            'Made three-pointers cannot exceed attempts.'
        );
    END IF;

    IF :NEW.threes_made > :NEW.field_goals_made THEN
        RAISE_APPLICATION_ERROR(
            -20107,
            'Three-pointers cannot exceed total field goals.'
        );
    END IF;
END;
/

-- Trigger 3: Validate tactical plans

CREATE OR REPLACE TRIGGER trg_tactical_plan_rules
BEFORE INSERT OR UPDATE ON tactical_plans
FOR EACH ROW
BEGIN
    IF TRIM(:NEW.plan_title) IS NULL
       OR TRIM(:NEW.problem_identified) IS NULL
       OR TRIM(:NEW.recommendation) IS NULL THEN
        RAISE_APPLICATION_ERROR(
            -20108,
            'Tactical plan details cannot be empty.'
        );
    END IF;

    IF :NEW.plan_status NOT IN
       ('DRAFT', 'APPROVED', 'COMPLETED') THEN
        RAISE_APPLICATION_ERROR(
            -20109,
            'Invalid tactical plan status.'
        );
    END IF;

    IF UPDATING THEN
        IF :OLD.plan_status = 'COMPLETED'
           AND :NEW.plan_status <> 'COMPLETED' THEN
            RAISE_APPLICATION_ERROR(
                -20110,
                'A completed plan cannot be reopened.'
            );
        END IF;
    END IF;
END;
/

-- Trigger 4: Validate performance alerts

CREATE OR REPLACE TRIGGER trg_performance_alert_rules
BEFORE INSERT OR UPDATE ON performance_alerts
FOR EACH ROW
BEGIN
    IF TRIM(:NEW.alert_type) IS NULL
       OR TRIM(:NEW.alert_message) IS NULL THEN
        RAISE_APPLICATION_ERROR(
            -20111,
            'Alert type and message are required.'
        );
    END IF;
END;
/

-- Prepare IDs for audit history

DECLARE
    v_next_id NUMBER;
BEGIN
    SELECT NVL(MAX(history_id), 0) + 1
    INTO v_next_id
    FROM audit_history;

    BEGIN
        EXECUTE IMMEDIATE
            'CREATE SEQUENCE courtiq_history_seq START WITH '
            || v_next_id
            || ' INCREMENT BY 1';
    EXCEPTION
        WHEN OTHERS THEN
            IF SQLCODE <> -955 THEN
                RAISE;
            END IF;
    END;
END;
/

-- Trigger 5: Record account status changes

CREATE OR REPLACE TRIGGER trg_user_status_audit
AFTER UPDATE OF account_status ON app_users
FOR EACH ROW
BEGIN
    IF :OLD.account_status <> :NEW.account_status THEN
        INSERT INTO audit_history (
            history_id,
            user_id,
            table_name,
            action_type,
            record_id,
            old_value,
            new_value,
            change_date
        )
        VALUES (
            courtiq_history_seq.NEXTVAL,
            :NEW.user_id,
            'APP_USERS',
            'UPDATE',
            :NEW.user_id,
            :OLD.account_status,
            :NEW.account_status,
            SYSDATE
        );
    END IF;
END;
/

-- Trigger 6: Record tactical plan status changes

CREATE OR REPLACE TRIGGER trg_plan_status_audit
AFTER UPDATE OF plan_status ON tactical_plans
FOR EACH ROW
BEGIN
    IF :OLD.plan_status <> :NEW.plan_status THEN
        INSERT INTO audit_history (
            history_id,
            user_id,
            table_name,
            action_type,
            record_id,
            old_value,
            new_value,
            change_date
        )
        VALUES (
            courtiq_history_seq.NEXTVAL,
            :NEW.coach_id,
            'TACTICAL_PLANS',
            'UPDATE',
            :NEW.plan_id,
            :OLD.plan_status,
            :NEW.plan_status,
            SYSDATE
        );
    END IF;
END;
/

-- Verify the six triggers

SELECT trigger_name, status
FROM user_triggers
WHERE trigger_name IN (
    'TRG_GAME_RULES',
    'TRG_PLAYER_STATS_RULES',
    'TRG_TACTICAL_PLAN_RULES',
    'TRG_PERFORMANCE_ALERT_RULES',
    'TRG_USER_STATUS_AUDIT',
    'TRG_PLAN_STATUS_AUDIT'
)
ORDER BY trigger_name;
