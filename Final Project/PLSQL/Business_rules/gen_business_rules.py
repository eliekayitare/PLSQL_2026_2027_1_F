"""gen_business_rules.py - one list of business rules -> business_rule table (SQL) + readable register (txt).
Run: python3 gen_business_rules.py <output folder>. Edit RULES below and run again; never edit the outputs by hand."""
import sys,os,textwrap
OUT=sys.argv[1] if len(sys.argv)>1 else 'out';os.makedirs(OUT,exist_ok=True)
# (id, category, name, statement, enforced_by, basis, status)
R=[
("BR01","ZONING","Best zone wins","An activity is judged by its zoning group. If a sector holds several zones, the best rule among them counts: Permitted beats Conditional, Conditional beats Prohibited.","View v_sector_group_verdict","DESIGN","IMPLEMENTED"),
("BR02","ZONING","Zoning is simulated","All zoning comes from a density-based simulation plus published patterns, not from the official plan. Every zoning row carries a source_tag and every answer carries notice N001.","Column source_tag; notice N001","DATA","IMPLEMENTED"),
("BR03","ZONING","Conditional zoning returns its condition","When the best rule is Conditional, the condition text of the rule is shown with the answer.","PKG_ADVISOR.CHECK_ACTIVITY_AT_PLACE","DESIGN","IMPLEMENTED"),
("BR04","PLACE","Sector is the unit of place","A place is a sector (416 sectors in 30 districts). Sector names repeat, so the sector_id is the key; the district is used only to tell equal names apart.","Table sector; PKG_RESOLVE.RESOLVE_SECTOR","DESIGN","IMPLEMENTED"),
("BR05","PLACE","Official name before nickname","A typed place is matched to official sector names first, then to nicknames (sector_alias). If it still fits several sectors, the user is asked which one (E003). A district name alone returns that district's sectors.","PKG_RESOLVE.RESOLVE_SECTOR","DECISION","IMPLEMENTED"),
("BR06","PLACE","Matching ignores case, accents and punctuation","Place and activity text is compared in a normalised form (lower case, accents and non-letters removed).","PKG_RESOLVE.NORM_KEY","DESIGN","IMPLEMENTED"),
("BR07","ACTIVITY","Activity matching","An activity is found by exact name, then by every typed word appearing in the name (plural s ignored). Several matches return the list (E005); none returns E004. The app may pass an activity_id after the user picks.","PKG_RESOLVE.RESOLVE_ACTIVITY","DESIGN","IMPLEMENTED"),
("BR08","ACTIVITY","Peak power is the test value","The power gate compares the activity's peak_kw (not its typical kW) with the station. Activity power values are typical simulated values, not measurements (notice N007).","PKG_ADVISOR; notice N007","DESIGN","IMPLEMENTED"),
("BR09","POWER","Serving station","Each sector is served by the nearest grid station (sector_station). The latest model run is used for its loading.","Tables sector_station, station_load_result, model_run","MODEL","IMPLEMENTED"),
("BR10","POWER","Usable capacity is 80 percent","Only 80 percent of a station's rated capacity counts as usable (parameter usable_fraction = 0.8). Headroom is usable capacity minus the estimated peak load.","Table model_parameter; model script","MODEL","IMPLEMENTED"),
("BR11","POWER","Station status","OVER when headroom is below zero; otherwise RED above 80 percent use of usable capacity, AMBER above 55 percent, GREEN otherwise.","Column station_load_result.status","MODEL","IMPLEMENTED"),
("BR12","POWER","Safe single load is half the headroom","One new customer may take at most half of the station headroom (parameter single_customer_share = 0.5). This is the safe_single_load_kw.","Table station_load_result; parameter single_customer_share","MODEL","IMPLEMENTED"),
("BR13","POWER","Power test","Peak at or below the safe single load: fits (YES). Above it but within the headroom: tight (CONDITIONAL, only if no other large load arrives). Above the headroom: exceeds (NO).","PKG_ADVISOR; reasons POWER_FITS, POWER_TIGHT, POWER_EXCEEDS","DECISION","IMPLEMENTED"),
("BR14","POWER","Overloaded station is at best conditional","If the serving station is OVER, power never gives a plain NO and the best answer is CONDITIONAL (reason STATION_OVER), because the 2004 grid map lacks later substations and understates Kigali.","PKG_ADVISOR; reason STATION_OVER; notices N003, N005","DECISION","IMPLEMENTED"),
("BR15","POWER","Results are a ranking, not exact kW","Station figures are model estimates (national peak 185.16 MW is unverified, diversity 1.15). Answers always carry notices N002 and N003.","Table model_parameter; notices N002, N003","DATA","IMPLEMENTED"),
("BR16","VERDICT","How the verdict is formed","Each check adds reason codes. Verdict is NO if any reason BLOCKS, else CONDITIONAL if any reason is a CONDITION, else YES.","PKG_ADVISOR; table app_reason","DECISION","IMPLEMENTED"),
("BR17","VERDICT","Notices always travel with answers","Every answer carries the standing notices (simulated zoning, estimated capacity, 2004 grid, sector-level only, typical load), plus low-zoning-confidence and overloaded-station notices when they apply.","PKG_ADVISOR; table app_notice","DESIGN","IMPLEMENTED"),
("BR18","VERDICT","Suggestions ranking","Suggested places: Permitted before Conditional, then the user's district, then the most spare capacity after the activity; stations in status OVER are left out.","PKG_ADVISOR.SUGGEST_PLACES_FOR_ACTIVITY","DECISION","PLANNED"),
("BR19","AI","AI only picks approved tools","The AI never writes SQL. It picks one tool that exists and is enabled in ai_tool, and fills its parameters. Unknown or disabled tools are refused (E001, E012).","Table ai_tool; backend check","DESIGN","IMPLEMENTED"),
("BR20","AI","Units","The AI converts MW and kVA to kW before the call. The database accepts kW only.","Backend; PKG_ADVISOR","DECISION","PLANNED"),
("BR21","ERROR","Friendly errors only","Users see the message of an error code (app_error). The raw Oracle error is written only to request_log.internal_detail.","PKG_ERRORS; table app_error","DESIGN","IMPLEMENTED"),
("BR22","LOG","Every request is logged","Each question writes a request_log row: text, tool, parameters, status, verdict, error code and the full result.","PKG_ERRORS.LOG_START, LOG_FINISH","DESIGN","IMPLEMENTED"),
("BR23","USERS","Everyone is a guest; admin is recorded","Visitors need no login and are treated as GUEST. The ADMIN role is held by recorded, authorised people and is identified through the session context.","Tables app_user, context","DECISION","PLANNED"),
("BR24","CONTRIB","Guests may contribute on an approved list of tables","A guest may report a mismatch or add missing information only on the tables listed in contributable_table, and only the allowed columns.","Table contributable_table; contribution trigger","DECISION","PLANNED"),
("BR25","CONTRIB","Guest data is published with a tag","A guest contribution is published at once with source_tag GUEST_UNVERIFIED and shown as from guest, not verified. Answers that use it carry a notice.","Trigger on guest changes; notice N008","DECISION","PLANNED"),
("BR26","CONTRIB","Guest data does not change verdicts until verified","Zoning and power values from guests are shown but the verdict uses verified data only; the answer may add what the verdict would be with guest data. Guest nicknames and name corrections apply at once.","PKG_ADVISOR","DECISION","PLANNED"),
("BR27","CONTRIB","Unrelated or invalid input is refused","A contribution to a table not on the list, with an empty, nonsensical or out-of-range value (for example negative power) is refused with a friendly error.","Validation trigger on contribution","GUIDE","PLANNED"),
("BR28","CONTRIB","Submission rate limit","A guest session may submit at most a set number of contributions per hour.","Rate-limit trigger","DECISION","PLANNED"),
("BR29","CONTRIB","Approve or reject","An admin approves (tag becomes GUEST_VERIFIED) or rejects (old value is restored from history) each contribution, with a note, name and time.","Review procedures; review trigger","DECISION","PLANNED"),
("BR30","CONTRIB","Verified data is protected from guests","Guests cannot edit or delete rows that are verified.","Protection trigger","DECISION","PLANNED"),
("BR31","ADMIN","Admin edits within a scope","An admin may add, change and approve data directly, but only through procedures, only on the tables and columns of the admin scope, one row at a time, never on model results, run data, tool definitions or table structure. Each edit is recorded as an admin edit.","Admin procedures; table admin_scope","DECISION","PLANNED"),
("BR32","HISTORY","Every important change is recorded","Every insert, update or delete on the tracked tables, and every approval or rejection, writes a change_history row: who, role, table, row, what changed (old and new value), when, and the contribution it came from.","Audit triggers; table change_history","GUIDE","PLANNED"),
("BR33","DATA","Names and keys","Place and activity ids are the keys; nicknames are kept in sector_alias and computed in normalised form by a trigger.","Tables sector_alias; normalise trigger","DESIGN","PLANNED"),
]
cats=[];[cats.append(r[1]) for r in R if r[1] not in cats]
Q=lambda s:"'"+s.replace("'","''")+"'"
d="""-- Generated by gen_business_rules.py. Oracle 21c XE, run as outage_dw (Run Script, F5). Safe to run again.
SET DEFINE OFF
BEGIN EXECUTE IMMEDIATE 'DROP TABLE business_rule CASCADE CONSTRAINTS PURGE'; EXCEPTION WHEN OTHERS THEN IF SQLCODE != -942 THEN RAISE; END IF; END;
/
CREATE TABLE business_rule (
  rule_id VARCHAR2(10 CHAR) NOT NULL,
  category VARCHAR2(20 CHAR) NOT NULL,
  rule_name VARCHAR2(100 CHAR) NOT NULL,
  statement VARCHAR2(1000 CHAR) NOT NULL,
  enforced_by VARCHAR2(300 CHAR) NOT NULL,
  basis VARCHAR2(10 CHAR) NOT NULL,
  status VARCHAR2(12 CHAR) NOT NULL,
  CONSTRAINT pk_business_rule PRIMARY KEY (rule_id),
  CONSTRAINT ck_business_rule_basis CHECK (basis IN ('DESIGN','MODEL','DATA','DECISION','GUIDE')),
  CONSTRAINT ck_business_rule_status CHECK (status IN ('IMPLEMENTED','PLANNED','RETIRED'))
);
COMMENT ON TABLE business_rule IS 'The business rules of the advisor in plain words, where each one is enforced, why it exists (basis) and whether it is already built (status).';
COMMENT ON COLUMN business_rule.basis IS 'DESIGN = project design, MODEL = the load model, DATA = nature of the data, DECISION = agreed decision, GUIDE = required by the course guide book.';
"""
for r in R: d+=f"INSERT INTO business_rule (rule_id, category, rule_name, statement, enforced_by, basis, status) VALUES ({', '.join(Q(x) for x in r)});\n"
d+="COMMIT;\n"
open(os.path.join(OUT,'05_business_rules.sql'),'w',encoding='utf-8').write(d)
w=lambda s,i:"\n".join(textwrap.wrap(s,100,initial_indent=i,subsequent_indent=i+"  "))
L=["="*100,"BUSINESS RULES REGISTER - Outage prevention advisor (Rwanda)","Version 1, 2026-12-11. Source of truth: gen_business_rules.py. Same content is in table business_rule.","="*100,"",
"HOW TO READ: each rule has an id, a plain statement, where it is enforced, why it exists (basis) and its status.",
"  basis : DESIGN project design | MODEL the load model | DATA nature of the data | DECISION agreed decision | GUIDE required by the course guide book",
"  status: IMPLEMENTED already built and tested | PLANNED agreed, to be built in the next steps",""]
for c in cats:
    L+=[c,"-"*100]
    for r in R:
        if r[1]==c: L+=[f"{r[0]}  {r[2]}  [{r[5]} | {r[6]}]",w(r[3],"    "),"    Enforced by: "+r[4],""]
imp=sum(1 for r in R if r[6]=="IMPLEMENTED");L+=["="*100,f"TOTAL {len(R)} rules: {imp} implemented, {len(R)-imp} planned.","="*100]
open(os.path.join(OUT,'business_rules_register.txt'),'w',encoding='utf-8').write("\n".join(L)+"\n")
print(len(R),'rules',imp,'implemented')
