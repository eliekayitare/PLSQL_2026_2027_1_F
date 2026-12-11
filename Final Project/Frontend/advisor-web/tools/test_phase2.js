const base = process.env.TEST_BASE_URL || "http://127.0.0.1:3000";
const sessionId = "phase2-test";

const contributableResponse = await fetch(`${base}/api/contributable`);
const contributable = await contributableResponse.json();
const expectedTables = ["sector_alias","activity","sector_zone","station"];
const tablesPass = contributableResponse.ok &&
  expectedTables.every((name) => contributable.tables.some((table) => table.name === name));
console.log(`${tablesPass ? "PASS" : "FAIL"} | allowed contribution tables`);
if (!tablesPass) process.exitCode = 1;

const schemaResponse = await fetch(`${base}/api/schema`);
const schema = await schemaResponse.json();
const sectorAlias = schema.tables.find((table) => table.name === "sector_alias");
const fkPass = sectorAlias?.columns.find((column) => column.name === "sector_id")?.foreign_key &&
  Array.isArray(sectorAlias.columns.find((column) => column.name === "sector_id").options);
console.log(`${fkPass ? "PASS" : "FAIL"} | sector_id has FK metadata and dropdown options`);
if (!fkPass) process.exitCode = 1;

const submitResponse = await fetch(`${base}/api/contribute`,{
  method:"POST",
  headers:{ "Content-Type":"application/json" },
  body:JSON.stringify({
    table:"sector_alias",
    row_key:"60",
    column:"alias_text",
    old_value:"Kimironko",
    new_value:"Kimironko Centre",
    kind:"CORRECTION",
    note:"Common local name",
    session_id:sessionId
  })
});
const submit = await submitResponse.json();
const submitPass = submitResponse.ok &&
  submit.status === "OK" &&
  submit.tag === "GUEST_UNVERIFIED" &&
  submit.published_message === "Published as: from guest, not verified";
console.log(`${submitPass ? "PASS" : "FAIL"} | guest submission is published and tagged`);
if (!submitPass) process.exitCode = 1;

const recentResponse = await fetch(`${base}/api/contributions/me?session_id=${encodeURIComponent(sessionId)}`);
const recent = await recentResponse.json();
const recentPass = recentResponse.ok &&
  recent.items?.[0]?.tag === "GUEST_UNVERIFIED" &&
  recent.items[0].status === "PUBLISHED";
console.log(`${recentPass ? "PASS" : "FAIL"} | visitor sees recent contribution status`);
if (!recentPass) process.exitCode = 1;

const rejectTableResponse = await fetch(`${base}/api/contribute`,{
  method:"POST",
  headers:{ "Content-Type":"application/json" },
  body:JSON.stringify({table:"district",row_key:"1",column:"district_name",new_value:"Test",kind:"CORRECTION",note:"",session_id:"invalid-table"})
});
const rejectTable = await rejectTableResponse.json();
console.log(`${rejectTable.status === "ERROR" ? "PASS" : "FAIL"} | unallowed table is rejected`);
if (rejectTable.status !== "ERROR") process.exitCode = 1;
