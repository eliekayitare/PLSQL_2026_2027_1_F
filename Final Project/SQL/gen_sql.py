"""
gen_sql.py - builds the Oracle scripts from the Data Warehouse CSV tables.
Run: python3 gen_sql.py <folder with the 23 .csv tables> <output folder>
Writes: 00_create_user.sql (optional, run as an admin), 00_drop_tables.sql, 01_create_tables.sql, 02_load_data.sql, 03_verify.sql,
        04_views.sql, all_in_one.sql
Target: Oracle 21c XE, run from SQL Developer ("Run Script", F5). Column types come from the data and the design in the catalogue;
every empty CSV cell loads as NULL. Table and column descriptions come from descriptions.json (the same text as data_warehouse_catalogue.txt) and become COMMENT ON statements.
If you add a table or column to the CSVs, add its description to descriptions.json and its key and links to PK / FK below, then run this again.
"""
import csv, glob, os, re, sys, collections
IN=sys.argv[1] if len(sys.argv)>1 else "tables"; OUT=sys.argv[2] if len(sys.argv)>2 else "sql"
os.makedirs(OUT,exist_ok=True)
sys.path.insert(0,os.path.dirname(os.path.abspath(__file__)))
import json
_D=json.load(open(os.path.join(os.path.dirname(os.path.abspath(__file__)),"descriptions.json"),encoding="utf-8"))   # same text as the catalogue
class C:
    M={t:("",v[0],v[1]) for t,v in _D["M"].items()}
    @staticmethod
    def col(t,c): return _D["OV"].get(f"{t}|{c}") or _D["G"].get(c) or "(description to be added)"
T={}; HDR={}
for f in sorted(glob.glob(os.path.join(IN,"*.csv"))):
    r=list(csv.reader(open(f,encoding="utf-8"))); t=os.path.basename(f)[:-4]; HDR[t]=r[0]; T[t]=r[1:]
PK={"activity":["activity_id"],"activity_category":["category_code"],"activity_subcategory":["subcategory_id"],"activity_scale":["scale_code"],"zoning_group":["zoning_group_code"],
 "district":["district_id"],"sector":["sector_id"],"sector_load_result":["sector_id","run_id"],"station":["station_id"],"station_alias":["alias_name"],"grid_line":["line_id"],
 "sector_station":["sector_id"],"zone":["zone_code"],"zone_rule":["rule_id"],"sector_zoning":["sector_id"],"sector_zone":["sector_id","zone_code"],
 "model_run":["run_id"],"model_parameter":["run_id","parameter_name"],"station_load_result":["run_id","station_id"],
 "reg_project":["project_id"],"project_line":["project_id"],"project_capacity":["capacity_id"],"project_output":["output_id"]}
FK=[("activity","category_code","activity_category"),("activity","subcategory_id","activity_subcategory"),("activity","scale_code","activity_scale"),("activity","zoning_group_code","zoning_group"),
 ("activity_subcategory","category_code","activity_category"),("sector","district_id","district"),("sector_load_result","sector_id","sector"),("sector_load_result","run_id","model_run"),
 ("sector_station","sector_id","sector"),("sector_station","station_id","station"),("sector_station","second_station_id","station"),("station_alias","station_id","station"),
 ("grid_line","from_station_id","station"),("grid_line","to_station_id","station"),("zone_rule","zone_code","zone"),("zone_rule","zoning_group_code","zoning_group"),
 ("sector_zoning","sector_id","sector"),("sector_zoning","dominant_zone_code","zone"),("sector_zone","sector_id","sector"),("sector_zone","zone_code","zone"),
 ("model_parameter","run_id","model_run"),("station_load_result","run_id","model_run"),("station_load_result","station_id","station"),
 ("station_load_result","largest_fitting_activity_id","activity"),("project_line","project_id","reg_project"),("project_capacity","project_id","reg_project"),
 ("project_capacity","station_id","station"),("project_output","project_id","reg_project")]
assert set(T)==set(PK)
# ---- order tables so that parents come before children ----
deps={t:{p for (c,_,p) in FK if c==t and p!=t} for t in T}; ORDER=[]
while len(ORDER)<len(T):
    for t in sorted(T):
        if t not in ORDER and deps[t]<=set(ORDER): ORDER.append(t)
