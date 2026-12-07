-- ==========================================================
-- project: road guard - road-collision hotspot monitor
-- file: 02_package_spec.sql
-- description: specification (header) for the main pl/sql package
-- ==========================================================

create or replace package pkg_road_guard as

    -- custom exceptions
    -- rule 1 & 7: raised when a user is inactive or lacks permission
    e_inactive_user exception;
    e_unauthorized exception;
    
    -- rule 2: raised when severity is not 1, 2, or 3
    e_invalid_severity exception;
    
    -- rule 3: raised when lat/long is outside great britain
    e_invalid_coordinates exception;
    
    -- rule 4: raised when a duplicate collision is found
    e_duplicate_collision exception;

    -- procedure: check user role and status
    -- used in all actions to ensure the user is active and has the right role
    procedure check_user_access(
        p_user_id in number,
        p_required_role in varchar2
    );

    -- procedure: load and clean data
    -- uses bulk collect and forall to move data from staging to collision tables
    procedure clean_and_load_collisions(
        p_user_id in number
    );

    -- procedure: create a safety intervention
    -- rule 6: only road safety officer can create, only for hotspots
    procedure create_intervention(
        p_user_id in number,
        p_hotspot_id in number,
        p_intervention_type in varchar2,
        p_description in varchar2
    );

    -- function: get total casualties by police force
    -- answers question 1 (using a cursor and bulk collect)
    function get_force_casualties(
        p_user_id in number
    ) return sys_refcursor;

    -- function: identify hotspot grid cells
    -- rule 5: uses lat/long to group into 500m grid cells
    function get_hotspots(
        p_user_id in number
    ) return sys_refcursor;

end pkg_road_guard;
/