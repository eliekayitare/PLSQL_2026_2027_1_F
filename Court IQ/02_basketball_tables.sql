
CREATE TABLE games (
    game_id NUMBER PRIMARY KEY,
    game_date DATE NOT NULL,
    season VARCHAR2(10) NOT NULL,
    home_team_id NUMBER NOT NULL,
    away_team_id NUMBER NOT NULL,
    home_score NUMBER,
    away_score NUMBER,

    CONSTRAINT fk_game_home
        FOREIGN KEY (home_team_id) REFERENCES teams(team_id),

    CONSTRAINT fk_game_away
        FOREIGN KEY (away_team_id) REFERENCES teams(team_id),

    CONSTRAINT chk_different_teams
        CHECK (home_team_id <> away_team_id),

    CONSTRAINT chk_game_scores
        CHECK (
            (home_score IS NULL AND away_score IS NULL)
            OR
            (home_score >= 0 AND away_score >= 0)
        )
);

CREATE TABLE team_rosters (
    roster_id NUMBER PRIMARY KEY,
    team_id NUMBER NOT NULL,
    player_id NUMBER NOT NULL,
    season VARCHAR2(10) NOT NULL,
    roster_status VARCHAR2(20) DEFAULT 'ACTIVE' NOT NULL,

    CONSTRAINT fk_roster_team
        FOREIGN KEY (team_id) REFERENCES teams(team_id),

    CONSTRAINT fk_roster_player
        FOREIGN KEY (player_id) REFERENCES players(player_id),

    CONSTRAINT uq_roster
        UNIQUE (team_id, player_id, season),

    CONSTRAINT chk_roster_status
        CHECK (roster_status IN ('ACTIVE', 'INACTIVE'))
);

CREATE TABLE player_game_stats (
    stat_id NUMBER PRIMARY KEY,
    game_id NUMBER NOT NULL,
    player_id NUMBER NOT NULL,
    team_id NUMBER NOT NULL,
    minutes_played NUMBER(5,2) DEFAULT 0 NOT NULL,
    points NUMBER DEFAULT 0 NOT NULL,
    rebounds NUMBER DEFAULT 0 NOT NULL,
    assists NUMBER DEFAULT 0 NOT NULL,
    turnovers NUMBER DEFAULT 0 NOT NULL,
    field_goals_made NUMBER DEFAULT 0 NOT NULL,
    field_goals_attempted NUMBER DEFAULT 0 NOT NULL,
    threes_made NUMBER DEFAULT 0 NOT NULL,
    threes_attempted NUMBER DEFAULT 0 NOT NULL,

    CONSTRAINT fk_stat_game
        FOREIGN KEY (game_id) REFERENCES games(game_id),

    CONSTRAINT fk_stat_player
        FOREIGN KEY (player_id) REFERENCES players(player_id),

    CONSTRAINT fk_stat_team
        FOREIGN KEY (team_id) REFERENCES teams(team_id),

    CONSTRAINT uq_player_game
        UNIQUE (game_id, player_id),

    CONSTRAINT chk_positive_stats
        CHECK (
            minutes_played >= 0 AND
            points >= 0 AND
            rebounds >= 0 AND
            assists >= 0 AND
            turnovers >= 0 AND
            field_goals_made >= 0 AND
            field_goals_attempted >= 0 AND
            threes_made >= 0 AND
            threes_attempted >= 0
        ),

    CONSTRAINT chk_shooting_stats
        CHECK (
            field_goals_made <= field_goals_attempted AND
            threes_made <= threes_attempted AND
            threes_made <= field_goals_made AND
            threes_attempted <= field_goals_attempted
        )
);

CREATE TABLE tactical_plans (
    plan_id NUMBER PRIMARY KEY,
    team_id NUMBER NOT NULL,
    coach_id NUMBER NOT NULL,
    plan_title VARCHAR2(100) NOT NULL,
    problem_identified VARCHAR2(300),
    recommendation VARCHAR2(500),
    plan_status VARCHAR2(20) DEFAULT 'DRAFT' NOT NULL,
    created_date DATE DEFAULT SYSDATE NOT NULL,

    CONSTRAINT fk_plan_team
        FOREIGN KEY (team_id) REFERENCES teams(team_id),

    CONSTRAINT fk_plan_coach
        FOREIGN KEY (coach_id) REFERENCES app_users(user_id),

    CONSTRAINT chk_plan_status
        CHECK (plan_status IN ('DRAFT', 'APPROVED', 'COMPLETED'))
);

COMMIT;

SELECT table_name
FROM user_tables
ORDER BY table_name;
