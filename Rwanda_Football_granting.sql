GRANT SELECT ON vw_league_standings        TO rpl_analyst_role;
GRANT SELECT ON vw_player_performance      TO rpl_analyst_role;
GRANT SELECT ON vw_discipline_report       TO rpl_analyst_role;
GRANT SELECT ON vw_stadium_revenue         TO rpl_analyst_role;
GRANT SELECT ON vw_club_prediction_metrics TO rpl_analyst_role;
GRANT EXECUTE ON predict_match_outcome     TO rpl_analyst_role;