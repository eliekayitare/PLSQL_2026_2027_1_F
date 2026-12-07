"""
clean_locations_grid.py - cleaning step 2: builds DISTRICT, SECTOR, SECTOR_LOAD_RESULT, STATION, STATION_ALIAS, GRID_LINE, SECTOR_STATION.
Run: python3 clean_locations_grid.py
Needs (same folder): sector_station_map_raw.txt, sector_load_estimate.csv, grid_nodes_coords_raw.txt, grid_lines_raw.txt,
                     main.xlsx (NISR PHC5 Main Indicators), adm3.geojson, geoBoundaries-RWA-ADM2_simplified.geojson
Rule: no measured value is changed. Names are matched to ids; the 4 spelling variants of one station are merged and logged.
"""
import csv, json, re, unicodedata, collections, openpyxl
from shapely.geometry import shape, Point
def norm(s): return re.sub(r"[^a-z]","",unicodedata.normalize("NFKD",s).encode("ascii","ignore").decode().lower())
log=[]; W=lambda n,h,rows: csv.writer(open(n,"w",newline="",encoding="utf-8")).writerows([h]+rows)
ALIAS={"RUZIZI I&II (line7)":"RUSIZI I&II","RUZIZI II":"RUSIZI I&II","RUZIZI I":"RUSIZI I&II","RUZUZI I & II":"RUSIZI I&II"}
CANON=lambda n: ALIAS.get(n.strip(),n.strip())
PLANTS={"NTARUKA","MUKUNGWA","RUSIZI I&II","MULINDI","GIHIRAI"}   # as used by the model; RUSOMOFALLS added below (planned plant)
CURRENT={"RUHENGERI":"Musanze","GISENYI":"Rubavu","GIKONGORO":"Nyamagabe","BUTARE":"Huye","BYUMBA":"Gicumbi"}

# ---------------- stations ----------------
raw_nodes=[]
for ln in open("grid_nodes_coords_raw.txt",encoding="utf-8").read().splitlines()[2:]:
    f=[x.strip() for x in ln.split(" | ")]
    if len(f)>=6: raw_nodes.append(dict(name=f[0],lon=f[1],lat=f[2],status=f[3],scope=f[4],conf=f[5],how=f[6] if len(f)>6 else "",ctry=f[7] if len(f)>7 else ""))
lines=[]
for ln in open("grid_lines_raw.txt",encoding="utf-8").read().splitlines():
    if not re.match(r"\d+ \| ",ln): continue
    f=[x.strip() for x in re.split(r"\s*\|\s*",ln)]
    ft,ends,kv,st,src,prj,a,b,vx=f[:9]
    fr,to=[x.strip() for x in ends.split("->")]
    lines.append(dict(id=int(ft),fr=fr,to=to,kv=int(kv),status=st,src=src,prj=prj,a=a,b=b,vx=int(vx)))
assert len(lines)==38
maxkv=collections.defaultdict(int)
for l in lines:
    if l["status"]=="Existing":
        for e in (l["fr"],l["to"]):
            if e: maxkv[CANON(e)]=max(maxkv[CANON(e)],l["kv"])
st={}; alias_rows=[]
for n in raw_nodes:
    c=CANON(n["name"])
    if c!=n["name"]: alias_rows.append((n["name"],c,"spelling variant on the source map, merged")); log.append(f'station "{n["name"]}" merged into "{c}" (same site)')
    if c in st: continue
    ctry=next((c for c in ("Burundi","DR Congo","Uganda") if n["ctry"].startswith(c)),"Rwanda")
    typ="external node" if n["scope"].startswith("foreign") else ("plant" if (c in PLANTS or c=="RUSOMOFALLS") else "substation")
    st[c]=dict(name=c,type=typ,country=ctry,status="Planned" if "Planned" in n["status"] and "Existing" not in n["status"] else n["status"],
               lon=n["lon"],lat=n["lat"],kv=maxkv[c] or "",conf=n["conf"],note=n["how"],cur=CURRENT.get(c,""))
for a in set(CANON(e) for l in lines for e in (l["fr"],l["to"]) if e):
    assert a in st,("line end without a node",a)
log.append('station name "RUZUZI I & II" (line list only) merged into "RUSIZI I&II"')
log.append('station RUSOMOFALLS typed as "plant" (planned hydropower site); the model had not listed it among plants because it is planned')
order=sorted(st); sid={n:i+1 for i,n in enumerate(order)}
W("station.csv","station_id,station_name,station_type,country,station_status,lon,lat,highest_kv_existing,position_confidence,position_note,current_place_name,source_tag".split(","),
  [[sid[n],n,s["type"],s["country"],s["status"],s["lon"],s["lat"],s["kv"],s["conf"],s["note"],s["cur"],"DERIVED from 2004 line geometry"] for n,s in ((n,st[n]) for n in order)])