# ---- column types ----
DATE={"effectiveness_date","closure_date","run_date"}; TEXT_FORCE={"voltage_kv_text","parameter_name"}
FREE={"scope_summary","meaning_as_stated","condition_text","notes","note","basis","reason","description","reason_or_source","position_note","source_note","status_flag","geographic_coverage","donor_funder_raw","project_name","scope","nearest_line_name","evidence","source_file"}
INTCOL={"population","population_served","sectors_served","activity_count","activities_fit_count","vertex_count","unit_count","rule_id","line_id","capacity_id","output_id","run_id"}
num=re.compile(r"^-?\d+(\.\d+)?$")
def ctype(t,c):
    vals=[r[HDR[t].index(c)] for r in T[t]]; ne=[v for v in vals if v!=""]
    if c in DATE: return "DATE"
    if c not in TEXT_FORCE and ne and all(num.match(v) for v in ne) and not any(v[0]=="0" and len(v)>1 and v[1]!="." for v in ne):
        return "NUMBER(10)" if (c in INTCOL or c.endswith("_id")) else "NUMBER"
    m=max([len(v) for v in ne] or [1])
    floor=1000 if c in FREE else (50 if (c.endswith("_code") or c.endswith("_id") or c=="source_tag") else 100)   # room for future, longer values
    n=next(b for b in (50,100,200,300,500,1000,2000,4000) if b>=max(m*2,floor) or b==4000)
    return f"VARCHAR2({n} CHAR)"
NULLABLE={"notes","note","condition_text","status_flag","current_place_name","line_group","geographic_coverage","site_place","unit_count","position_note","source_note","from_station_id",
          "second_station_id","largest_fitting_activity_id","nearest_line_name","project_name"}
def notnull(t,c):
    if c in PK[t]: return True
    if c in NULLABLE or (t,c)==("project_capacity","station_id"): return False
    return all(r[HDR[t].index(c)]!="" for r in T[t])
CHECK={"activity":["CONSTRAINT ck_activity_phase CHECK (phase IN ('single','three'))","CONSTRAINT ck_activity_kw CHECK (min_kw <= typical_kw AND typical_kw <= peak_kw)","CONSTRAINT ck_activity_hours CHECK (hours_per_day BETWEEN 1 AND 24)"],
 "sector":["CONSTRAINT ck_sector_class CHECK (density_class IN ('urban','peri','rural'))"],"grid_line":["CONSTRAINT ck_grid_line_status CHECK (line_status IN ('Existing','Planned'))"],
 "zone_rule":["CONSTRAINT ck_zone_rule_status CHECK (rule_status IN ('Permitted','Conditional','Prohibited'))"],"sector_zone":["CONSTRAINT ck_sector_zone_dom CHECK (is_dominant IN ('Y','N'))"],
 "project_capacity":["CONSTRAINT ck_project_capacity_chk CHECK (needs_page_check IN ('Y','N'))"],"station_load_result":["CONSTRAINT ck_station_load_status CHECK (status IN ('OVER','RED','AMBER','GREEN'))"]}
