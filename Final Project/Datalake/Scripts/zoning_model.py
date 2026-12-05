"""
Zoning simulation (first version) - Rwanda outage-prevention advisor.
Run:  python3 zoning_model.py      (needs sector_load_estimate.csv and activities_all_1000.csv in the same folder)
Makes:
  activity_zoning_groups.csv   every activity assigned to one zoning group (keyword rules, reusable for the 1000 activities)
  zone_rules.csv               zone x group -> Permitted / Conditional / Prohibited, with the condition text
  sector_zoning_simulated.csv  the zones assumed present in each sector (SIMULATED from density class + a few named seeds)
  sector_group_verdicts.csv    the final zoning answer per sector and group (best status over the zones present)
Everything marked SIMULATED must be replaced by real zoning (NLA geodata.rw / Kigali zoning regulations) where you can get it.
"""
import csv, collections

# ---------------- zones ----------------
ZONES = {
 "R1":"Low-density residential / rural settlement", "R2":"Medium-low density residential", "R3":"Medium-density residential",
 "R4":"High-density residential", "C1A":"Mixed-use commercial, urban (C1A)", "C1B":"Mixed-use commercial, rural / peri-urban (C1B)", "C3":"City commercial (CBD)", "I1":"Light industrial",
 "I2":"General industrial", "PF":"Public facilities", "PA":"Public administration", "AG":"Agriculture / rural", "ENV":"Park, reserve or wetland buffer"}
GROUPS = ["home","home_business","commercial_small","commercial_large","agro_processing","industry_light","industry_heavy","extraction",
          "agriculture","institutional_core","institutional_other","utility_transport"]
