
CREATE TABLE roles (
    role_id NUMBER PRIMARY KEY,
    role_name VARCHAR2(50) NOT NULL UNIQUE
);

CREATE TABLE app_users (
    user_id NUMBER PRIMARY KEY,
    username VARCHAR2(50) NOT NULL UNIQUE,
    role_id NUMBER NOT NULL,
    account_status VARCHAR2(20) DEFAULT 'ACTIVE' NOT NULL,
    CONSTRAINT fk_user_role FOREIGN KEY (role_id)
        REFERENCES roles(role_id),
    CONSTRAINT chk_user_status CHECK (
        account_status IN ('ACTIVE', 'INACTIVE')
    )
);

CREATE TABLE teams (
    team_id NUMBER PRIMARY KEY,
    team_name VARCHAR2(100) NOT NULL UNIQUE,
    abbreviation VARCHAR2(10) NOT NULL UNIQUE
);

CREATE TABLE players (
    player_id NUMBER PRIMARY KEY,
    player_name VARCHAR2(100) NOT NULL
);

INSERT INTO roles VALUES (1, 'Administrator');
INSERT INTO roles VALUES (2, 'Coach');
INSERT INTO roles VALUES (3, 'Team Analyst');

INSERT INTO app_users VALUES (1, 'admin', 1, 'ACTIVE');
INSERT INTO app_users VALUES (2, 'coach1', 2, 'ACTIVE');
INSERT INTO app_users VALUES (3, 'analyst1', 3, 'ACTIVE');

INSERT INTO teams VALUES (1, 'Los Angeles Lakers', 'LAL');
INSERT INTO teams VALUES (2, 'Boston Celtics', 'BOS');
INSERT INTO teams VALUES (3, 'Golden State Warriors', 'GSW');

INSERT INTO players VALUES (1, 'LeBron James');
INSERT INTO players VALUES (2, 'Stephen Curry');
INSERT INTO players VALUES (3, 'Jayson Tatum');

COMMIT;

SELECT * FROM roles;
SELECT * FROM app_users;
SELECT * FROM teams;
SELECT * FROM players;