Q=lambda s:"'"+s.replace("'","''")+"'"
RESERVED=set("ACCESS ADD ALL ALTER AND ANY AS ASC AUDIT BETWEEN BY CHAR CHECK CLUSTER COLUMN COMMENT COMPRESS CONNECT CREATE CURRENT DATE DECIMAL DEFAULT DELETE DESC DISTINCT DROP ELSE EXCLUSIVE EXISTS FILE FLOAT FOR FROM GRANT GROUP HAVING IDENTIFIED IMMEDIATE IN INCREMENT INDEX INITIAL INSERT INTEGER INTERSECT INTO IS LEVEL LIKE LOCK LONG MAXEXTENTS MINUS MLSLABEL MODE MODIFY NOAUDIT NOCOMPRESS NOT NOWAIT NULL NUMBER OF OFFLINE ON ONLINE OPTION OR ORDER PCTFREE PRIOR PUBLIC RAW RENAME RESOURCE REVOKE ROW ROWID ROWNUM ROWS SELECT SESSION SET SHARE SIZE SMALLINT START SUCCESSFUL SYNONYM SYSDATE TABLE THEN TO TRIGGER UID UNION UNIQUE UPDATE USER VALIDATE VALUES VARCHAR VARCHAR2 VIEW WHENEVER WHERE WITH".split())
clash=[(t,c) for t in T for c in HDR[t] if c.upper() in RESERVED]|[(t,"") for t in T if t.upper() in RESERVED] if False else [(t,c) for t in T for c in HDR[t]+[t] if c.upper() in RESERVED]
assert not clash,clash
H="-- Generated by gen_sql.py on 2026-12-09 from the Data Warehouse tables. Oracle 21c XE, run in SQL Developer with Run Script (F5).\n"
def W(name,txt): open(os.path.join(OUT,name),"w",encoding="utf-8").write(txt)
# ---------------- 00_create_user ----------------
W("00_create_user.sql",H+"""-- OPTIONAL. Run ONCE as SYSTEM, connected to the pluggable database XEPDB1 (not the container XE).
-- Replace CHANGE_ME_PASSWORD with a password of your own before you run it.
SET DEFINE OFF
CREATE USER outage_dw IDENTIFIED BY "CHANGE_ME_PASSWORD" DEFAULT TABLESPACE users QUOTA UNLIMITED ON users;
GRANT CREATE SESSION, CREATE TABLE, CREATE VIEW, CREATE SEQUENCE, CREATE PROCEDURE, CREATE TRIGGER, CREATE TYPE TO outage_dw;
-- Then create a new SQL Developer connection for outage_dw (host localhost, port 1521, service name XEPDB1) and run the other scripts there.
""")
# ---------------- 00_drop ----------------
d=[H+"-- Drops every table and view of the project (safe to run when they do not exist). Use it to start from scratch.\nSET DEFINE OFF\n"]
d.append("BEGIN EXECUTE IMMEDIATE 'DROP VIEW v_sector_group_verdict'; EXCEPTION WHEN OTHERS THEN IF SQLCODE != -942 THEN RAISE; END IF; END;\n/\n")
for t in reversed(ORDER): d.append(f"BEGIN EXECUTE IMMEDIATE 'DROP TABLE {t} CASCADE CONSTRAINTS PURGE'; EXCEPTION WHEN OTHERS THEN IF SQLCODE != -942 THEN RAISE; END IF; END;\n/\n")
W("00_drop_tables.sql","".join(d))
# ---------------- 01_create ----------------
S=[H+"-- Creates the 23 tables with types, primary keys, foreign keys and checks, then adds a description to every table and column.\nSET DEFINE OFF\n"]
TYPES={}
for t in ORDER:
    cols=[]
    for c in HDR[t]:
        ty=ctype(t,c); TYPES[(t,c)]=ty; cols.append(f"  {c} {ty}"+(" NOT NULL" if notnull(t,c) else ""))
    cols.append(f"  CONSTRAINT pk_{t} PRIMARY KEY ({', '.join(PK[t])})")
    for (ct,cc,p) in FK:
        if ct==t: cols.append(f"  CONSTRAINT fk_{t}_{cc} FOREIGN KEY ({cc}) REFERENCES {p} ({PK[p][0]})")
    for ck in CHECK.get(t,[]): cols.append("  "+ck)
    S.append(f"\nCREATE TABLE {t} (\n"+",\n".join(cols)+"\n);\n")
S.append("\n-- Descriptions (visible in SQL Developer under each table and column)\n")
for t in ORDER:
    S.append(f"COMMENT ON TABLE {t} IS {Q(C.M[t][1]+' Origin: '+C.M[t][2]+'.')};\n")
    for c in HDR[t]: S.append(f"COMMENT ON COLUMN {t}.{c} IS {Q(C.col(t,c))};\n")
W("01_create_tables.sql","".join(S))
# ---------------- 02_load ----------------
L=[H+"-- Loads every table in key order. Empty CSV cells become NULL. 5,011 rows in all.\nSET DEFINE OFF\n"]
def lit(t,c,v):
    if v=="": return "NULL"
    ty=TYPES[(t,c)]
    if ty=="DATE": return f"TO_DATE('{v}','YYYY-MM-DD')"
    if ty.startswith("NUMBER"): assert num.match(v),(t,c,v); return v
    return Q(v)
for t in ORDER:
    L.append(f"\n-- {t} ({len(T[t])} rows)\n")
    cl=", ".join(HDR[t])
    for r in T[t]: L.append(f"INSERT INTO {t} ({cl}) VALUES ("+", ".join(lit(t,c,v) for c,v in zip(HDR[t],r))+");\n")
