"""
gen_advisor_support.py - writes the advisor support layer from one set of definitions, so the catalogue text and the SQL always agree.
Run: python3 gen_advisor_support.py <output folder>
Writes: advisor_capability_catalogue.txt, 00_drop_support_tables.sql, 01_support_tables.sql, 02_support_seed.sql, all_in_one_support.sql
Target: Oracle 21c XE (SQL Developer, Run Script). Needs the warehouse tables only for the later packages, not for these scripts.
To add or change a tool, error or notice: edit the lists below and run again.
"""
import os, sys, textwrap
OUT=sys.argv[1] if len(sys.argv)>1 else "out"; os.makedirs(OUT,exist_ok=True)
Q=lambda s:"'"+s.replace("'","''")+"'"
# ======================= DEFINITIONS =======================
TOOLS=[
 dict(id=1,name="check_activity_at_place",plsql="PKG_ADVISOR.CHECK_ACTIVITY_AT_PLACE",kind="VERDICT",
  desc="Says whether an activity can be carried out at a place: zoning gate and power gate together. Answer YES, NO or CONDITIONAL with reasons.",
  params=[("place","TEXT","Y","Sector or place name as the user wrote it","Remera"),("district","TEXT","N","District, only when the place name exists in several districts","Gasabo"),("activity","TEXT","Y","The activity as the user described it","bakery")],
  returns="verdict (YES/NO/CONDITIONAL), reason codes, zoning status and condition text, the activity's peak kW, the serving station with its status and spare capacity, notices. If the verdict is NO the app can call suggest_places_for_activity.",
  errors=["E002","E003","E004","E005","E007","E008","E009","E011","E012"],
  examples=["Can I open a bakery in Remera?","Is a small welding workshop allowed in Kimironko?","I run a cold room in Nyamirambo, is that fine?"]),
 dict(id=2,name="check_power_at_place",plsql="PKG_ADVISOR.CHECK_POWER_AT_PLACE",kind="VERDICT",
  desc="Says whether a stated power need fits the electricity supply at a place (power gate only). Used when the user gives kW and no activity name.",
  params=[("place","TEXT","Y","Sector or place name as the user wrote it","Gikondo"),("district","TEXT","N","District, only when the place name exists in several districts","Kicukiro"),("power_kw","NUMBER","Y","Peak power needed, in kilowatts (the AI converts MW and kVA before the call)","500")],
  returns="verdict (YES/NO/CONDITIONAL), reason codes, serving station, status, loading and spare capacity in kW, notices.",
  errors=["E002","E003","E006","E007","E009","E011","E012"],
  examples=["Can Gikondo take a 500 kW machine?","Will 200 kW be a problem in Remera?","We need 1.5 MW for a new plant in Bugesera, can the grid cope?"]),
 dict(id=3,name="suggest_places_for_activity",plsql="PKG_ADVISOR.SUGGEST_PLACES_FOR_ACTIVITY",kind="LIST",
  desc="Lists the best sectors for an activity: zoning allows it and the power supply can carry it. Used when the answer is NO or when the user has no place yet.",
  params=[("activity","TEXT","Y","The activity as the user described it","flour mill"),("district","TEXT","N","Limit the search to one district","Rwamagana"),("max_results","NUMBER","N","How many places to return (default 5, at most 10)","5")],
  returns="ranked list: sector, district, zoning status, serving station, spare capacity left after the activity, notices.",
  errors=["E004","E005","E010","E011","E012"],
  examples=["Where can I put a flour mill?","Best place in Rwamagana district for cold storage?","Suggest locations for a small data centre."]),
 dict(id=4,name="area_outage_risk",plsql="PKG_ADVISOR.AREA_OUTAGE_RISK",kind="INFO",
  desc="Tells how close the serving power station of a place is to its limit, so people know whether the area is at risk of outages.",
  params=[("place","TEXT","Y","Sector or place name as the user wrote it","Remera"),("district","TEXT","N","District, only when the place name exists in several districts","Gasabo")],
  returns="station name, status (OVER/RED/AMBER/GREEN), loading percent, spare capacity, a plain risk sentence, notices.",
  errors=["E002","E003","E007","E009","E011","E012"],
  examples=["Is Remera at risk of power outages?","How safe is the electricity supply in Rubavu?","Will my area have outages?"]),
 dict(id=5,name="what_fits_at_place",plsql="PKG_ADVISOR.WHAT_FITS_AT_PLACE",kind="LIST",
  desc="Lists the kinds of activities that fit a place, both by zoning and by power.",
  params=[("place","TEXT","Y","Sector or place name as the user wrote it","Gahanga"),("district","TEXT","N","District, only when the place name exists in several districts","Kicukiro"),("category","TEXT","N","Residential, Commercial, Industrial, Agricultural, Institutional or Public","Industrial"),("max_results","NUMBER","N","How many activities to return (default 10, at most 25)","10")],
  returns="activities with their peak kW and zoning status, largest first; notices.",
  errors=["E002","E003","E007","E009","E011","E012"],
  examples=["What kind of businesses can Gahanga support?","Which factories fit in Bugesera?","What can I build in Kimironko with a small power supply?"]),
 dict(id=6,name="find_activity",plsql="PKG_ADVISOR.FIND_ACTIVITY",kind="LIST",
  desc="Finds activities from a description or from a power figure, and shows how much electricity they need.",
  params=[("text","TEXT","N","What the user described","hair salon"),("power_kw","NUMBER","N","A power figure in kW to search near","50"),("max_results","NUMBER","N","How many to return (default 5)","5")],
  returns="candidate activities: id, name, category, typical and peak kW, scale.",
  errors=["E004","E007","E011","E012"],
  examples=["How much power does a hair salon use?","How much electricity does a hospital need?","Which activities draw about 50 kW?"]),
 dict(id=7,name="explain_result",plsql="PKG_ADVISOR.EXPLAIN_RESULT",kind="INFO",
  desc="Explains an earlier answer: the rules used, the numbers compared and the notices that applied.",
  params=[("request_id","NUMBER","Y","Number of the earlier request (given by the app)","42")],
  returns="the stored reasons, the rule texts, the numbers compared and the notices of that request.",
  errors=["E007","E011","E012","E013"],
  examples=["Why was that a no?","Explain the last answer.","Show me how you got that result."]),
]
ERRORS=[
 ("E001","NO_MATCHING_TOOL","USER","I can't help with that kind of question yet.","You can ask whether an activity is allowed at a place, whether a power need fits, where to place an activity, or whether an area is at risk of outages."),
 ("E002","PLACE_NOT_FOUND","USER","I could not find that place.","Use the sector name (for example Remera) and, if you can, the district."),
 ("E003","PLACE_AMBIGUOUS","USER","That place name exists in more than one district.","Tell me which district you mean."),
 ("E004","ACTIVITY_NOT_FOUND","USER","I could not match that activity.","Describe it with other words, or give the power it needs in kW."),
 ("E005","ACTIVITY_AMBIGUOUS","USER","Several activities match what you described.","Pick the closest one from the list."),
 ("E006","POWER_INVALID","USER","The power value is missing or not valid.","Give a positive number in kW (1 MW = 1,000 kW)."),
 ("E007","MISSING_INFO","USER","I need a bit more information to answer.","Tell me the place and the activity (or the power in kW)."),
 ("E008","NO_ZONING_DATA","SYSTEM","There is no zoning information for this place yet.","Try the neighbouring sector, or ask the district office."),
 ("E009","NO_STATION_DATA","SYSTEM","There is no power-station information for this place yet.","Try the neighbouring sector."),
 ("E010","NO_SUGGESTION","USER","No place meets both the zoning and the power conditions.","Try another district, or reduce the power needed."),
 ("E011","INTERNAL_ERROR","SYSTEM","Something went wrong on our side.","Please try again. If it keeps happening, quote the request number."),
 ("E012","TOOL_DISABLED","SYSTEM","That function is switched off at the moment.","Try another question."),
 ("E013","REQUEST_NOT_FOUND","USER","I could not find that earlier answer.","Ask the question again."),
]
NOTICES=[
 ("N001","ZONING_SIMULATED","Zoning in this prototype is simulated from population density and published patterns. It is not the official zoning plan: confirm with the National Land Authority or the district office.","ALL"),
 ("N002","CAPACITY_ESTIMATED","Station capacity and load are estimates from a model, not REG measurements.","ALL"),
 ("N003","GRID_2004","The grid map dates from 2004 and lacks substations built later, so spare capacity may be understated in some areas (notably Kigali).","ALL"),
 ("N004","LOW_ZONING_CONFIDENCE","The zoning assumption for this sector has low confidence.","check_activity_at_place,suggest_places_for_activity,what_fits_at_place"),
 ("N005","STATION_OVERLOADED","The serving station is estimated to be over its capacity, so new load there is a risk. REG should confirm the real capacity.","check_activity_at_place,check_power_at_place,area_outage_risk,what_fits_at_place"),
 ("N006","SECTOR_LEVEL_ONLY","The answer is at sector level. It does not check the exact plot, roads, wetlands or protected land.","ALL"),
 ("N007","TYPICAL_ACTIVITY_LOAD","The activity's power is a typical value, not a measurement of your own equipment.","check_activity_at_place,suggest_places_for_activity,what_fits_at_place,find_activity"),
]
REASONS=[
 ("ZONING_PERMITTED","ALLOWS","The zoning of the sector permits this kind of activity."),
 ("ZONING_CONDITIONAL","CONDITION","The zoning permits it only under a condition (the condition text is returned)."),
 ("ZONING_PROHIBITED","BLOCKS","No zone assumed in the sector permits this kind of activity."),
 ("POWER_FITS","ALLOWS","The activity's peak power is within the safe single load of the serving station."),
 ("POWER_TIGHT","CONDITION","The peak power is above the safe single load but still within the station's spare capacity: it fits only if no other large load arrives."),
 ("POWER_EXCEEDS","BLOCKS","The peak power is above the spare capacity of the serving station."),
 ("STATION_OVER","CONDITION","The serving station is estimated to be over its capacity. REG must confirm before anything new is added."),
 ("STATION_RED","CONDITION","The serving station is loaded above 80 percent of its capacity."),
]
DECIDE=[
 "OVER stations. 9 of 32 stations are OVER in the model, partly because the 2004 map lacks later substations (Kigali). Proposal: an OVER station gives at best CONDITIONAL (reason STATION_OVER), never a plain NO from power alone, because the model is known to understate Kigali. NO from power happens only when the station has positive spare capacity and the activity exceeds it.",
 "Tight power. Proposal: YES if peak_kw <= safe_single_load_kw; CONDITIONAL if peak_kw is above it but <= headroom_kw; NO if above headroom_kw. (safe_single_load_kw is half the headroom.)",
 "Verdict rule. NO if any BLOCKS reason; else CONDITIONAL if any CONDITION reason; else YES.",
 "Ranking for suggestions. Proposal: zoning Permitted before Conditional; then the user's district first when one is given; then the largest spare capacity after the activity; stations in status OVER are left out.",
 "Place input. The tools take a SECTOR name (district optional). A district name alone gives E003 and the list of its sectors. Nicknames and old names (for example Gisenyi) work once the nickname table exists.",
 "Units. The AI converts MW or kVA to kW before the call; the database only accepts kW.",
 "Defaults. max_results is 5 for places and activities, 10 for what_fits_at_place; the limits are 10 and 25.",
]
# ======================= SQL =======================
H="-- Generated by gen_advisor_support.py on 2026-12-09. Oracle 21c XE, SQL Developer (Run Script, F5).\n"
TABLES=["ai_tool","ai_tool_param","ai_tool_example","ai_tool_error","app_error","app_notice","app_reason","request_log"]
DDL=H+"""-- Support layer for the advisor: the approved tool list the AI chooses from, the error and notice texts, and the request log.
SET DEFINE OFF

CREATE TABLE ai_tool (
  tool_id NUMBER(10) NOT NULL,
  tool_name VARCHAR2(60 CHAR) NOT NULL,
  plsql_name VARCHAR2(100 CHAR) NOT NULL,
  result_kind VARCHAR2(10 CHAR) NOT NULL,
  description VARCHAR2(1000 CHAR) NOT NULL,
  enabled CHAR(1) DEFAULT 'Y' NOT NULL,
  sort_order NUMBER(3) NOT NULL,
  CONSTRAINT pk_ai_tool PRIMARY KEY (tool_id),
  CONSTRAINT uq_ai_tool_name UNIQUE (tool_name),
  CONSTRAINT ck_ai_tool_enabled CHECK (enabled IN ('Y','N')),
  CONSTRAINT ck_ai_tool_kind CHECK (result_kind IN ('VERDICT','LIST','INFO'))
);
CREATE TABLE ai_tool_param (
  tool_id NUMBER(10) NOT NULL,
  param_name VARCHAR2(40 CHAR) NOT NULL,
  param_type VARCHAR2(10 CHAR) NOT NULL,
  is_required CHAR(1) NOT NULL,
  description VARCHAR2(300 CHAR) NOT NULL,
  example_value VARCHAR2(100 CHAR),
  CONSTRAINT pk_ai_tool_param PRIMARY KEY (tool_id, param_name),
  CONSTRAINT fk_ai_tool_param_tool FOREIGN KEY (tool_id) REFERENCES ai_tool (tool_id),
  CONSTRAINT ck_ai_tool_param_type CHECK (param_type IN ('TEXT','NUMBER')),
  CONSTRAINT ck_ai_tool_param_req CHECK (is_required IN ('Y','N'))
);
CREATE TABLE ai_tool_example (
  example_id NUMBER(10) NOT NULL,
  tool_id NUMBER(10) NOT NULL,
  phrase VARCHAR2(300 CHAR) NOT NULL,
  CONSTRAINT pk_ai_tool_example PRIMARY KEY (example_id),
  CONSTRAINT fk_ai_tool_example_tool FOREIGN KEY (tool_id) REFERENCES ai_tool (tool_id)
);
CREATE TABLE app_error (
  error_code VARCHAR2(10 CHAR) NOT NULL,
  error_name VARCHAR2(40 CHAR) NOT NULL,
  severity VARCHAR2(10 CHAR) NOT NULL,
  user_message VARCHAR2(500 CHAR) NOT NULL,
  hint VARCHAR2(500 CHAR),
  CONSTRAINT pk_app_error PRIMARY KEY (error_code),
  CONSTRAINT uq_app_error_name UNIQUE (error_name),
  CONSTRAINT ck_app_error_severity CHECK (severity IN ('USER','SYSTEM'))
);
CREATE TABLE ai_tool_error (
  tool_id NUMBER(10) NOT NULL,
  error_code VARCHAR2(10 CHAR) NOT NULL,
  CONSTRAINT pk_ai_tool_error PRIMARY KEY (tool_id, error_code),
  CONSTRAINT fk_ai_tool_error_tool FOREIGN KEY (tool_id) REFERENCES ai_tool (tool_id),
  CONSTRAINT fk_ai_tool_error_code FOREIGN KEY (error_code) REFERENCES app_error (error_code)
);
CREATE TABLE app_notice (
  notice_code VARCHAR2(10 CHAR) NOT NULL,
  notice_name VARCHAR2(40 CHAR) NOT NULL,
  message VARCHAR2(500 CHAR) NOT NULL,
  applies_to VARCHAR2(300 CHAR) NOT NULL,
  CONSTRAINT pk_app_notice PRIMARY KEY (notice_code),
  CONSTRAINT uq_app_notice_name UNIQUE (notice_name)
);
CREATE TABLE app_reason (
  reason_code VARCHAR2(30 CHAR) NOT NULL,
  effect VARCHAR2(10 CHAR) NOT NULL,
  meaning VARCHAR2(300 CHAR) NOT NULL,
  CONSTRAINT pk_app_reason PRIMARY KEY (reason_code),
  CONSTRAINT ck_app_reason_effect CHECK (effect IN ('ALLOWS','CONDITION','BLOCKS'))
);
CREATE TABLE request_log (
  request_id NUMBER(10) GENERATED ALWAYS AS IDENTITY,
  created_at TIMESTAMP DEFAULT SYSTIMESTAMP NOT NULL,
  user_text VARCHAR2(2000 CHAR),
  tool_id NUMBER(10),
  params_json VARCHAR2(2000 CHAR),
  status VARCHAR2(10 CHAR) NOT NULL,
  verdict_code VARCHAR2(12 CHAR),
  error_code VARCHAR2(10 CHAR),
  internal_detail VARCHAR2(4000 CHAR),
  result_json CLOB,
  CONSTRAINT pk_request_log PRIMARY KEY (request_id),
  CONSTRAINT fk_request_log_tool FOREIGN KEY (tool_id) REFERENCES ai_tool (tool_id),
  CONSTRAINT fk_request_log_error FOREIGN KEY (error_code) REFERENCES app_error (error_code),
  CONSTRAINT ck_request_log_status CHECK (status IN ('OK','ERROR','NO_TOOL')),
  CONSTRAINT ck_request_log_verdict CHECK (verdict_code IN ('YES','NO','CONDITIONAL'))
);
"""
CM={"ai_tool":"The approved list of functions the AI may choose from. The AI never writes SQL: it picks a tool here and fills its parameters.",
 "ai_tool_param":"The inputs of each tool (name, type, required or not, example).","ai_tool_example":"Example user phrases for each tool, shown to the AI to help it choose.",
 "ai_tool_error":"Which error codes each tool can return.","app_error":"The friendly error messages shown to users. Raw Oracle errors are never shown.",
 "app_notice":"Standing caveats attached to answers (simulated zoning, estimated capacity, 2004 grid) so an answer is never misleading.",
 "app_reason":"The reason codes behind a verdict and whether each allows, conditions or blocks it.",
 "request_log":"One row per question: what was asked, which tool, the verdict, any error code, and the raw internal error text (for the developer only)."}
