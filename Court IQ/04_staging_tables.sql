
CREATE TABLE stg_nba_box_scores (
    game_id VARCHAR2(50),
    game_date VARCHAR2(30),
    season_type VARCHAR2(30),
    player_id VARCHAR2(50),
    player VARCHAR2(150),
    team VARCHAR2(20),
    opponent VARCHAR2(20),
    home_away VARCHAR2(20),
    starter VARCHAR2(10),
    did_not_play VARCHAR2(10),
    minutes VARCHAR2(30),
    fgm VARCHAR2(30),
    fga VARCHAR2(30),
    fg3m VARCHAR2(30),
    fg3a VARCHAR2(30),
    ftm VARCHAR2(30),
    fta VARCHAR2(30),
    orb VARCHAR2(30),
    drb VARCHAR2(30),
    trb VARCHAR2(30),
    ast VARCHAR2(30),
    stl VARCHAR2(30),
    blk VARCHAR2(30),
    tov VARCHAR2(30),
    pf VARCHAR2(30),
    plus_minus VARCHAR2(30),
    pts VARCHAR2(30)
);

SELECT table_name
FROM user_tables
ORDER BY table_name;
