-- ==========================================================
-- project: road guard - road-collision hotspot monitor
-- file: 05_views_and_interface_fixed.sql
-- description: views for ai, pl/sql interface (option b) - fixed
-- ==========================================================

-- 1. VIEWS FOR THE AI
-- (Fixed to use police_force_name)
create or replace view vw_ai_force_summary as
select 
    p.police_force_name,
    count(c.collision_index) as total_collisions,
    sum(c.number_of_casualties) as total_casualties
from collision c
join police_force p on c.police_force_id = p.police_force_id
group by p.police_force_name;

-- view 2: hotspot summaries
create or replace view vw_ai_hotspots as
select 
    grid_cell_code,
    total_collisions,
    serious_fatal_collisions,
    is_hotspot
from hotspot_cell
where is_hotspot = 'Y';

-- ==========================================================
-- 2. THE INTERFACE PACKAGE (Requirement 10, Option B)
-- ==========================================================

create or replace package pkg_interface as
    procedure show_hotspots(p_user_id in number);
    procedure show_force_casualties(p_user_id in number);
    procedure run_data_load(p_user_id in number);
    procedure make_intervention(
        p_user_id in number,
        p_hotspot_id in number,
        p_type in varchar2,
        p_desc in varchar2
    );
end pkg_interface;
/

create or replace package body pkg_interface as

    procedure show_hotspots(p_user_id in number) is
        v_cursor sys_refcursor;
        v_id number;
        v_grid varchar2(50);
        v_total number;
        v_serious number;
        v_is_hotspot char(1);
    begin
        pkg_road_guard.check_user_access(p_user_id, 'police analyst');
        dbms_output.put_line('--- CURRENT HOTSPOTS ---');
        v_cursor := pkg_road_guard.get_hotspots(p_user_id);
        
        loop
            fetch v_cursor into v_id, v_grid, v_total, v_serious, v_is_hotspot;
            exit when v_cursor%notfound;
            dbms_output.put_line('Grid: ' || v_grid || ' | Serious Collisions: ' || v_serious);
        end loop;
        close v_cursor;
    exception
        when others then
            dbms_output.put_line('ERROR: ' || sqlerrm);
    end show_hotspots;

    procedure show_force_casualties(p_user_id in number) is
        v_cursor sys_refcursor;
        v_force varchar2(100);
        v_total number;
    begin
        pkg_road_guard.check_user_access(p_user_id, 'police analyst');
        dbms_output.put_line('--- CASUALTIES BY FORCE ---');
        v_cursor := pkg_road_guard.get_force_casualties(p_user_id);
        
        loop
            fetch v_cursor into v_force, v_total;
            exit when v_cursor%notfound;
            dbms_output.put_line('Force: ' || v_force || ' | Casualties: ' || v_total);
        end loop;
        close v_cursor;
    exception
        when others then
            dbms_output.put_line('ERROR: ' || sqlerrm);
    end show_force_casualties;

    procedure run_data_load(p_user_id in number) is
    begin
        dbms_output.put_line('--- STARTING DATA LOAD ---');
        pkg_road_guard.clean_and_load_collisions(p_user_id);
    exception
        when others then
            dbms_output.put_line('ERROR: ' || sqlerrm);
    end run_data_load;

    procedure make_intervention(
        p_user_id in number,
        p_hotspot_id in number,
        p_type in varchar2,
        p_desc in varchar2
    ) is
    begin
        dbms_output.put_line('--- CREATING INTERVENTION ---');
        pkg_road_guard.create_intervention(p_user_id, p_hotspot_id, p_type, p_desc);
    exception
        when others then
            dbms_output.put_line('ERROR: ' || sqlerrm);
    end make_intervention;

end pkg_interface;
/
