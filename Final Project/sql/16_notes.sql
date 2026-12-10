-- 16_notes.sql
-- run as owner. the unstructured side of the project: free-text officer notes.
-- the file is pipe-delimited (notes contain commas), so this is a second file format
-- next to the csv readings. pkg_note cleans each note, pulls any pm2.5/aqi number out
-- of the sentence, and sorts it into a category. load it with: begin pkg_note.run_all; commit; end;

-- staging for the notes file. pipe-delimited; all text, cleaned later.
create table stg_station_note (
  station_id varchar2(50),
  note_date  varchar2(50),
  note_text  varchar2(500)
)
organization external (
  type oracle_loader
  default directory data_dir
  access parameters (
    records delimited by detected newline
    skip 1
    fields terminated by '|' optionally enclosed by '"' missing field values are null
  )
  location ('station_notes.txt')
)
reject limit unlimited;

-- the cleaned notes. category and severity are limited to known values; the
-- mentioned_pm25/aqi columns hold any number found inside the note text.
create table station_note (
  note_id        number generated always as identity primary key,
  station_id     varchar2(20) not null references station(station_id),
  note_date      date not null,
  raw_text       varchar2(500) not null,
  clean_text     varchar2(500) not null,
  category       varchar2(20) not null,
  severity       varchar2(10),
  mentioned_pm25 number(8,2),
  mentioned_aqi  number(5),
  created_at     date default sysdate not null,
  constraint ck_note_category check (category in
    ('SMOKE','DUST','SENSOR','OFFLINE','TRAFFIC','CLEAR','OTHER')),
  constraint ck_note_severity check (severity in ('HIGH','MEDIUM','LOW'))
);

create index ix_note_station on station_note (station_id);

-- pkg_note: the notes loader, same staging->clean->load shape as pkg_load.
create or replace package pkg_note as
  procedure reset_notes;
  procedure load_notes;
  procedure run_all;
end pkg_note;
/

create or replace package body pkg_note as

  procedure reset_notes is
  begin
    delete from station_note;
    delete from rejected_row where source_file = 'station_notes.txt';
  end reset_notes;

  -- reads each raw note and, with regular expressions, tidies the text, extracts any
  -- pm2.5/aqi figure, and assigns a category and severity from keywords. rejects notes
  -- with no station, a bad date, an unknown station, or empty text.
  procedure load_notes is
    cursor c_src is
      select
        station_id,
        to_date(note_date default null on conversion error, 'YYYY-MM-DD') as note_date,
        note_text as raw_text,
        regexp_replace(trim(note_text), '[[:space:]]+', ' ') as clean_text,
        to_number(
          regexp_substr(note_text, 'pm[[:space:]]?2[.]?5[^0-9]{0,15}([0-9]+([.][0-9]+)?)',
                        1, 1, 'i', 1) default null on conversion error) as mentioned_pm25,
        to_number(
          regexp_substr(note_text, 'aqi[^0-9]{0,15}([0-9]+)', 1, 1, 'i', 1)
          default null on conversion error) as mentioned_aqi,
        case
          when regexp_like(note_text, 'smoke|burning|fire|crop', 'i') then 'SMOKE'
          when regexp_like(note_text, 'dust|sand|storm', 'i') then 'DUST'
          when regexp_like(note_text, 'sensor|calibrat|maintenance|fault', 'i') then 'SENSOR'
          when regexp_like(note_text, 'offline|no reading|no data|down|not working', 'i') then 'OFFLINE'
          when regexp_like(note_text, 'traffic|vehicle|congestion', 'i') then 'TRAFFIC'
          when regexp_like(note_text, 'clear|clean|good|fine|normal', 'i') then 'CLEAR'
          else 'OTHER'
        end as category,
        case
          when regexp_like(note_text, 'severe|hazard|very poor|dangerous|emergency|high', 'i') then 'HIGH'
          when regexp_like(note_text, 'moderate|medium|poor', 'i') then 'MEDIUM'
          when regexp_like(note_text, 'low|good|clear|fine|normal', 'i') then 'LOW'
          else null
        end as severity,
        substr(station_id || ',' || note_date || ',' || note_text, 1, 1000) as raw_row
      from stg_station_note;

    type t_src_tab is table of c_src%rowtype index by pls_integer;
    l_src t_src_tab;

    type t_good_rec is record (
      station_id     varchar2(20),
      note_date      date,
      raw_text       varchar2(500),
      clean_text     varchar2(500),
      category       varchar2(20),
      severity       varchar2(10),
      mentioned_pm25 number,
      mentioned_aqi  number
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

    v_sid varchar2(20);
    v_gi  pls_integer;
    v_ri  pls_integer;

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
        elsif l_src(i).note_date is null then
          add_reject(v_sid, l_src(i).raw_row, 'Date missing or not in YYYY-MM-DD format');
        elsif l_src(i).clean_text is null then
          add_reject(v_sid, l_src(i).raw_row, 'Empty note text');
        else
          v_gi := v_gi + 1;
          l_good(v_gi).station_id     := v_sid;
          l_good(v_gi).note_date      := l_src(i).note_date;
          l_good(v_gi).raw_text       := substr(l_src(i).raw_text, 1, 500);
          l_good(v_gi).clean_text     := substr(l_src(i).clean_text, 1, 500);
          l_good(v_gi).category       := l_src(i).category;
          l_good(v_gi).severity       := l_src(i).severity;
          l_good(v_gi).mentioned_pm25 := l_src(i).mentioned_pm25;
          l_good(v_gi).mentioned_aqi  := l_src(i).mentioned_aqi;
        end if;
      end loop;

      forall i in 1 .. v_gi
        insert into station_note (station_id, note_date, raw_text, clean_text, category,
                                  severity, mentioned_pm25, mentioned_aqi)
        values (l_good(i).station_id, l_good(i).note_date, l_good(i).raw_text,
                l_good(i).clean_text, l_good(i).category, l_good(i).severity,
                l_good(i).mentioned_pm25, l_good(i).mentioned_aqi);

      forall k in 1 .. v_ri
        insert into rejected_row (source_file, station_id_raw, raw_row, reason)
        values ('station_notes.txt', l_rej(k).station_id_raw, l_rej(k).raw_row, l_rej(k).reason);

    end loop;
    close c_src;
  end load_notes;

  -- clears then reloads the notes and prints a report (read/loaded/rejected, rejects
  -- by reason, and a count per category). safe to run live in the demo.
  procedure run_all is
    v_read   number;
    v_loaded number;
    v_rej    number;
  begin
    reset_notes;
    load_notes;

    select count(*) into v_read   from stg_station_note;
    select count(*) into v_loaded from station_note;
    select count(*) into v_rej    from rejected_row where source_file = 'station_notes.txt';

    dbms_output.put_line('station_notes.txt: read ' || v_read || ', loaded ' || v_loaded ||
                         ', rejected ' || v_rej);
    dbms_output.put_line('Rejected rows per reason:');
    for r in (select reason, count(*) as n
              from rejected_row
              where source_file = 'station_notes.txt'
              group by reason
              order by reason) loop
      dbms_output.put_line('  ' || r.reason || ': ' || r.n);
    end loop;
    dbms_output.put_line('Notes per category:');
    for r in (select category, count(*) as n
              from station_note
              group by category
              order by category) loop
      dbms_output.put_line('  ' || r.category || ': ' || r.n);
    end loop;
  end run_all;

end pkg_note;
/



