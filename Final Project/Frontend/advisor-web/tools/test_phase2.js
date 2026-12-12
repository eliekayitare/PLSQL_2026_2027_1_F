const base = process.env.TEST_BASE_URL || "http://127.0.0.1:3000";
const sessionId = "phase2-test";

const contributableResponse = await fetch(`${base}/api/contributable`);
const contributable = await contributableResponse.json();
const expectedTables = ["sector_alias","activity","sector_zone","station"];
const tablesPass = contributableResponse.ok &&
  expectedTables.every((name) => contributable.tables.some((table) => table.table_name === name));
console.log(`${tablesPass ? "PASS" : "FAIL"} | allowed contribution tables`);
if (!tablesPass) process.exitCode = 1;

const schemaResponse = await fetch(`${base}/api/schema`);
const schema = await schemaResponse.json();
const sectorAlias = schema.tables.find((table) => table.table_name === "sector_alias");
const fkPass = sectorAlias?.columns.find((column) => column.column_name === "sector_id")?.allowed_values?.length > 0;
console.log(`${fkPass ? "PASS" : "FAIL"} | sector_id has allowed dropdown values`);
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
  submit.published === true &&
  submit.message === "Published as: from guest, not verified";
console.log(`${submitPass ? "PASS" : "FAIL"} | guest submission is published and tagged`);
if (!submitPass) process.exitCode = 1;

const recentResponse = await fetch(`${base}/api/contributions/me?session_id=${encodeURIComponent(sessionId)}`);
const recent = await recentResponse.json();
const recentPass = recentResponse.ok &&
  recent.items?.[0]?.status === "PUBLISHED" &&
  recent.items[0].applied === false;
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