P,C,X="Permitted","Conditional","Prohibited"
# (status, condition) ; anything not listed is Prohibited
RULES = {
 "R1":{"home":(P,""),"home_business":(C,"small scale, no noise or heavy machinery"),"commercial_small":(C,"neighbourhood scale only"),
       "institutional_core":(P,"schools, health, research (PF1/PF2) allowed in residential zones"),"institutional_other":(C,"PF3-PF5 need assessment"),
       "agriculture":(C,"small-scale only"),"utility_transport":(C,"needs permit")},
 "R2":{"home":(P,""),"home_business":(C,"small scale, no noise or heavy machinery"),"commercial_small":(C,"neighbourhood scale only"),
       "institutional_core":(P,"schools, health, research (PF1/PF2) allowed in residential zones"),"institutional_other":(C,"PF3-PF5 need assessment"),
       "agriculture":(C,"small-scale only"),"utility_transport":(C,"needs permit")},
 "R3":{"home":(P,""),"home_business":(P,"non-nuisance only"),"commercial_small":(C,"neighbourhood scale, ground floor"),
       "institutional_core":(P,"PF1/PF2 allowed in residential zones"),"institutional_other":(C,"PF3-PF5 need assessment"),"utility_transport":(C,"needs permit")},
 "R4":{"home":(P,""),"home_business":(P,"non-nuisance only"),"commercial_small":(P,"ground floor mixed use"),"commercial_large":(C,"size and traffic assessment"),
       "institutional_core":(P,"PF1/PF2 allowed in residential zones"),"institutional_other":(C,"PF3-PF5 need assessment"),"utility_transport":(C,"needs permit")},
 "C1A":{"home":(P,"upper floors"),"home_business":(P,""),"commercial_small":(P,""),"commercial_large":(P,""),"industry_light":(C,"clean light workshop only"),
       "institutional_core":(P,""),"institutional_other":(P,""),"utility_transport":(C,"needs permit")},
 "C1B":{"home":(P,""),"home_business":(P,""),"commercial_small":(P,""),"commercial_large":(C,"scale and traffic assessment, rural or peri-urban area"),
       "agro_processing":(C,"local produce"),"industry_light":(C,"clean light workshop only"),"institutional_core":(P,""),"institutional_other":(P,""),"utility_transport":(C,"needs permit")},
 "C3":{"home":(C,"upper floors only"),"home_business":(P,""),"commercial_small":(P,""),"commercial_large":(P,""),
       "institutional_core":(P,""),"institutional_other":(P,""),"utility_transport":(C,"needs permit")},
 "I1":{"commercial_small":(C,"support services for the zone"),"commercial_large":(C,"trade or wholesale linked to the zone"),"agro_processing":(P,""),
       "industry_light":(P,""),"industry_heavy":(X,"factories with pollution index above 20% not permitted in I1"),"utility_transport":(P,"")},
 "I2":{"commercial_small":(C,"support services for the zone"),"commercial_large":(C,"trade or wholesale linked to the zone"),"agro_processing":(P,""),
       "industry_light":(P,""),"industry_heavy":(C,"environmental impact assessment required"),"extraction":(C,"mineral licence and environmental impact assessment"),"utility_transport":(P,"")},
 "PF":{"commercial_small":(C,"ancillary to the facility"),"institutional_core":(P,""),"institutional_other":(P,""),"utility_transport":(C,"needs permit")},
 "PA":{"commercial_small":(C,"ancillary to the offices"),"institutional_core":(C,""),"institutional_other":(P,""),"utility_transport":(C,"needs permit")},
 "AG":{"agriculture":(P,""),"agro_processing":(C,"processing of local produce, near the source"),"extraction":(C,"mineral licence and environmental impact assessment"),"home":(C,"farm dwelling or planned settlement site"),
       "home_business":(C,"small scale"),"commercial_small":(C,"trading centre only"),"institutional_core":(C,"serves local community"),
       "institutional_other":(C,"serves local community"),"utility_transport":(C,"needs permit")},
 "ENV":{"agriculture":(C,"existing use only, protected area rules apply"),"utility_transport":(C,"environmental clearance required")},
}
# ---------------- activity -> group (keyword rules) ----------------
def group_of(a):
    cat,sub,scale,name=a["category"],a["subcategory"],a["scale"],a["activity_name"].lower()
    big = scale in ("Large","Very large")
    sl=sub.lower(); t=sl+" "+name
    has=lambda *w: any(x in t for x in w)
    # ---- rules added for activities A101-A1000 (free-text subcategories); first matching rule wins ----
    if cat=="Residential": return "home_business" if sub=="Home business" else "home"
    if has("brewery"): return "industry_heavy"
    if has("bakery","pastry","bread"): return "commercial_small"
    if has("heavy equipment maint","roadworthiness","meter testing","vehicle testing"): return "commercial_small" if scale in ("Small","Medium") else "commercial_large"
    if has("slaughter","meat processing","tannery","leather processing","battery recycling","plastic recycling","chemical manufacturing","cement","oil processing","smelt","refin","steel manufacturing","pharmaceutical manufacturing","paper production","rubber manufacturing","glass manufacturing","textile manufacturing"): return "industry_heavy"
    if has("mineral extraction","stone extraction","aggregate extraction","mine exploration","mining and quarry","quarry","mining support","mining maintenance"): return "extraction"
    if cat=="Agricultural":
        if has("electricity generation","water infrastructure","irrigation") and "farm" not in name: return "utility_transport"
        if has("post harvest","post-harvest","grain storage","dairy collection"): return "agro_processing"
        return "agriculture"
    if cat in ("Industrial",) and has("coffee processing","tea processing","dairy processing","grain processing","fish processing","food preservation","food packaging","feed manufacturing","agricultural processing","agro-processing","beverage processing","water bottling","food processing"):
        return "industry_light" if scale=="Very large" else "agro_processing"
    if has("electricity generation","electricity transmission","electricity distribution","electricity infrastructure","electricity monitoring","electricity maintenance","energy storage","energy regulation","water supply","water treatment","wastewater","water management","water services","waste management","transport infrastructure","public transport","road transport infrastructure","urban infrastructure","telecommunications infrastructure","broadcast infrastructure","internet infrastructure","network maintenance","network resilience","satellite","emergency communications","airport","aviation support","digital infrastructure"): return "utility_transport"
    if cat in ("Institutional","Public") and has("education","school","university","college","campus","hospital","clinic","health","maternity","diagnostic","medical","research","laborator","veterinary"): return "institutional_core"
    if cat in ("Institutional","Public") and has("government","judicial","election","records","library","security services","emergency services","community","offices","transport administration","public data","digital public","sports facilities","recreation facilities"): return "institutional_other"
    if cat=="Residential": return "home_business" if sub=="Home business" else "home"
    if "slaughter" in name or "meat processing" in name or "tannery" in name: return "industry_heavy"
    if sub in ("Agro-processing","Post-harvest"): return "agro_processing"
    if cat=="Agricultural": return "agriculture"
    if sub in ("Education","Health"): return "institutional_core"
    if sub=="Community" or name=="government office": return "institutional_other"
    if sub in ("Infrastructure","Transport","Utilities","Energy") or "telecom" in name: return "utility_transport"
    if sub=="Food processing": return "industry_heavy" if scale=="Very large" else ("industry_light" if big else "agro_processing")
    if sub=="Mining and quarrying": return "extraction"
    if sub in ("Construction materials","Chemicals","Paper","Fuel") and cat=="Industrial": return "industry_heavy"
    if sub=="Metal": return "industry_heavy" if big else "industry_light"
    if sub=="General manufacturing": return "industry_heavy" if scale=="Very large" else "industry_light"
    if cat=="Industrial": return "industry_light"
    if sub in ("Automotive","Logistics"): return "industry_light"
    if sub in ("Entertainment","Fuel"): return "commercial_large"
    return "commercial_large" if big else "commercial_small"

