"""
Station headroom model (first version) - Rwanda outage-prevention advisor.

Put these files in the same folder and run:  python3 headroom_model.py
  sector_station_map_raw.txt        sector rows with population + coordinates
  grid_nodes_coords_raw.txt         grid node coordinates
  grid.geojson                      the 38 transmission line features (2004 network, the exported GeoJSON)
  main.xlsx                         NISR PHC5-2022 Main Indicators workbook (tables 60 and 75)
  adm3.geojson                      geoBoundaries RWA ADM3 sector polygons (for density)
  activities_all_1000.csv    the activities list
Needs: pip install shapely openpyxl
Outputs: sector_load_estimate.csv, station_headroom.csv
Every number marked ASSUMPTION is a simulation choice, change it in PARAMS and rerun.
"""
import csv, json, math, re, unicodedata, collections, openpyxl
from shapely.geometry import shape, Point

# ======================= PARAMS (edit me) =======================
PARAMS = dict(
    national_peak_mw      = 185.16,  # RURA system peak, Q4 2022 (verify against the RURA statistics report)
    diversity_factor      = 1.15,    # ASSUMPTION: sum of station peaks vs coincident national peak
    # sector class by population density (people per km2)
    urban_density_min     = 1500,    # ASSUMPTION
    periurban_density_min = 500,     # ASSUMPTION (national average density is about 503)
    # relative grid connection rate by class (re-normalised inside each district to the real REG share)
    conn_factor    = dict(urban=1.5, peri=1.0, rural=0.6),   # ASSUMPTION
    # relative peak demand per connected household
    demand_factor  = dict(urban=1.0, peri=0.6, rural=0.35),  # ASSUMPTION
    # shops, offices, small industry as a multiple of household load (national energy shares: residential 21.6%, commercial 32.4%)
    nonres_factor  = dict(urban=1.5, peri=0.8, rural=0.3),   # ASSUMPTION
    max_connection = 0.98,
    # station capacity
    line_rating_mw = {30:10, 70:35, 110:80, 220:250},        # ASSUMPTION: transfer capability per line by voltage class
    planning_reserve = 1.5,          # ASSUMPTION: rated capacity = reserve x load (about 65% loading at peak)
    topology_weight  = 0.4,          # ASSUMPTION: 0 = capacity follows demand only, 1 = follows the 2004 line map only
    usable_fraction  = 0.8,          # safety margin: only 80% of rated capacity is counted as usable
    single_customer_share = 0.5,     # one new customer may take at most half of the station headroom
)
ALIAS = {"RUZIZI I&II (line7)":"RUSIZI I&II","RUZIZI II":"RUSIZI I&II","RUZIZI I":"RUSIZI I&II","RUZUZI I & II":"RUSIZI I&II"}
PLANTS = {"NTARUKA","MUKUNGWA","RUSIZI I&II","MULINDI","GIHIRAI"}   # generation sites
# =================================================================
P = PARAMS; K = 111.19
def norm(s): return re.sub(r"[^a-z]","",unicodedata.normalize("NFKD",s).encode("ascii","ignore").decode().lower())
def cls(d): return "urban" if d>=P["urban_density_min"] else ("peri" if d>=P["periurban_density_min"] else "rural")

# ---- sectors (from the mapping file) ----
secs=[]
for ln in open("sector_station_map_raw.txt",encoding="utf-8").read().splitlines()[3:]:
    f=[x.strip() for x in ln.split(" | ")]
    if len(f)<14: continue
    secs.append(dict(prov=f[0],district=f[1],sector=f[2],pop=int(f[3]),lon=float(f[4]),lat=float(f[5])))
# ---- density from polygons ----
polys=[shape(ft["geometry"]) for ft in json.load(open("adm3.geojson"))["features"]]
cosl=math.cos(math.radians(-2.0))
def area_km2(g):
    import shapely
    return shapely.transform(g,lambda a:a*[K*cosl,K]).area