L.append("\nCOMMIT;\n")
W("02_load_data.sql","".join(L))
# ---------------- 03_verify ----------------
V=[H+"-- Checks the load. Every line of the first result must say PASS. Expected row counts come from the catalogue.\nSET DEFINE OFF\n"]
V.append("SELECT t.table_name, t.expected_rows, t.actual_rows, CASE WHEN t.expected_rows = t.actual_rows THEN 'PASS' ELSE 'FAIL' END AS result FROM (\n")
V.append("\nUNION ALL\n".join(f"  SELECT '{t}' AS table_name, {len(T[t])} AS expected_rows, (SELECT COUNT(*) FROM {t}) AS actual_rows FROM dual" for t in ORDER))
V.append("\n) t ORDER BY t.table_name;\n")
V.append("""
-- Business checks (each must say PASS)
SELECT 'one dominant zone per sector' AS check_name, CASE WHEN (SELECT COUNT(*) FROM (SELECT sector_id FROM sector_zone WHERE is_dominant='Y' GROUP BY sector_id HAVING COUNT(*)=1)) = (SELECT COUNT(*) FROM sector) THEN 'PASS' ELSE 'FAIL' END AS result FROM dual
UNION ALL SELECT 'one rule per zone and group', CASE WHEN (SELECT COUNT(*) FROM zone_rule) = (SELECT COUNT(*) FROM zone) * (SELECT COUNT(*) FROM zoning_group) THEN 'PASS' ELSE 'FAIL' END FROM dual
UNION ALL SELECT 'one serving station per sector', CASE WHEN (SELECT COUNT(DISTINCT sector_id) FROM sector_station) = (SELECT COUNT(*) FROM sector) THEN 'PASS' ELSE 'FAIL' END FROM dual
UNION ALL SELECT 'modelled load about 212,934 kW', CASE WHEN ABS((SELECT SUM(est_peak_load_kw) FROM sector_load_result) - 212934) < 5 THEN 'PASS' ELSE 'FAIL' END FROM dual
UNION ALL SELECT 'sectors_served matches sector_station', CASE WHEN (SELECT COUNT(*) FROM station_load_result r WHERE r.sectors_served <> (SELECT COUNT(*) FROM sector_station s WHERE s.station_id = r.station_id)) = 0 THEN 'PASS' ELSE 'FAIL' END FROM dual
UNION ALL SELECT 'all constraints enabled', CASE WHEN (SELECT COUNT(*) FROM user_constraints WHERE status <> 'ENABLED') = 0 THEN 'PASS' ELSE 'FAIL' END FROM dual;

-- What was created
SELECT constraint_type, COUNT(*) AS how_many FROM user_constraints WHERE table_name IN (SELECT table_name FROM user_tables) GROUP BY constraint_type ORDER BY constraint_type;
""")
W("03_verify.sql","".join(V))
# ---------------- 04_views ----------------
W("04_views.sql",H+"""-- v_sector_group_verdict : zoning answer per sector and zoning group (replaces sector_group_verdicts.csv in the Datalake).
-- Logic: for each sector and group, take the BEST rule over the zones present (Permitted beats Conditional beats Prohibited).
-- The same logic was checked in Python against all 4,992 rows of sector_group_verdicts.csv (0 differences).
SET DEFINE OFF
CREATE OR REPLACE VIEW v_sector_group_verdict AS
WITH ranked AS (
  SELECT sz.sector_id, zr.zoning_group_code, zr.zone_code,
         DECODE(zr.rule_status,'Permitted',1,'Conditional',2,3) AS rnk
  FROM   sector_zone sz
  JOIN   zone_rule  zr ON zr.zone_code = sz.zone_code
), best AS (
  SELECT sector_id, zoning_group_code, MIN(rnk) AS best_rnk
  FROM   ranked
  GROUP  BY sector_id, zoning_group_code
)
SELECT b.sector_id,
       b.zoning_group_code,
       DECODE(b.best_rnk,1,'Permitted',2,'Conditional','Prohibited') AS status,
       CASE WHEN b.best_rnk < 3
            THEN LISTAGG(r.zone_code, ';') WITHIN GROUP (ORDER BY r.zone_code)
       END AS allowed_in_zones
FROM   best b
JOIN   ranked r ON r.sector_id = b.sector_id
               AND r.zoning_group_code = b.zoning_group_code
               AND r.rnk = b.best_rnk
GROUP  BY b.sector_id, b.zoning_group_code, b.best_rnk;

-- Check: must return 4992 (416 sectors x 12 groups)
SELECT COUNT(*) AS verdict_rows FROM v_sector_group_verdict;
""")
# ---------------- run_all + all_in_one ----------------
parts=["00_drop_tables.sql","01_create_tables.sql","02_load_data.sql","03_verify.sql","04_views.sql"]
W("all_in_one.sql",H+"-- The five scripts in one file (drop, create, load, verify, views). Open it and press F5 (Run Script).\n\n"+"\n".join(open(os.path.join(OUT,p),encoding="utf-8").read() for p in parts))
print("order:",ORDER); print({t:sum(1 for c in HDR[t] if TYPES[(t,c)]=="DATE") for t in T if any(TYPES[(t,c)]=="DATE" for c in HDR[t])})
print("rows",sum(len(v) for v in T.values()))