for t,c in CM.items(): DDL+=f"COMMENT ON TABLE {t} IS {Q(c)};\n"
DDL+="COMMENT ON COLUMN request_log.internal_detail IS 'Raw Oracle error text for the developer. Never shown to users.';\nCOMMENT ON COLUMN request_log.result_json IS 'The full structured answer, used by explain_result.';\n"
SEED=[H+"-- Fills the support tables: 7 tools, their parameters, example phrases and error lists, 13 errors, 7 notices, 8 reasons.\nSET DEFINE OFF\n"]
ins=lambda t,cols,vals:f"INSERT INTO {t} ({', '.join(cols)}) VALUES ({', '.join(vals)});\n"
for e in ERRORS: SEED.append(ins("app_error",["error_code","error_name","severity","user_message","hint"],[Q(x) for x in e]))
for t in TOOLS: SEED.append(ins("ai_tool",["tool_id","tool_name","plsql_name","result_kind","description","enabled","sort_order"],[str(t["id"]),Q(t["name"]),Q(t["plsql"]),Q(t["kind"]),Q(t["desc"]),"'Y'",str(t["id"])]))
for t in TOOLS:
    for p in t["params"]: SEED.append(ins("ai_tool_param",["tool_id","param_name","param_type","is_required","description","example_value"],[str(t["id"])]+[Q(x) for x in p]))