areas=[area_km2(g) for g in polys]
for s in secs:
    pt=Point(s["lon"],s["lat"]); i=next((j for j,g in enumerate(polys) if g.contains(pt)),None)
    if i is None: i=min(range(len(polys)),key=lambda j:polys[j].distance(pt))
    s["area"]=areas[i]; s["density"]=s["pop"]/s["area"]; s["cls"]=cls(s["density"])
# ---- district tables ----
wb=openpyxl.load_workbook("main.xlsx",read_only=True,data_only=True)
dn={norm(d) for d in {s["district"] for s in secs}}
def table(sheet,col):
    out={}
    for r in wb[sheet].iter_rows(min_row=3,values_only=True):
        if isinstance(r[1],str) and norm(r[1]) in dn and isinstance(r[col],(int,float)): out[norm(r[1])]=r[col]
    return out
hhsize=table("Table 60",2); reg=table("Table 75",3)   # col 3 = "Electricity from REG" (col 2 is the 100% total)
assert len(hhsize)==30 and len(reg)==30,(len(hhsize),len(reg))
# ---- households and connection ----
for s in secs:
    s["hh"]=s["pop"]/hhsize[norm(s["district"])]
byd=collections.defaultdict(list)
for s in secs: byd[norm(s["district"])].append(s)
for d,lst in byd.items():
    target=reg[d]/100*sum(s["hh"] for s in lst)
    raw=sum(P["conn_factor"][s["cls"]]*s["hh"] for s in lst); k=target/raw
    for s in lst: s["conn"]=min(P["max_connection"],k*P["conn_factor"][s["cls"]])
for s in secs:
    s["conn_hh"]=s["hh"]*s["conn"]
    s["w"]=s["conn_hh"]*P["demand_factor"][s["cls"]]*(1+P["nonres_factor"][s["cls"]])
target_kw=P["national_peak_mw"]*1000*P["diversity_factor"]; scale=target_kw/sum(s["w"] for s in secs)
for s in secs: s["kw"]=s["w"]*scale
# ---- nodes ----
nodes={}
for ln in open("grid_nodes_coords_raw.txt",encoding="utf-8").read().splitlines()[2:]:
    f=[x.strip() for x in ln.split(" | ")]
    if len(f)>=6 and f[4]=="rwanda": nodes[ALIAS.get(f[0],f[0])]=(float(f[1]),float(f[2]),f[5])
nodes["RUSIZI I&II"]=(nodes["RUSIZI I&II"][0],nodes["RUSIZI I&II"][1],"medium")
# ---- line-based capacity weight ----
grid=json.load(open("grid.geojson"))["features"]; seen=set(); tw=collections.defaultdict(float); maxkv=collections.defaultdict(int); lines_at=collections.defaultdict(set)
for ft in grid:
    p=ft["properties"]
    if p["STATUS"]!="Existing" or p["SOURCES"].startswith("Burundi"): continue
    a=ALIAS.get(p["FROM_NM"].strip(),p["FROM_NM"].strip()); b=ALIAS.get(p["TO_NM"].strip(),p["TO_NM"].strip())
    if "BUKAVU" in (a,b): continue
    key=(a,b,p["VOLTAGE_KV"])
    if key in seen: continue
    seen.add(key)
    for n in (a,b):
        if n in nodes:
            tw[n]+=0.5*P["line_rating_mw"][p["VOLTAGE_KV"]]; maxkv[n]=max(maxkv[n],p["VOLTAGE_KV"]); lines_at[n].add(key)
# ---- assign sectors to nearest usable node ----
def hav(x1,y1,x2,y2):
    r=math.pi/180; a=math.sin((y2-y1)*r/2)**2+math.cos(y1*r)*math.cos(y2*r)*math.sin((x2-x1)*r/2)**2
    return 12742*math.asin(math.sqrt(a))
for s in secs:
    d,n=min((hav(s["lon"],s["lat"],x,y),n) for n,(x,y,_) in nodes.items()); s["node"]=n; s["km"]=d
