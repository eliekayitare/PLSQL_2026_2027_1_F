"""
clean_reg_projects.py - cleaning step 5: splits reg_projects.txt into REG_PROJECT, PROJECT_LINE, PROJECT_CAPACITY, PROJECT_OUTPUT.
Run: python3 clean_reg_projects.py [as_of_date]      (default as-of date 2026-12-08, used only for the stale-status flag)
Needs (same folder): reg_projects.txt
Rules: no number is invented or calculated. A value gets a meaning only when the project's own scope_summary text states it;
       otherwise meaning = NOT STATED and needs_page_check = Y. Page-check lines from the extraction AI (reg_page_checks_2026-12-08.txt) are marked evidence = page check 2026-12-08. 'unknown' becomes an empty cell. Damaged characters are repaired only
       where the source file name or the sentence makes the original certain (listed in reg_projects_cleaning_log.txt).
"""
import csv, re, sys
ASOF=sys.argv[1] if len(sys.argv)>1 else "2026-12-08"
rows=[dict(zip(h,r)) for h,r in [(None,None)] if False]
lines=[l for l in open("reg_projects.txt",encoding="utf-8").read().splitlines() if l.startswith("P0")]
H=open("reg_projects.txt",encoding="utf-8").read().splitlines()[0].split("|")
P=[dict(zip(H,l.split("|"))) for l in lines]; assert len(P)==38
def W(n,h,rows): csv.writer(open(n,"w",newline="",encoding="utf-8")).writerows([h]+rows)
log=[]; U=lambda v:"" if v=="unknown" else v
TYPE={**{f"P{i:03d}":"transmission_line" for i in range(1,16)},**{k:"generation_plant" for k in("P018","P019","P024","P031","P032","P034","P035","P038")},
      **{f"P{i:03d}":"network_works" for i in range(25,31)},**{k:"access_programme" for k in("P016","P017","P020","P021","P022","P023","P033","P036","P037")}}
assert set(TYPE)=={p["project_id"] for p in P}
# ---- repairs of damaged characters (certain cases only) ----
FIX={("P004","project_name"):("Ntendezi�Bugarama","Ntendezi-Bugarama","source file name is ntendezi-bugarama"),
     ("P016","project_name"):("N� 4651","N° 4651","credit number sign; file name is ...cr-n-4651-rw"),
     ("P017","project_name"):("N�1293P�","N°1293P","file name is ...n-1293p; the trailing damaged character was dropped"),
     ("P032","geographic_coverage"):("Nyabarongo � II","Nyabarongo - II","dash")}
SLOGAN="Powering Rwanda"
for p in P:
    for (pid,col),(old,new,why) in FIX.items():
        if p["project_id"]==pid and old in p[col]: p[col]=p[col].replace(old,new); log.append(f"{pid} {col}: damaged character repaired ({why})")
    if p["geographic_coverage"].startswith(SLOGAN):
        p["geographic_coverage"]=""; log.append(f'{p["project_id"]} geographic_coverage: website slogan, not a place -> emptied')
    for k,v in p.items():
        if "�" in v: log.append(f'{p["project_id"]} {k}: damaged character left as is (meaning not certain)')
# ---- REG_PROJECT ----
out=[]; stale=0
for p in P:
    st=p["status"]; isstale=st in("Ongoing","Planned") and p["closure_date"]<ASOF; stale+=isstale
    out.append([p["project_id"],p["project_name"],TYPE[p["project_id"]],p["category"],p["donor_funder"],p["effectiveness_date"],p["closure_date"],st,
                "closure date passed but status not Completed (as of "+ASOF+")" if isstale else "",p["scope_summary"],p["geographic_coverage"],p["source_file"],"SOURCE reg.rw page, AI-extracted"])
W("reg_project.csv","project_id,project_name,project_type,category_raw,donor_funder_raw,effectiveness_date,closure_date,status_raw,status_flag,scope_summary,geographic_coverage,source_file,source_tag".split(","),out)
# ---- PROJECT_LINE (lines and the line part of Kigali works) ----
GRP={"P003":"JABANA-GAHANGA-110","P008":"JABANA-GAHANGA-110","P029":"JABANA-GAHANGA-110"}
NOTE={"P011":"same length as P012 (62 km); check page","P012":"route has four places but one length (62 km); first place spelled 'Kigom' on source; check page",
      "P003":"same 27 km line as P008 and P029","P008":"same 27 km line as P003 and P029","P029":"same 27 km line as P003 and P008; also holds substation capacities (see PROJECT_CAPACITY)",
      "P010":"from-place text is 'Hakan Peat to Power plant'","P014":"same length as P009 (119 km); both scopes state 119 km"}
ln=[]
for p in P:
    if p["project_id"] in GRP or TYPE[p["project_id"]]=="transmission_line" or p["project_id"]=="P028":
        kv=U(p["voltage_kv"]); mx=max(int(x) for x in kv.split("/")) if kv else ""
        ln.append([p["project_id"],kv,mx,U(p["length_km"]),U(p["from_node"]),U(p["to_node"]),GRP.get(p["project_id"],""),NOTE.get(p["project_id"],"")])