acts=list(csv.DictReader(open("activities_all_1000.csv",encoding="utf-8")))
with open("activity_zoning_groups.csv","w",newline="",encoding="utf-8") as f:
    w=csv.writer(f); w.writerow(["activity_id","activity_name","category","subcategory","scale","zoning_group","peak_kw"])
    for a in acts: a["group"]=group_of(a); w.writerow([a["activity_id"],a["activity_name"],a["category"],a["subcategory"],a["scale"],a["group"],a["peak_kw"]])
with open("zone_rules.csv","w",newline="",encoding="utf-8") as f:
    w=csv.writer(f); w.writerow(["zone_code","zone_name","zoning_group","status","condition","source"])
    for z,name in ZONES.items():
        for g in GROUPS:
            st,cond=RULES[z].get(g,(X,""))
            w.writerow([z,name,g,st,cond,"simulated from Kigali zoning structure; PF1/PF2 and I1 pollution-index rules from NLA zoning regulations reporting (2026)"])

# ---------------- sector zones ----------------
rows=list(csv.DictReader(open("sector_load_estimate.csv",encoding="utf-8")))
for r in rows: r["d"]=float(r["density_per_km2"]); r["a"]=float(r["area_km2"])
CBD={("Nyarugenge","Kigali"),("Nyarugenge","Nyarugenge"),("Nyarugenge","Muhima"),("Gasabo","Kimihurura"),("Gasabo","Kacyiru"),("Gasabo","Remera"),("Kicukiro","Kicukiro")}
SECOND={"Huye","Musanze","Rubavu","Rusizi","Muhanga","Nyagatare"}
INDUSTRIAL_SEED={("Kicukiro","Gikondo")}
LIGHT_SEED={("Gasabo","Bumbogo")}   # Kigali industrial phase 5: light industrial at Bumbogo near the Outer Ring Road (New Times coverage of the Kigali master plan)
INDUSTRIAL_DISTRICTS=SECOND|{"Rwamagana","Bugesera"}   # districts with industrial parks or special economic zones; town sector assumed
densest={}
for r in rows:
    if r["district"] not in densest or r["d"]>densest[r["district"]]["d"]: densest[r["district"]]=r