load=collections.defaultdict(float); popn=collections.defaultdict(int); cnt=collections.Counter()
for s in secs: load[s["node"]]+=s["kw"]; popn[s["node"]]+=s["pop"]; cnt[s["node"]]+=1
Ltot=sum(load.values()); Ttot=sum(tw[n] for n in nodes)
acts=list(csv.DictReader(open("activities_all_1000.csv",encoding="utf-8")))
for a in acts: a["peak"]=float(a["peak_kw"])
rows=[]
for n,(x,y,conf) in nodes.items():
    share=(1-P["topology_weight"])*(load[n]/Ltot)+P["topology_weight"]*(tw[n]/Ttot)
    rated=share*Ltot*P["planning_reserve"]          # kW
    usable=rated*P["usable_fraction"]; head=usable-load[n]
    util=load[n]/rated if rated else 9
    status="OVER" if head<0 else ("RED" if util>0.8 else ("AMBER" if util>0.55 else "GREEN"))
    safe=max(0,head*P["single_customer_share"])
    fits=[a for a in acts if a["peak"]<=safe]
    big=max(fits,key=lambda a:a["peak"]) if fits else None
    kmmed=sorted(s["km"] for s in secs if s["node"]==n)
    conf_note="low" if (conf=="low" or maxkv[n]==0) else ("medium" if cnt[n]>0 and kmmed[len(kmmed)//2]>25 else "medium")
    rows.append(dict(station=n,type="plant" if n in PLANTS else "substation",lon=x,lat=y,highest_kv=maxkv[n] or "",lines=len(lines_at[n]),
        sectors=cnt[n],population=popn[n],est_peak_load_kw=round(load[n]),est_rated_kw=round(rated),usable_kw=round(usable),
        headroom_kw=round(head),loading_pct=round(util*100,1),status=status,safe_single_load_kw=round(safe),
        activities_that_fit_of_1000=len(fits),largest_fitting_activity=(big["activity_name"]+" ("+big["peak_kw"]+" kW)") if big else "none",
        median_sector_km=round(kmmed[len(kmmed)//2],1) if kmmed else "",position_confidence=conf))
rows.sort(key=lambda r:r["headroom_kw"])
with open("station_headroom.csv","w",newline="",encoding="utf-8") as f:
    w=csv.DictWriter(f,fieldnames=list(rows[0])); w.writeheader(); w.writerows(rows)
st={r["station"]:r for r in rows}
with open("sector_load_estimate.csv","w",newline="",encoding="utf-8") as f:
    w=csv.writer(f); w.writerow("province,district,sector,population,area_km2,density_per_km2,class,households,grid_connection_rate,connected_households,est_peak_load_kw,station,km_to_station,station_status,station_headroom_kw".split(","))
    for s in secs: w.writerow([s["prov"],s["district"],s["sector"],s["pop"],round(s["area"],1),round(s["density"]),s["cls"],round(s["hh"]),round(s["conn"],3),round(s["conn_hh"]),round(s["kw"],1),s["node"],round(s["km"],1),st[s["node"]]["status"],st[s["node"]]["headroom_kw"]])
# ---- console summary ----
print("sectors",len(secs),"| pop",sum(s["pop"] for s in secs),"| classes",collections.Counter(s["cls"] for s in secs))
print("total est load MW",round(Ltot/1000,1),"(target",round(target_kw/1000,1),")")
natconn=sum(s["conn_hh"] for s in secs)/sum(s["hh"] for s in secs); print("national connection rate",round(natconn*100,1),"% (census REG lighting share: 47%)")
print("status counts",collections.Counter(r["status"] for r in rows))
for r in rows: print(f'{r["station"]:12s} {r["status"]:5s} load={r["est_peak_load_kw"]:>7} rated={r["est_rated_kw"]:>7} head={r["headroom_kw"]:>7} load%={r["loading_pct"]:>6} sec={r["sectors"]:>3} kv={r["highest_kv"]}')