n=0
for t in TOOLS:
    for ph in t["examples"]: n+=1; SEED.append(ins("ai_tool_example",["example_id","tool_id","phrase"],[str(n),str(t["id"]),Q(ph)]))
for t in TOOLS:
    for c in t["errors"]: SEED.append(ins("ai_tool_error",["tool_id","error_code"],[str(t["id"]),Q(c)]))
for x in NOTICES: SEED.append(ins("app_notice",["notice_code","notice_name","message","applies_to"],[Q(v) for v in x]))
for x in REASONS: SEED.append(ins("app_reason",["reason_code","effect","meaning"],[Q(v) for v in x]))
SEED.append("COMMIT;\n")
DROP=H+"-- Drops the support tables only (the warehouse tables are not touched).\nSET DEFINE OFF\n"+"".join(f"BEGIN EXECUTE IMMEDIATE 'DROP TABLE {t} CASCADE CONSTRAINTS PURGE'; EXCEPTION WHEN OTHERS THEN IF SQLCODE != -942 THEN RAISE; END IF; END;\n/\n" for t in ["request_log","ai_tool_error","ai_tool_example","ai_tool_param","app_reason","app_notice","app_error","ai_tool"])
W=lambda n,s:open(os.path.join(OUT,n),"w",encoding="utf-8").write(s)
W("00_drop_support_tables.sql",DROP); W("01_support_tables.sql",DDL); W("02_support_seed.sql","".join(SEED))
W("all_in_one_support.sql",H+"-- Drop, create and fill the support tables in one run.\n\n"+DROP+"\n"+DDL+"\n"+"".join(SEED))
# ======================= CATALOGUE TEXT =======================
L=[];A=L.append;BAR="="*100;LN="-"*100
w=lambda s,i="":"\n".join(textwrap.wrap(s,100,initial_indent=i,subsequent_indent=i+"    "))
A(BAR);A("ADVISOR CAPABILITY CATALOGUE");A("Project: Outage prevention advisor (Rwanda)    Version 1 | written 2026-12-09 | stage: PL/SQL design (before any package is written)");A(BAR);A("")
A("1. HOW THE ADVISOR ANSWERS");A(LN)
A(w("The AI never writes SQL and never calls the database freely. It reads the approved list of tools (table ai_tool), picks ONE tool for the user's question, and fills the tool's inputs from the user's words. The database does the work in PL/SQL and returns a coded result. The app turns the result into text with fixed templates that always carry the caveats (table app_notice). If an error happens, the user sees the friendly message of an error code (table app_error), never the raw Oracle error; the raw text goes to request_log.internal_detail for the developer."))
A("  Flow: user text > backend sends text + tool list to the AI > AI returns tool name + inputs (or none) > backend checks the tool is in ai_tool and enabled")
A("        > PL/SQL package resolves place and activity to ids and applies the rules > coded result + notices > answer built from templates > request_log row.")
A("  Errors come from exception handling inside each function plus the error catalogue. Triggers are not used for messages (a trigger fires on data changes); they may be added later to log changes to data.")
A("");A("2. THE 7 TOOLS")
A(LN)
for t in TOOLS: A(f"  {t['id']}. {t['name']:<30} [{t['kind']}]  {t['plsql']}")
for t in TOOLS:
    A("");A(f"TOOL {t['id']}: {t['name']}   ({t['kind']})");A(w("Purpose : "+t["desc"],"  "));A("  Inputs  :")
    for p in t["params"]: A(w(f"- {p[0]} ({p[1]}, {'required' if p[2]=='Y' else 'optional'}): {p[3]}. Example: {p[4]}","    "))
    A(w("Returns : "+t["returns"],"  "));A("  Errors  : "+", ".join(t["errors"]));A("  Example phrases:")
    for e in t["examples"]: A(f'    "{e}"')
