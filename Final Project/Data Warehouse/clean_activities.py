"""
clean_activities.py - cleaning step 1: builds the normalised ACTIVITY tables from the two warehouse files.
Run:  python3 clean_activities.py     (needs activities_all_1000.csv and activity_zoning_groups.csv in the same folder)
Writes: activity.csv, activity_category.csv, activity_subcategory.csv, activity_scale.csv, zoning_group.csv, activity_cleaning_log.txt
Rule used: no numeric value is changed. Only structure (lookups, ids, one merged table) and two spelling variants are changed.
"""
import csv, collections
A=list(csv.DictReader(open("activities_all_1000.csv",encoding="utf-8")))
G={r["activity_id"]:r["zoning_group"] for r in csv.DictReader(open("activity_zoning_groups.csv",encoding="utf-8"))}
log=[]
CAT={"Residential":"RES","Commercial":"COM","Industrial":"IND","Agricultural":"AGR","Institutional":"INS","Public":"PUB"}
SPELL={"Food service":"Food services","Personal service":"Personal services"}   # same meaning, singular vs plural
SCALE={"Small":"S","Medium":"M","Large":"L","Very large":"XL"}
GROUPS=[("home","Ordinary dwelling and household use"),("home_business","Small business run from a home"),
("commercial_small","Small shop, office or service"),("commercial_large","Large commercial building, mall, hotel, big service site"),
("agro_processing","Processing of farm produce (coffee, milk, grain, fish, beverages)"),("industry_light","Manufacturing and workshops with low pollution"),
("industry_heavy","Heavy or polluting industry (cement, chemicals, metal, tanneries, recycling)"),("extraction","Mining and quarrying"),
("agriculture","Crop and livestock farming, irrigation farms"),("institutional_core","Schools, universities, hospitals, clinics, laboratories"),
("institutional_other","Government, courts, police, sports, community buildings"),("utility_transport","Power, water, telecom, transport and data infrastructure")]
sub={}
for a in A:
    s=SPELL.get(a["subcategory"],a["subcategory"])
    if s!=a["subcategory"]: log.append(f'{a["activity_id"]}: subcategory "{a["subcategory"]}" -> "{s}"')
    a["subcategory"]=s
    sub.setdefault((CAT[a["category"]],s),None)
for i,k in enumerate(sorted(sub),1): sub[k]=i
with open("activity_category.csv","w",newline="",encoding="utf-8") as f:
    w=csv.writer(f); w.writerow(["category_code","category_name"]); [w.writerow([v,k]) for k,v in CAT.items()]
with open("activity_subcategory.csv","w",newline="",encoding="utf-8") as f:
    w=csv.writer(f); w.writerow(["subcategory_id","category_code","subcategory_name"]); [w.writerow([i,c,s]) for (c,s),i in sorted(sub.items(),key=lambda x:x[1])]
rng=collections.defaultdict(list)
for a in A: rng[a["scale"]].append(float(a["peak_kw"]))
with open("activity_scale.csv","w",newline="",encoding="utf-8") as f:
    w=csv.writer(f); w.writerow(["scale_code","scale_name","observed_min_peak_kw","observed_max_peak_kw","activity_count"])
    for k,c in SCALE.items(): w.writerow([c,k,min(rng[k]),max(rng[k]),len(rng[k])])
with open("zoning_group.csv","w",newline="",encoding="utf-8") as f:
    w=csv.writer(f); w.writerow(["zoning_group_code","description","source_tag"]); [w.writerow([c,d,"SIMULATED"]) for c,d in GROUPS]
with open("activity.csv","w",newline="",encoding="utf-8") as f:
    w=csv.writer(f); w.writerow(["activity_id","activity_name","category_code","subcategory_id","scale_code","min_kw","typical_kw","peak_kw","phase","hours_per_day","load_profile","zoning_group_code","notes","source_tag"])
    for a in A:
        w.writerow([a["activity_id"],a["activity_name"],CAT[a["category"]],sub[(CAT[a["category"]],a["subcategory"])],SCALE[a["scale"]],
                    a["min_kw"],a["typical_kw"],a["peak_kw"],a["phase"],a["hours_per_day"],a["load_profile"],G[a["activity_id"]],a["notes"],"SIMULATED"])
open("activity_cleaning_log.txt","w",encoding="utf-8").write("\n".join(log)+"\n")
print(len(A),"activities;",len(sub),"subcategories;",len(log),"value changes")