alias_rows.append(("RUZUZI I & II","RUSIZI I&II","spelling variant used in the line list (feature 7), merged"))
alias_all=[(n,n,"canonical name") for n in order]+alias_rows
W("station_alias.csv",["alias_name","station_id","reason"],[[a,sid[c],r] for a,c,r in alias_all])
# ---------------- grid lines ----------------
KAB={19,20,21,22}
def grp(l): return "KABARONDO-NYAGATARE 30kV (one line in 4 pieces)" if l["id"] in KAB else ""
W("grid_line.csv","line_id,from_station_id,to_station_id,voltage_kv,line_status,source_note,project_name,start_lon,start_lat,end_lon,end_lat,vertex_count,line_group,note".split(","),
  [[l["id"],sid[CANON(l["fr"])] if l["fr"] else "",sid[CANON(l["to"])] if l["to"] else "",l["kv"],l["status"],l["src"],l["prj"],*l["a"].split(","),*l["b"].split(","),l["vx"],grp(l),
    "from-station not named on the source map" if not l["fr"] else ""] for l in sorted(lines,key=lambda x:x["id"])])
if any(not l["fr"] for l in lines): log.append("grid line 5: from-station blank on the source map, left empty")
# ---------------- districts ----------------
sle=list(csv.DictReader(open("sector_load_estimate.csv",encoding="utf-8")))
wb=openpyxl.load_workbook("main.xlsx",read_only=True,data_only=True)
def table(sheet,col,names):
    out={}
    for r in wb[sheet].iter_rows(min_row=3,values_only=True):
        if isinstance(r[1],str) and norm(r[1]) in names and isinstance(r[col],(int,float)): out[norm(r[1])]=r[col]
    return out
dist={}
for r in sle: dist.setdefault(r["district"],r["province"])
dn={norm(d) for d in dist}; hh=table("Table 60",2,dn); reg=table("Table 75",3,dn); assert len(hh)==30 and len(reg)==30
adm2={norm(re.sub(r"\s*district$","",f["properties"]["shapeName"],flags=re.I)):f["properties"]["shapeID"] for f in json.load(open("geoBoundaries-RWA-ADM2_simplified.geojson"))["features"]}
miss=[d for d in dist if norm(d) not in adm2]; assert not miss,miss
did={d:i+1 for i,d in enumerate(sorted(dist))}
W("district.csv","district_id,district_name,province,mean_household_size,reg_electricity_share_pct,boundary_id_adm2,source_tag".split(","),
  [[did[d],d,dist[d],hh[norm(d)],reg[norm(d)],adm2[norm(d)],"SOURCE NISR PHC5 2022 Tables 60 and 75; geoBoundaries"] for d in sorted(dist)])
# ---------------- sectors ----------------
rawmap={}
for ln in open("sector_station_map_raw.txt",encoding="utf-8").read().splitlines()[3:]:
    f=[x.strip() for x in ln.split(" | ")]
    if len(f)>=14: rawmap[(f[1],f[2])]=f
polys=[(f["properties"]["shapeID"],shape(f["geometry"])) for f in json.load(open("adm3.geojson"))["features"]]
keys=sorted((r["district"],r["sector"]) for r in sle); assert len(set(keys))==416==len(rawmap)
secid={k:i+1 for i,k in enumerate(keys)}
byk={(r["district"],r["sector"]):r for r in sle}
srows=[];lrows=[];ssrows=[];mism=[]
for k in keys:
    r=byk[k]; m=rawmap[k]; pt=Point(float(m[4]),float(m[5]))
    b=next((i for i,g in polys if g.contains(pt)),None) or min(polys,key=lambda p:p[1].distance(pt))[0]
    srows.append([secid[k],did[k[0]],k[1],r["population"],r["area_km2"],r["density_per_km2"],r["class"],m[4],m[5],b,"SOURCE population/area/boundary; DERIVED density and class"])
    lrows.append([secid[k],1,r["households"],r["grid_connection_rate"],r["connected_households"],r["est_peak_load_kw"],"SIMULATED"])
    s1=CANON(r["station"]); s2=CANON(m[8]) if m[8] else ""
    if CANON(m[6])!=s1: mism.append((k,m[6],s1))
    ssrows.append([secid[k],sid[s1],r["km_to_station"],sid[s2] if s2 in sid else "",m[9],m[10],m[11],m[12],m[13],"DERIVED nearest station by straight distance"])
W("sector.csv","sector_id,district_id,sector_name,population,area_km2,density_per_km2,density_class,rep_lon,rep_lat,boundary_id_adm3,source_tag".split(","),srows)
W("sector_load_result.csv","sector_id,run_id,households,grid_connection_rate,connected_households,est_peak_load_kw,source_tag".split(","),lrows)
W("sector_station.csv","sector_id,station_id,km_to_station,second_station_id,km_to_second,nearest_line_km,nearest_line_voltage_kv,nearest_line_name,name_match,basis".split(","),ssrows)
if mism: log.append(f"{len(mism)} sectors: nearest node in the raw map differs from the model's station: {mism[:5]}")
open("locations_grid_cleaning_log.txt","w",encoding="utf-8").write("\n".join(log)+"\n")
print(len(order),"stations;",len(alias_rows),"aliases;",len(lines),"lines;",len(dist),"districts;",len(keys),"sectors; mismatches",len(mism))