SQL STAGE - HOW TO BUILD THE ORACLE DATABASE FROM THE DATA WAREHOUSE TABLES        2026-12-09
Target: Oracle 21c XE, Oracle SQL Developer. 23 tables, 5,011 rows, 28 foreign keys, plus one view.

1. THE FILES (run in this order)
  00_create_user.sql   OPTIONAL. Creates a schema user called outage_dw. Edit the password first. Run as SYSTEM, connected to XEPDB1.
  00_drop_tables.sql   Drops all project tables and the view (safe if they do not exist). Use it to start again from scratch.
  01_create_tables.sql Creates the 23 tables with types, primary keys, foreign keys and checks, then adds a description to every table and column.
  02_load_data.sql     Loads the 5,011 rows in key order (parents before children). Empty CSV cells load as NULL.
  03_verify.sql        Compares row counts with the catalogue and runs business checks. Every line must say PASS.
  04_views.sql         Creates v_sector_group_verdict (zoning answer per sector and group) and counts its rows (must be 4992).
  all_in_one.sql       The same five scripts in ONE file. This is the file to run: it needs no other file, so nothing has to be located.
  gen_sql.py + descriptions.json   The generator that wrote all of the above from the CSV tables (put them in your Scripts folder).

2. STEPS IN SQL DEVELOPER
  a. Connect as SYSTEM to the pluggable database XEPDB1 (host localhost, port 1521, service name XEPDB1; not the container XE).
  b. Open 00_create_user.sql, change CHANGE_ME_PASSWORD, press F5 (Run Script). Skip this step if you already have a schema you want to use.
  c. Create a new connection for outage_dw (same host, port and service name) and connect with it.
  d. Open all_in_one.sql and press F5 (Run Script, the second button, not Run Statement). It takes a short while: it runs about 5,300 statements.
  e. Read the Script Output panel: the verify part must show 23 PASS lines for the row counts and PASS for every business check, and the last query must show 4992.
  f. Refresh the Connections tree: 23 tables and 1 view appear. Hover over a table or column to see its description.
  If anything fails, copy the first error message (the lines starting with ORA- and the statement above them) and send it to me. Do not edit the load file by hand.

3. WHAT WAS TESTED, AND WHAT WAS NOT
  Tested here (no Oracle was available):
   - all 226 create, verify and view statements and 5,011 insert statements were read by an Oracle-dialect SQL parser: 0 syntax problems
   - the create and load scripts were executed in a stand-in database with foreign keys switched on: 23 tables created, 5,011 rows loaded, 0 foreign key violations,
     every row count equal to the CSV, special values intact (the name with a comma "Poultry farm (10,000 birds)", names with & such as RUSIZI I&II)
   - the business checks passed and the view logic returned 4,992 rows with 0 differences from the old sector_group_verdicts.csv
   - no column or table name is an Oracle reserved word
  NOT tested: the scripts have not been run in Oracle itself. Oracle-only parts that could still show an error on the first run: the COMMENT ON statements, the
  DROP blocks, LISTAGG and DECODE in the view. A first-run error is normal; send it to me and I will fix the generator, not the data.

4. DESIGN CHOICES (can be changed and regenerated)
  - Ids are NUMBER(10); measures (kW, km, coordinates) are plain NUMBER so no decimals are lost; dates are DATE; text is VARCHAR2(n CHAR) sized from the data with room to grow.
  - NOT NULL where the data is always filled and the fact is required; optional facts (notes, line_group, the station link of a capacity row and so on) allow NULL.
  - CHECK constraints only for stable lists: phase, density class, line status, rule status, is_dominant, needs_page_check, station status, and min <= typical <= peak kW.
  - Only primary key indexes for now. Indexes for the app's queries, sequences and triggers belong to the next step, when the queries are known.
  - The zoning verdict is a view, not a table, as decided in the catalogue.

5. WHEN YOU ADD OR CHANGE DATA (for example the place nicknames dataset)
  Update the CSV tables, then run:  python3 gen_sql.py <folder with the csv tables> <output folder>   and re-run all_in_one.sql (it drops and rebuilds everything).
  A new table also needs its key and links added to the PK and FK lists in gen_sql.py and its descriptions in descriptions.json.
  After a reload you can export the tables and run check_warehouse.py on the export to prove that every key survived.

6. FIRST QUERIES TO TRY
  -- stations with the least spare capacity
  SELECT s.station_name, r.loading_pct, r.headroom_kw, r.status FROM station_load_result r JOIN station s ON s.station_id = r.station_id ORDER BY r.headroom_kw;
  -- what is allowed in a sector (change the names)
  SELECT v.zoning_group_code, v.status, v.allowed_in_zones FROM v_sector_group_verdict v JOIN sector sc ON sc.sector_id = v.sector_id JOIN district d ON d.district_id = sc.district_id
   WHERE d.district_name = 'Gasabo' AND sc.sector_name = 'Remera' ORDER BY v.zoning_group_code;
  -- which activities fit under a given power figure at a station
  SELECT a.activity_id, a.activity_name, a.peak_kw FROM activity a WHERE a.peak_kw <= (SELECT safe_single_load_kw FROM station_load_result r JOIN station s ON s.station_id = r.station_id WHERE s.station_name = 'JABANA') ORDER BY a.peak_kw DESC;
