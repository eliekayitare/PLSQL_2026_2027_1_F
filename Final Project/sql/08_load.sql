-- 08_load.sql
-- run as owner. pkg_load reads the raw staging tables, cleans and validates every
-- row, and writes the good ones into the real tables, keeping every rejected row.
-- run_all does a full rebuild (wipe then load) and is the normal first load.
-- append_all adds a later same-format dataset on top without wiping (see load_new_stations).
create or replace package pkg_load as
  procedure reset_data;
  procedure load_stations;
  procedure load_new_stations;
  procedure load_readings;
  procedure finish_load;
  procedure run_all;
  procedure append_all;
end pkg_load;
/

create or replace package body pkg_load as

  -- g_cap: any pollutant above this is treated as an outlier and rejected.
  -- g_aqi_max: an aqi above this is dropped (kept as null) rather than trusted.
  g_cap     constant number := 1000;
  g_aqi_max constant number := 500;

  -- empties the real tables so run_all can rebuild from scratch.
  procedure reset_data is
  begin
    delete from reading;
    delete from rejected_row;
    delete from station;
    delete from city;
    delete from state;
  end reset_data;

  -- cleans the stations file: trims values, builds the state and city rows as needed,
  -- normalises status, rejects missing ids / missing parts / duplicates.
  procedure load_stations is
    v_id       varchar2(20);
    v_name     varchar2(200);
    v_city     varchar2(100);
    v_state    varchar2(100);
    v_status   varchar2(10);
    v_state_id number;
    v_city_id  number;
    v_raw      varchar2(1000);
    type t_seen is table of pls_integer index by varchar2(50);
    l_seen t_seen;
  begin
    for r in (select station_id, station_name, city, state, status from stg_station) loop
      v_id    := trim(r.station_id);
      v_name  := trim(r.station_name);
      v_city  := trim(r.city);
      v_state := trim(r.state);
      v_raw   := substr(r.station_id || ',' || r.station_name || ',' || r.city || ',' ||
                        r.state || ',' || r.status, 1, 1000);

      if v_id is null then
        insert into rejected_row (source_file, station_id_raw, raw_row, reason)
        values ('stations.csv', r.station_id, v_raw, 'Missing station id');
      elsif v_name is null or v_city is null or v_state is null then
        insert into rejected_row (source_file, station_id_raw, raw_row, reason)
        values ('stations.csv', v_id, v_raw, 'Missing station name, city or state');
      elsif l_seen.exists(v_id) then
        insert into rejected_row (source_file, station_id_raw, raw_row, reason)
        values ('stations.csv', v_id, v_raw, 'Duplicate station id');
      else
        l_seen(v_id) := 1;

        begin
          select state_id into v_state_id from state where state_name = v_state;
        exception
          when no_data_found then
            insert into state (state_name) values (v_state) returning state_id into v_state_id;
        end;

        begin
          select city_id into v_city_id from city
          where city_name = v_city and state_id = v_state_id;
        exception
          when no_data_found then
            insert into city (city_name, state_id) values (v_city, v_state_id)
            returning city_id into v_city_id;
        end;

        if upper(trim(r.status)) = 'ACTIVE' then
          v_status := 'ACTIVE';
        elsif upper(trim(r.status)) = 'INACTIVE' then
          v_status := 'INACTIVE';
        else
          v_status := 'UNKNOWN';
        end if;

        insert into station (station_id, station_name, city_id, status)
        values (v_id, v_name, v_city_id, v_status);
      end if;
    end loop;
  end load_stations;

  -- like load_stations but for appends: it first notes the stations already in the
  -- database and skips them, so only genuinely new stations are inserted (no pk clash).
  procedure load_new_stations is
    v_id       varchar2(20);
    v_name     varchar2(200);
    v_city     varchar2(100);
    v_state    varchar2(100);
    v_status   varchar2(10);
    v_state_id number;
    v_city_id  number;
    v_raw      varchar2(1000);
    type t_seen is table of pls_integer index by varchar2(50);
    l_seen t_seen;
  begin
    for s in (select station_id from station) loop
      l_seen(trim(s.station_id)) := 1;
    end loop;

    for r in (select station_id, station_name, city, state, status from stg_station) loop
      v_id    := trim(r.station_id);
      v_name  := trim(r.station_name);
      v_city  := trim(r.city);
      v_state := trim(r.state);
      v_raw   := substr(r.station_id || ',' || r.station_name || ',' || r.city || ',' ||
                        r.state || ',' || r.status, 1, 1000);

      if v_id is null then
        insert into rejected_row (source_file, station_id_raw, raw_row, reason)
        values ('stations.csv', r.station_id, v_raw, 'Missing station id');
      elsif v_name is null or v_city is null or v_state is null then
        insert into rejected_row (source_file, station_id_raw, raw_row, reason)
        values ('stations.csv', v_id, v_raw, 'Missing station name, city or state');
      elsif l_seen.exists(v_id) then
        null;
      else
        l_seen(v_id) := 1;

        begin
          select state_id into v_state_id from state where state_name = v_state;
        exception
          when no_data_found then
            insert into state (state_name) values (v_state) returning state_id into v_state_id;
        end;

        begin
          select city_id into v_city_id from city
          where city_name = v_city and state_id = v_state_id;
        exception
          when no_data_found then
            insert into city (city_name, state_id) values (v_city, v_state_id)
            returning city_id into v_city_id;
        end;

        if upper(trim(r.status)) = 'ACTIVE' then
          v_status := 'ACTIVE';
        elsif upper(trim(r.status)) = 'INACTIVE' then
          v_status := 'INACTIVE';
        else
          v_status := 'UNKNOWN';
        end if;

        insert into station (station_id, station_name, city_id, status)
        values (v_id, v_name, v_city_id, v_status);
      end if;
    end loop;
  end load_new_stations;

  -- cleans the daily readings in batches of 5000 (bulk collect + forall for speed).
  -- rejects unknown stations, bad dates, all-empty rows, negatives and outliers, and
  -- lets the unique key catch duplicate station+date rows via save exceptions.
  procedure load_readings is
    cursor c_src is
      select
        station_id,
        day_text,
        to_date(day_text default null on conversion error, 'YYYY-MM-DD') as reading_date,
        to_number(pm25 default null on conversion error)         as pm25,
        to_number(pm10 default null on conversion error)         as pm10,
        to_number(nitric_oxide default null on conversion error) as nitric_oxide,
        to_number(no2 default null on conversion error)          as no2,
        to_number(nox default null on conversion error)          as nox,
        to_number(nh3 default null on conversion error)          as nh3,
        to_number(co default null on conversion error)           as co,
        to_number(so2 default null on conversion error)          as so2,
        to_number(o3 default null on conversion error)           as o3,
        to_number(benzene default null on conversion error)      as benzene,
        to_number(toluene default null on conversion error)      as toluene,
        to_number(xylene default null on conversion error)       as xylene,
        to_number(aqi default null on conversion error)          as aqi,
        aqi_bucket,
        substr(station_id || ',' || day_text || ',' || pm25 || ',' || pm10 || ',' ||
               nitric_oxide || ',' || no2 || ',' || nox || ',' || nh3 || ',' || co || ',' ||
               so2 || ',' || o3 || ',' || benzene || ',' || toluene || ',' || xylene || ',' ||
               aqi || ',' || aqi_bucket, 1, 1000) as raw_row
      from stg_station_day;

    type t_src_tab is table of c_src%rowtype index by pls_integer;
    l_src t_src_tab;

    type t_good_rec is record (
      station_id   varchar2(20),
      reading_date date,
      pm25 number, pm10 number, nitric_oxide number, no2 number, nox number, nh3 number,
      co number, so2 number, o3 number, benzene number, toluene number, xylene number,
      aqi number, aqi_bucket varchar2(20), raw_row varchar2(1000)
    );
    type t_good_tab is table of t_good_rec index by pls_integer;
    l_good t_good_tab;

    type t_rej_rec is record (
      station_id_raw varchar2(50),
      raw_row        varchar2(1000),
      reason         varchar2(200)
    );
    type t_rej_tab is table of t_rej_rec index by pls_integer;
    l_rej t_rej_tab;

    type t_station_set is table of pls_integer index by varchar2(20);
    l_stations t_station_set;

    v_sid    varchar2(20);
    v_aqi    number;
    v_bucket varchar2(20);
    v_gi     pls_integer;
    v_ri     pls_integer;
    v_idx    pls_integer;
    v_good   t_good_rec;

    procedure add_reject(p_id varchar2, p_raw varchar2, p_reason varchar2) is
    begin
      v_ri := v_ri + 1;
      l_rej(v_ri).station_id_raw := p_id;
      l_rej(v_ri).raw_row := p_raw;
      l_rej(v_ri).reason := p_reason;
    end add_reject;

  begin
    for s in (select station_id from station) loop
      l_stations(s.station_id) := 1;
    end loop;

    open c_src;
    loop
      fetch c_src bulk collect into l_src limit 5000;
      exit when l_src.count = 0;

      l_good.delete;
      l_rej.delete;
      v_gi := 0;
      v_ri := 0;

      for i in 1 .. l_src.count loop
        v_sid := trim(l_src(i).station_id);

        if v_sid is null then
          add_reject(l_src(i).station_id, l_src(i).raw_row, 'Missing station id');
        elsif not l_stations.exists(v_sid) then
          add_reject(v_sid, l_src(i).raw_row, 'Station not found in stations file');
        elsif l_src(i).reading_date is null then
          add_reject(v_sid, l_src(i).raw_row, 'Date missing or not in YYYY-MM-DD format');
        elsif l_src(i).pm25 is null and l_src(i).pm10 is null and l_src(i).nitric_oxide is null
              and l_src(i).no2 is null and l_src(i).nox is null and l_src(i).nh3 is null
              and l_src(i).co is null and l_src(i).so2 is null and l_src(i).o3 is null
              and l_src(i).benzene is null and l_src(i).toluene is null and l_src(i).xylene is null then
          add_reject(v_sid, l_src(i).raw_row, 'All pollutant values are empty');
        elsif nvl(l_src(i).pm25,0) < 0 or nvl(l_src(i).pm10,0) < 0 or nvl(l_src(i).nitric_oxide,0) < 0
              or nvl(l_src(i).no2,0) < 0 or nvl(l_src(i).nox,0) < 0 or nvl(l_src(i).nh3,0) < 0
              or nvl(l_src(i).co,0) < 0 or nvl(l_src(i).so2,0) < 0 or nvl(l_src(i).o3,0) < 0
              or nvl(l_src(i).benzene,0) < 0 or nvl(l_src(i).toluene,0) < 0 or nvl(l_src(i).xylene,0) < 0 then
          add_reject(v_sid, l_src(i).raw_row, 'Negative pollutant value');
        elsif nvl(l_src(i).pm25,0) > g_cap or nvl(l_src(i).pm10,0) > g_cap or nvl(l_src(i).nitric_oxide,0) > g_cap
              or nvl(l_src(i).no2,0) > g_cap or nvl(l_src(i).nox,0) > g_cap or nvl(l_src(i).nh3,0) > g_cap
              or nvl(l_src(i).co,0) > g_cap or nvl(l_src(i).so2,0) > g_cap or nvl(l_src(i).o3,0) > g_cap
              or nvl(l_src(i).benzene,0) > g_cap or nvl(l_src(i).toluene,0) > g_cap or nvl(l_src(i).xylene,0) > g_cap then
          add_reject(v_sid, l_src(i).raw_row, 'Value above the allowed maximum (outlier)');
        else
          v_aqi := l_src(i).aqi;
          v_bucket := trim(l_src(i).aqi_bucket);
          if v_aqi is not null and v_aqi > g_aqi_max then
            v_aqi := null;
            v_bucket := null;
          end if;
          if v_aqi is not null and v_bucket is null then
            v_bucket := fn_aqi_bucket(v_aqi);
          end if;

          v_good.station_id   := v_sid;
          v_good.reading_date := l_src(i).reading_date;
          v_good.pm25 := l_src(i).pm25;
          v_good.pm10 := l_src(i).pm10;
          v_good.nitric_oxide := l_src(i).nitric_oxide;
          v_good.no2 := l_src(i).no2;
          v_good.nox := l_src(i).nox;
          v_good.nh3 := l_src(i).nh3;
          v_good.co := l_src(i).co;
          v_good.so2 := l_src(i).so2;
          v_good.o3 := l_src(i).o3;
          v_good.benzene := l_src(i).benzene;
          v_good.toluene := l_src(i).toluene;
          v_good.xylene := l_src(i).xylene;
          v_good.aqi := v_aqi;
          v_good.aqi_bucket := v_bucket;
          v_good.raw_row := l_src(i).raw_row;

          v_gi := v_gi + 1;
          l_good(v_gi) := v_good;
        end if;
      end loop;

      begin
        forall i in 1 .. v_gi save exceptions
          insert into reading (station_id, reading_date, pm25, pm10, nitric_oxide, no2, nox,
                               nh3, co, so2, o3, benzene, toluene, xylene, aqi, aqi_bucket)
          values (l_good(i).station_id, l_good(i).reading_date, l_good(i).pm25, l_good(i).pm10,
                  l_good(i).nitric_oxide, l_good(i).no2, l_good(i).nox, l_good(i).nh3, l_good(i).co,
                  l_good(i).so2, l_good(i).o3, l_good(i).benzene, l_good(i).toluene, l_good(i).xylene,
                  l_good(i).aqi, l_good(i).aqi_bucket);
      exception
        when others then
          if sql%bulk_exceptions.count > 0 then
            for j in 1 .. sql%bulk_exceptions.count loop
              v_idx := sql%bulk_exceptions(j).error_index;
              add_reject(l_good(v_idx).station_id, l_good(v_idx).raw_row, 'Duplicate station and date');
            end loop;
          else
            raise;
          end if;
      end;

      forall k in 1 .. v_ri
        insert into rejected_row (source_file, station_id_raw, raw_row, reason)
        values ('station_day.csv', l_rej(k).station_id_raw, l_rej(k).raw_row, l_rej(k).reason);

    end loop;
    close c_src;
  end load_readings;

  -- fills each station's last_reading_date from its newest reading (used by offline logic).
  procedure finish_load is
  begin
    update station s
    set last_reading_date = (select max(r.reading_date) from reading r
                             where r.station_id = s.station_id);
  end finish_load;

  -- the normal full load: wipe, load stations, load readings, finish, then print a
  -- report of how many rows were read, loaded and rejected (and why).
  procedure run_all is
    v_st_read   number;
    v_st_loaded number;
    v_st_rej    number;
    v_rd_read   number;
    v_rd_loaded number;
    v_rd_rej    number;
  begin
    reset_data;
    load_stations;
    load_readings;
    finish_load;

    select count(*) into v_st_read   from stg_station;
    select count(*) into v_st_loaded from station;
    select count(*) into v_st_rej    from rejected_row where source_file = 'stations.csv';
    select count(*) into v_rd_read   from stg_station_day;
    select count(*) into v_rd_loaded from reading;
    select count(*) into v_rd_rej    from rejected_row where source_file = 'station_day.csv';

    dbms_output.put_line('stations.csv: read ' || v_st_read || ', loaded ' || v_st_loaded ||
                         ', rejected ' || v_st_rej);
    dbms_output.put_line('station_day.csv: read ' || v_rd_read || ', loaded ' || v_rd_loaded ||
                         ', rejected ' || v_rd_rej);
    dbms_output.put_line('Rejected rows per reason:');
    for r in (select source_file, reason, count(*) as n
              from rejected_row
              group by source_file, reason
              order by source_file, reason) loop
      dbms_output.put_line('  [' || r.source_file || '] ' || r.reason || ': ' || r.n);
    end loop;
  end run_all;

  -- adds a later same-format dataset without wiping: loads only new stations and new
  -- readings, then reports the before/after deltas. use this for future data top-ups.
  procedure append_all is
    v_src        number;
    v_rd_before  number;
    v_rd_after   number;
    v_rej_before number;
    v_rej_after  number;
    v_st_before  number;
    v_st_after   number;
  begin
    select count(*) into v_st_before  from station;
    select count(*) into v_rd_before  from reading;
    select count(*) into v_rej_before from rejected_row;

    load_new_stations;
    load_readings;
    finish_load;

    select count(*) into v_st_after  from station;
    select count(*) into v_rd_after  from reading;
    select count(*) into v_rej_after from rejected_row;
    select count(*) into v_src       from stg_station_day;

    dbms_output.put_line('append: staged readings in file ' || v_src);
    dbms_output.put_line('append: new stations added ' || (v_st_after - v_st_before));
    dbms_output.put_line('append: new readings loaded ' || (v_rd_after - v_rd_before));
    dbms_output.put_line('append: rows rejected this run ' || (v_rej_after - v_rej_before));
    dbms_output.put_line('append: total stations now ' || v_st_after);
    dbms_output.put_line('append: total readings now ' || v_rd_after);
  end append_all;

end pkg_load;
/

