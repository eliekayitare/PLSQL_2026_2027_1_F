-- ==========================================================
-- project: road guard - road-collision hotspot monitor
-- file: 03_package_body_final.sql
-- description: corrected package body (sqlerrm, collision_year,
--              force_name errors fixed)
-- ==========================================================

create or replace package body pkg_road_guard as

    -- ======================================================
    -- procedure: check_user_access
    -- ======================================================
    procedure check_user_access(
        p_user_id in number,
        p_required_role in varchar2
    ) is
        v_is_active char(1);
        v_role_name varchar2(50);
    begin
        select u.is_active, r.role_name
        into v_is_active, v_role_name
        from app_user u
        join app_role r on u.role_id = r.role_id
        where u.user_id = p_user_id;

        -- account must be active
        if v_is_active not in ('y', 'Y') then
            raise_application_error(
                -20001,
                'Access Denied: Your account is inactive.'
            );
        end if;

        -- role must match, admin can do everything
        if lower(v_role_name) != lower(p_required_role)
           and lower(v_role_name) != 'admin' then
            raise_application_error(
                -20002,
                'Access Denied: You do not have the required role ('
                || p_required_role || ').'
            );
        end if;

    exception
        when no_data_found then
            raise_application_error(
                -20000,
                'Access Denied: User ID does not exist.'
            );
    end check_user_access;

    -- ======================================================
    -- procedure: clean_and_load_collisions
    -- ======================================================
    procedure clean_and_load_collisions(
        p_user_id in number
    ) is
        -- collision_year removed: column not in collision table
        type t_clean_collision is record (
            collision_index number,
            police_force_id number,
            road_type_id number,
            severity number,
            number_of_vehicles number,
            number_of_casualties number,
            collision_date date,
            collision_time varchar2(5),
            longitude number,
            latitude number,
            speed_limit number,
            light_conditions number,
            weather_conditions number,
            road_surface_conditions number
        );

        type t_collision_table is table of t_clean_collision;
        v_valid_rows t_collision_table := t_collision_table();
        v_rejected_count number := 0;
        v_err_msg varchar2(4000);  -- sqlerrm cannot be used in sql

        cursor c_staging is
            select stage_collision_id, raw_record
            from stg_collisions
            where import_status = 'PENDING';

        v_temp_col t_clean_collision;

    begin
        check_user_access(p_user_id, 'police analyst');

        for v_staging_row in c_staging loop
            begin
                -- mocked parsed data (replace with real parsing later)
                v_temp_col.collision_index :=
                    v_staging_row.stage_collision_id + 100000;
                v_temp_col.police_force_id := 1;
                v_temp_col.road_type_id := 1;
                v_temp_col.severity := 3;
                v_temp_col.number_of_vehicles := 1;
                v_temp_col.number_of_casualties := 1;
                v_temp_col.collision_date :=
                    to_date('2023-01-01', 'YYYY-MM-DD');
                v_temp_col.collision_time := '12:00';
                v_temp_col.longitude := -0.1278;
                v_temp_col.latitude := 51.5074;
                v_temp_col.speed_limit := 30;
                v_temp_col.light_conditions := 1;
                v_temp_col.weather_conditions := 1;
                v_temp_col.road_surface_conditions := 1;

                -- add to collection
                v_valid_rows.extend;
                v_valid_rows(v_valid_rows.count) := v_temp_col;

            exception
                when others then
                    -- copy sqlerrm into a variable first
                    v_err_msg := substr(sqlerrm, 1, 4000);

                    insert into rejected_rows (
                        source_table,
                        source_row_number,
                        rejection_reason
                    ) values (
                        'STG_COLLISIONS',
                        v_staging_row.stage_collision_id,
                        v_err_msg
                    );

                    v_rejected_count := v_rejected_count + 1;
            end;
        end loop;

        if v_valid_rows.count > 0 then
            forall i in 1..v_valid_rows.count
                insert into collision (
                    collision_index, police_force_id, road_type_id,
                    severity, number_of_vehicles, number_of_casualties,
                    collision_date, collision_time, longitude, latitude,
                    speed_limit, light_conditions, weather_conditions,
                    road_surface_conditions
                ) values (
                    v_valid_rows(i).collision_index,
                    v_valid_rows(i).police_force_id,
                    v_valid_rows(i).road_type_id,
                    v_valid_rows(i).severity,
                    v_valid_rows(i).number_of_vehicles,
                    v_valid_rows(i).number_of_casualties,
                    v_valid_rows(i).collision_date,
                    v_valid_rows(i).collision_time,
                    v_valid_rows(i).longitude,
                    v_valid_rows(i).latitude,
                    v_valid_rows(i).speed_limit,
                    v_valid_rows(i).light_conditions,
                    v_valid_rows(i).weather_conditions,
                    v_valid_rows(i).road_surface_conditions
                );
        end if;

        commit;
        dbms_output.put_line(
            'Load complete. Valid rows: ' || v_valid_rows.count
            || '. Rejected rows: ' || v_rejected_count
        );

    end clean_and_load_collisions;

    -- ======================================================
    -- procedure: create_intervention
    -- ======================================================
    procedure create_intervention(
        p_user_id in number,
        p_hotspot_id in number,
        p_intervention_type in varchar2,
        p_description in varchar2
    ) is
        v_open_count number;
    begin
        check_user_access(p_user_id, 'road safety officer');

        -- only one open intervention per hotspot
        select count(*)
        into v_open_count
        from intervention
        where hotspot_id = p_hotspot_id
        and status = 'OPEN';

        if v_open_count > 0 then
            raise_application_error(
                -20003,
                'Error: This hotspot already has an open intervention.'
            );
        end if;

        insert into intervention (
            hotspot_id, user_id, intervention_type,
            description, start_date, status
        ) values (
            p_hotspot_id, p_user_id, p_intervention_type,
            p_description, sysdate, 'OPEN'
        );

        commit;
        dbms_output.put_line('Intervention created successfully.');

    end create_intervention;

    -- ======================================================
    -- function: get_force_casualties
    -- ======================================================
    function get_force_casualties(
        p_user_id in number
    ) return sys_refcursor is
        v_cursor sys_refcursor;
        v_name_col varchar2(128);
        v_sql varchar2(2000);
    begin
        -- find the real name column of police_force
        select column_name
        into v_name_col
        from (
            select column_name
            from user_tab_columns
            where table_name = 'POLICE_FORCE'
            and column_name like '%NAME%'
            order by column_id
        )
        where rownum = 1;

        -- build the query with the real column name
        v_sql :=
            'select p.' || v_name_col || ' as force_name, '
            || 'count(c.casualty_id) as total_casualties '
            || 'from casualty c '
            || 'join collision col '
            || 'on c.collision_index = col.collision_index '
            || 'join police_force p '
            || 'on col.police_force_id = p.police_force_id '
            || 'group by p.' || v_name_col || ' '
            || 'order by total_casualties desc';

        open v_cursor for v_sql;

        return v_cursor;
    end get_force_casualties;

    -- ======================================================
    -- function: get_hotspots
    -- ======================================================
    function get_hotspots(
        p_user_id in number
    ) return sys_refcursor is
        v_cursor sys_refcursor;
    begin
        open v_cursor for
            select hotspot_id,
                   grid_cell_code,
                   serious_fatal_collisions,
                   is_hotspot
            from hotspot_cell
            where is_hotspot = 'Y'
            order by serious_fatal_collisions desc;

        return v_cursor;
    end get_hotspots;

end pkg_road_guard;
/