TOWN_OVERRIDE={"Huye":"Ngoma","Nyagatare":"Nyagatare"}   # manual fix: the densest-sector proxy picks the wrong sector for these two town districts
for r in rows:
    if TOWN_OVERRIDE.get(r["district"])==r["sector"]: densest[r["district"]]=r
for r in rows:
    kig=r["province"]=="City of Kigali"; z=[]; basis=["rule: "+r["class"]+" density"]
    if r["d"]<150 and r["a"]>100: z=["ENV","AG","PF"]; basis=["rule: very low density + large area (park or reserve likely)"]
    elif r["class"]=="urban": z=["R4","C1A","PF"] if kig else ["R3","C1A","PF"]
    elif r["class"]=="peri": z=["R2","R3","C1B","PF","AG"] if kig else ["R2","C1B","AG","PF"]
    else: z=["AG","R1","PF"]
    if (r["district"],r["sector"]) in CBD: z.insert(0,"C3"); basis.append("seed: central business area (name-based assumption)")
    if densest[r["district"]] is r: z.append("PA"); basis.append("rule: densest sector in district assumed to host district offices")
    if densest[r["district"]] is r and r["district"] in INDUSTRIAL_DISTRICTS: z+=["I1","I2"]; basis.append("rule: industrial-park district, town sector assumed to hold the industrial zone")
    if (r["district"],r["sector"]) in LIGHT_SEED: z.append("I1"); basis.append("seed: planned light industrial zone (Kigali master plan coverage)")
    if (r["district"],r["sector"]) in INDUSTRIAL_SEED: z+= ["I1","I2"]; basis.append("seed: known industrial park area (name-based assumption)")
    r["zones"]=z; r["basis"]="; ".join(basis)
    r["conf"]="low" if (not kig and r["class"]!="rural") or "seed" in r["basis"] else "medium" if kig else "low"
with open("sector_zoning_simulated.csv","w",newline="",encoding="utf-8") as f:
    w=csv.writer(f); w.writerow(["province","district","sector","class","density_per_km2","dominant_zone","zones_present","basis","source","confidence"])
    for r in rows: w.writerow([r["province"],r["district"],r["sector"],r["class"],round(r["d"]),r["zones"][0],";".join(r["zones"]),r["basis"],"SIMULATED",r["conf"]])
RANK={P:2,C:1,X:0}; verdict_counts=collections.defaultdict(collections.Counter)
with open("sector_group_verdicts.csv","w",newline="",encoding="utf-8") as f:
    w=csv.writer(f); w.writerow(["district","sector","zoning_group","status","allowed_in_zones","condition"])
    for r in rows:
        for g in GROUPS:
            best=max((RANK[RULES[z].get(g,(X,""))[0]] for z in r["zones"]))
            zs=[z for z in r["zones"] if RANK[RULES[z].get(g,(X,""))[0]]==best]
            st=[P,C,X][2-best] if False else {2:P,1:C,0:X}[best]
            cond="; ".join(sorted({RULES[z][g][1] for z in zs if g in RULES[z] and RULES[z][g][1]}))
            w.writerow([r["district"],r["sector"],g,st,";".join(zs) if best else "",cond]); verdict_counts[g][st]+=1
# ---------------- console report ----------------
gc=collections.Counter(a["group"] for a in acts); print("activities per group:",dict(gc))
for g in GROUPS:
    print(f"{g:20s} activities={gc[g]:>3} | sectors: Permitted={verdict_counts[g][P]:>3} Conditional={verdict_counts[g][C]:>3} Prohibited={verdict_counts[g][X]:>3}")
print("zone sets:",collections.Counter(tuple(r["zones"]) for r in rows).most_common(8))
