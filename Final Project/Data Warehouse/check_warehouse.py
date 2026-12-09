"""
check_warehouse.py - checks the Data Warehouse tables: row counts, primary keys, foreign keys and a few business rules.
Run: python3 check_warehouse.py <folder holding the 23 table .csv files>      (default: the current folder)
Reads only. Prints OK / PROBLEM lines and a summary. Run it again after any change to a table, and again after the tables are loaded
(export from the database and point it at the export) to prove the load kept every key.
"""
import csv, sys, os, glob, collections
D=sys.argv[1] if len(sys.argv)>1 else "."
T={os.path.basename(f)[:-4]:list(csv.DictReader(open(f,encoding="utf-8"))) for f in glob.glob(os.path.join(D,"*.csv"))}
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
bad=0
def say(ok,msg):
    global bad; print(("OK      " if ok else "PROBLEM ")+msg); bad+=0 if ok else 1
say(set(T)==set(PK),f"{len(T)} tables found, {len(PK)} expected"+("" if set(T)==set(PK) else f" (missing {sorted(set(PK)-set(T))}, extra {sorted(set(T)-set(PK))})"))
for t,k in PK.items():
    if t not in T: continue
    keys=[tuple(r[c] for c in k) for r in T[t]]
    say(len(keys)==len(set(keys)) and all(all(x) for x in keys),f"primary key {t}({', '.join(k)}): {len(keys)} rows, unique and not empty")
for t,c,p in FK:
    if t not in T or p not in T: continue
    pk=PK[p][0]; ok={r[pk] for r in T[p]}
    vals=[r[c] for r in T[t] if r[c]!=""]; miss=[v for v in vals if v not in ok]
    say(not miss,f"foreign key {t}.{c} -> {p}.{pk}: {len(vals)} values filled ({len(T[t])-len(vals)} empty), {len(miss)} not found"+(f" e.g. {miss[:3]}" if miss else ""))
# ---- business rules ----
R=lambda t:T.get(t,[])
say(len(R("zone_rule"))==len(R("zone"))*len(R("zoning_group")) and len({(r["zone_code"],r["zoning_group_code"]) for r in R("zone_rule")})==len(R("zone_rule")),"zone_rule has exactly one rule per zone and zoning group")
dom=collections.Counter(r["sector_id"] for r in R("sector_zone") if r["is_dominant"]=="Y")
say(len(dom)==len(R("sector")) and set(dom.values())=={1},"every sector has exactly one dominant zone")
say(all(any(z["sector_id"]==s["sector_id"] and z["zone_code"]==s["dominant_zone_code"] for z in R("sector_zone")) for s in R("sector_zoning")) if R("sector_zoning") else False,"dominant zone of sector_zoning is among the zones of sector_zone")
say(len(R("sector_station"))==len(R("sector")),"every sector has exactly one serving station")
say(all(float(a["min_kw"])<=float(a["typical_kw"])<=float(a["peak_kw"]) for a in R("activity")),"activity: min_kw <= typical_kw <= peak_kw in every row")
say(all(1<=float(a["hours_per_day"])<=24 for a in R("activity")),"activity: hours_per_day between 1 and 24")
say(abs(sum(float(r["est_peak_load_kw"]) for r in R("sector_load_result"))-212934)<5,"sector_load_result: modelled peak adds up to about 212,934 kW (185.16 MW x 1.15)")
sp={}
for r in R("sector_station"): sp[r["station_id"]]=sp.get(r["station_id"],0)+1
say(all(int(r["sectors_served"])==sp.get(r["station_id"],0) for r in R("station_load_result")),"station_load_result.sectors_served equals the sector_station count per station")
say(len(R("project_capacity"))>0 and sum(r["needs_page_check"]=="Y" for r in R("project_capacity"))==1,"project_capacity: exactly 1 value still waits for a page check (P030, 4.5 MVA)")
print("\nSUMMARY:", "ALL CHECKS PASSED" if bad==0 else f"{bad} PROBLEM(S)")
sys.exit(1 if bad else 0)
