-- Optional but recommended: execute as FLIGHT_OWNER after DBA creates FLIGHT_INTAKE and FLIGHT_READER.
CREATE OR REPLACE PACKAGE intake_api AUTHID DEFINER AS
 PROCEDURE register_file(p_file_name VARCHAR2,p_message_id VARCHAR2,p_received_at TIMESTAMP);
END;
/
CREATE OR REPLACE PACKAGE BODY intake_api AS
 PROCEDURE register_file(p_file_name VARCHAR2,p_message_id VARCHAR2,p_received_at TIMESTAMP) IS
 BEGIN pkg_feed.register_file(p_file_name,p_message_id,p_received_at); END;
END;
/
GRANT EXECUTE ON intake_api TO flight_intake;
GRANT SELECT ON v_flights_by_date TO flight_reader;
GRANT SELECT ON v_status_summary TO flight_reader;
GRANT SELECT ON v_flights_by_aircraft TO flight_reader;
GRANT SELECT ON v_busiest_routes TO flight_reader;
GRANT SELECT ON v_service_performance TO flight_reader;
GRANT SELECT ON v_flight_details TO flight_reader;
GRANT SELECT ON v_pipeline_health TO flight_reader;
GRANT SELECT ON v_dashboard_settings TO flight_reader;