A("");A("3. HOW A VERDICT IS DECIDED (proposal, see section 7)");A(LN)
for s in ["Zoning gate: look up the activity's zoning group and the sector in the zoning verdict view (Permitted, Conditional or Prohibited).",
 "Power gate: find the serving station of the sector and its latest result. Compare the activity's peak kW with the safe single load and the spare capacity (headroom).",
 "Each check adds reason codes (section 6). Verdict: NO if any reason BLOCKS; otherwise CONDITIONAL if any reason is a CONDITION; otherwise YES.",
 "Every answer carries the notices that apply (section 5). A NO from the zoning gate is never softened; a NO from power is not given for an OVER station (see decision 1)."]: A(w("- "+s,"  "))
A("");A("4. ERROR CATALOGUE (what the user sees)");A(LN)
for e in ERRORS: A(f"  {e[0]}  {e[1]:<20} [{e[2]}]");A(w("Message: "+e[3],"      "));A(w("Hint   : "+e[4],"      "))
A("");A("5. NOTICES (standing caveats, attached to answers)");A(LN)
for x in NOTICES: A(f"  {x[0]}  {x[1]}  (applies to: {x[3]})");A(w(x[2],"      "))
A("");A("6. REASON CODES");A(LN)
for r in REASONS: A(f"  {r[0]:<20} {r[1]:<10} {r[2]}")
A("");A("7. DECISIONS FOR THE DEVELOPER (defaults proposed; change before the packages are written)");A(LN)
for i,d in enumerate(DECIDE,1): A(w(f"{i}. {d}","  "))
A("");A("8. SUPPORT TABLES (created by 01_support_tables.sql)");A(LN)
for t,c in CM.items(): A(w(f"{t}: {c}","  "))
A("");A("9. BUILD ORDER AND FOLDER LAYOUT");A(LN)
for s in ["01_support_tables: this layer (tables + seed). Done in this step.","02_resolvers: place resolver (sector name > sector_id, with district and, later, nicknames) and activity resolver (name or kW > activity_id). The place nickname dataset belongs here (a sector_alias table).",
 "03_packages: PKG_ADVISOR with the 7 functions, built one tool at a time, starting with check_activity_at_place; PKG_ERRORS for the error mapping and the log.","04_tests: a fixed list of questions with the expected verdicts; run before any AI is connected.","Backend and AI come last."]: A(w("- "+s,"  "))
A("  Suggested folder: PLSQL/ with the sub-folders 01_support_tables, 02_resolvers, 03_packages, 04_tests and docs. The existing sql folder stays as the database build (warehouse tables).")
A("");A(BAR)
W("advisor_capability_catalogue.txt","\n".join(L)+"\n")
print("tools",len(TOOLS),"errors",len(ERRORS),"notices",len(NOTICES),"reasons",len(REASONS),"examples",n)