W("project_line.csv","project_id,voltage_kv_text,voltage_kv_max,length_km,from_place,to_place,line_group,note".split(","),ln)
# ---- PROJECT_CAPACITY: meaning only where the scope text or the page check (reg_page_checks_2026-12-08.txt) states it ----
ST={r["station_name"]:r["station_id"] for r in csv.DictReader(open("station.csv",encoding="utf-8"))}
SC,PG="scope","page check 2026-12-08"
#   project, value, unit, role, units, site, station, meaning, evidence, open?
C=[("P018","15","MW","plant_total","","Gishoma","","15 MW peat plant",SC,"N"),
   ("P019","80","MW","planned_total","","South Akanyaru","","80 MW peat plant under development",SC,"N"),
   ("P024","3","MW","current_output","","Kibuye","","around 3 MW generated now",SC,"N"),
   ("P024","3.6","MW","design_capacity","","Kibuye","","design capacity",SC,"N"),
   ("P024","25","MW","planned_scale_up","","Kibuye","","planned scale-up",SC,"N"),
   ("P025","10","MVA","old_equipment","","Mont Kigali substation","","transformer that was replaced",SC,"N"),
   ("P025","20","MVA","new_equipment","","Mont Kigali substation","","new transformer",SC,"N"),
   ("P029","40","MVA","substation_capacity","","Mont Kigali substation","","110/30/15 kV substation",SC,"N"),
   ("P029","20","MVA","substation_capacity","","Gahanga substation","","110/15 kV substation",SC,"N"),
   ("P030","4.5","MVA","unknown","","Gikondo, Jabana, Birembo substations","","NOT STATED: scope says capacitor banks at these three; the page check returned no line for 4.5 MVA; per substation or total unknown",SC,"Y"),
   ("P031","26","MW","plant_total","","KivuWatt","","nominal gross capacity",SC,"N"),
   ("P032","43.5","MW","plant_total","","Nyabarongo II","","project capacity",SC,"N"),
   ("P032","8.5","MW","per_unit","2","Nyabarongo II","","each of 2 Kaplan turbines at the dam toe",PG,"N"),
   ("P034","80","MW","planned_total","","Rusumo Falls","","planned generation, shared equally by three countries",SC,"N"),
   ("P034","30","MW","per_unit","3","Rusumo Falls","","each of 3 Kaplan turbines",PG,"N"),
   ("P035","145","MW","project_capacity","","Ruzizi III","","capacity in the project description",SC,"N"),
   ("P035","147","MW","planned_total","","Ruzizi III","","planned generation shared by three states (page also says 145 MW elsewhere)",PG,"N"),
   ("P035","47","MW","share_rwanda","","Ruzizi III","","Rwanda's share",PG,"N"),
   ("P035","50","MW","per_unit","3","Ruzizi III","","each of 3 Francis units",PG,"N"),
   ("P037","10","MVA","substation_capacity","","Gifurwe substation",ST["GIFURWE"],"Gifurwe substation rehabilitated and upgraded to 10 MVA",PG,"N"),
   ("P037","20","MVA","substation_capacity","","Rulindo substation",ST["RULINDO"],"new Rulindo substation, 20 MVA",PG,"N"),
   ("P038","56","MW","net_output","","Shema Power Lake Kivu","","net output under the 25-year power purchase agreement",SC,"N"),
   ("P038","14","MW","first_stage","","Shema Power Lake Kivu","","first barge, 15 months after financial close",PG,"N")]
cap=[[i,*c[:9],c[9]] for i,c in enumerate(C,1)]
chk={(r["project_id"],x) for r in P for x in r["capacity_mw_or_mva"].split("/") if r["capacity_mw_or_mva"]!="unknown"}
assert {(c[1],c[2]) for c in cap}==chk,(chk^{(c[1],c[2]) for c in cap})
W("project_capacity.csv","capacity_id,project_id,value,unit,capacity_role,unit_count,site_place,station_id,meaning_as_stated,evidence,needs_page_check".split(","),
  [[c[0],c[1],c[2],c[3],c[4],c[5],c[6],c[7],c[8],c[9],c[10]] for c in cap])
# ---- PROJECT_OUTPUT: counts and lengths of access programmes and similar ----
O=[("P016","households_connected","148000","households",SC),
   ("P020","grid_extension_mv_km","216","km",SC),("P020","grid_extension_lv_km","398","km",SC),("P020","new_connections","14150","connections",SC),
   ("P020","reliability_upgrade_connections","2737","connections",PG),("P020","reliability_upgrade_mv_km","8.4","km",SC),("P020","reliability_upgrade_lv_km","41","km",SC),
   ("P021","grid_extension_mv_km","129","km",SC),("P021","grid_extension_lv_km","213","km",SC),("P021","new_connections","8119","connections",SC),
   ("P022","single_to_three_phase_upgrade_km","301","km",PG),
   ("P023","grid_extension_mv_km","194","km",SC),("P023","grid_extension_lv_km","489","km",SC),("P023","distribution_transformers","133","units",SC),("P023","new_connections","16848","connections",SC),
   ("P033","grid_extension_mv_km","221.4","km",SC),("P033","grid_extension_lv_km","393.15","km",SC),("P033","new_connections","18761","connections",PG),
   ("P035","headrace_tunnel_km","2.28","km",PG),
   ("P036","households_connected","72000","households ('about')",PG),("P036","people_with_access","324000","people",PG),
   ("P037","households_connected","25438","households",SC),("P037","schools_connected","179","schools",SC),("P037","health_centres_connected","29","centres",SC),
   ("P037","admin_offices_connected","25","offices",SC),("P037","grid_extension_mv_km","464","km",SC),("P037","grid_extension_lv_km","710","km",SC)]
W("project_output.csv","output_id,project_id,output_type,value,unit,evidence".split(","),[[i,*o] for i,o in enumerate(O,1)])
open("reg_projects_cleaning_log.txt","w",encoding="utf-8").write("\n".join(log)+"\n")
print("projects",len(out),"| lines",len(ln),"| capacity values",len(cap),"(still open:",sum(c[10]=="Y" for c in cap),") | outputs",len(O),"| stale",stale,"| log lines",len(log))