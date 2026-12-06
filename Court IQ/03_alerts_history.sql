
CREATE TABLE performance_alerts (
    alert_id NUMBER PRIMARY KEY,
    team_id NUMBER NOT NULL,
    alert_type VARCHAR2(50) NOT NULL,
    alert_message VARCHAR2(300) NOT NULL,
    alert_status VARCHAR2(20) DEFAULT 'OPEN' NOT NULL,
    created_date DATE DEFAULT SYSDATE NOT NULL,

    CONSTRAINT fk_alert_team
        FOREIGN KEY (team_id) REFERENCES teams(team_id),

    CONSTRAINT chk_alert_status
        CHECK (alert_status IN ('OPEN', 'RESOLVED'))
);

CREATE TABLE coaching_decisions (
    decision_id NUMBER PRIMARY KEY,
    plan_id NUMBER NOT NULL,
    user_id NUMBER NOT NULL,
    decision_type VARCHAR2(20) NOT NULL,
    comments VARCHAR2(300),
    decision_date DATE DEFAULT SYSDATE NOT NULL,

    CONSTRAINT fk_decision_plan
        FOREIGN KEY (plan_id) REFERENCES tactical_plans(plan_id),

    CONSTRAINT fk_decision_user
        FOREIGN KEY (user_id) REFERENCES app_users(user_id),

    CONSTRAINT chk_decision_type
        CHECK (decision_type IN ('APPROVED', 'REJECTED'))
);

CREATE TABLE audit_history (
    history_id NUMBER PRIMARY KEY,
    user_id NUMBER,
    table_name VARCHAR2(50) NOT NULL,
    action_type VARCHAR2(20) NOT NULL,
    record_id NUMBER,
    old_value VARCHAR2(500),
    new_value VARCHAR2(500),
    change_date DATE DEFAULT SYSDATE NOT NULL,

    CONSTRAINT fk_history_user
        FOREIGN KEY (user_id) REFERENCES app_users(user_id),

    CONSTRAINT chk_history_action
        CHECK (action_type IN ('INSERT', 'UPDATE', 'DELETE'))
);

SELECT table_name
FROM user_tables
ORDER BY table_name;
