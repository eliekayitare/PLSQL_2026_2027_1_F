"""
clean_zoning.py - cleaning step 3: builds ZONE, ZONE_RULE, SECTOR_ZONING, SECTOR_ZONE and checks the verdict view logic.
Run: python3 clean_zoning.py
Needs (same folder): zone_rules.csv, sector_zoning_simulated.csv, sector_group_verdicts.csv (for the check only),
                     sector.csv and district.csv (from clean_locations_grid.py)
Rule: no rule or zone value is changed. Zones list is split into rows; ids are added; every record keeps a source tag.
"""
import csv, collections
R=lambda f:list(csv.DictReader(open(f,encoding="utf-8")))
def W(n,h,rows): csv.writer(open(n,"w",newline="",encoding="utf-8")).writerows([h]+rows)
Z=R("zone_rules.csv"); SZ=R("sector_zoning_simulated.csv"); SEC=R("sector.csv"); DIS=R("district.csv")
dname={d["district_id"]:d["district_name"] for d in DIS}
sid={(dname[s["district_id"]],s["sector_name"]):s["sector_id"] for s in SEC}
FAMILY={"R":"residential","C":"commercial","I":"industrial","P":"public","A":"agricultural","E":"environmental"}
zones={}
for r in Z: zones.setdefault(r["zone_code"],r["zone_name"])
W("zone.csv",["zone_code","zone_name","zone_family","source_tag"],[[c,n,FAMILY[c[0]],"SIMULATED"] for c,n in sorted(zones.items())])
def evidence(r):
    c=r["condition"]
    return "REPORTED_SECONDARY" if ("PF1/PF2" in c or "PF3-PF5" in c or "pollution index" in c) else "SIMULATED"
W("zone_rule.csv",["rule_id","zone_code","zoning_group_code","rule_status","condition_text","evidence_level","source_note"],
  [[i,r["zone_code"],r["zoning_group"],r["status"],r["condition"],evidence(r),r["source"]] for i,r in enumerate(Z,1)])
rows=[];links=[]
for r in SZ:
    k=sid[(r["district"],r["sector"])]
    rows.append([k,r["dominant_zone"],r["basis"],r["confidence"],r["source"]])
    for z in r["zones_present"].split(";"): links.append([k,z,"Y" if z==r["dominant_zone"] else "N"])
rows.sort(key=lambda x:int(x[0])); links.sort(key=lambda x:(int(x[0]),x[1]))
W("sector_zoning.csv",["sector_id","dominant_zone_code","basis","confidence","source_tag"],rows)
W("sector_zone.csv",["sector_id","zone_code","is_dominant"],links)
# ---- check: the view logic (best status over the zones present) must reproduce sector_group_verdicts.csv ----
RANK={"Permitted":1,"Conditional":2,"Prohibited":3}
rule={(r["zone_code"],r["zoning_group"]):r for r in Z}; groups=sorted({r["zoning_group"] for r in Z})
zs=collections.defaultdict(list)
for k,z,_ in links: zs[k].append(z)
old={(r["district"],r["sector"],r["zoning_group"]):r for r in R("sector_group_verdicts.csv")}
bad=0
for (d,s),k in sid.items():
    for g in groups:
        best=min(RANK[rule[(z,g)]["status"]] for z in zs[k]); st=[x for x in RANK if RANK[x]==best][0]
        zl=sorted(z for z in zs[k] if rule[(z,g)]["status"]==st) if st!="Prohibited" else []
        o=old[(d,s,g)]
        if o["status"]!=st or sorted(o["allowed_in_zones"].split(";") if o["allowed_in_zones"] else [])!=zl: bad+=1
print("zones",len(zones),"rules",len(Z),"sector_zoning",len(rows),"sector_zone",len(links),"| verdict mismatches",bad,"of",len(sid)*len(groups))