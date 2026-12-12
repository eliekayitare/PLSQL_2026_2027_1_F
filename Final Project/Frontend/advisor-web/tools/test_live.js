const base = process.env.TEST_BASE_URL || "http://127.0.0.1:3000";

function pass(label, ok) {
  console.log(`${ok ? "PASS" : "FAIL"} | ${label}`);
  if (!ok) process.exitCode = 1;
}

if ((process.env.MODE || "mock").toLowerCase() !== "live") {
  console.log("SKIP | live checklist requires MODE=live");
  process.exit(0);
}

const healthResponse = await fetch(`${base}/api/health`);
const health = await healthResponse.json();
pass("health up", healthResponse.ok && health.mode === "live" && health.oracle === "up");

async function ask(text, sessionId) {
  const response = await fetch(`${base}/api/ask`,{
    method:"POST",
    headers:{ "Content-Type":"application/json" },
    body:JSON.stringify({text,session_id:sessionId})
  });
  return {response,payload:await response.json()};
}

const first = await ask("Can I open a bakery in Kimironko?","live-check-1");
pass("bakery verdict with request_id and text",
  first.response.ok &&
  first.payload.json?.status === "OK" &&
  ["YES","NO","CONDITIONAL"].includes(first.payload.json?.verdict) &&
  typeof first.payload.json?.request_id === "number" &&
  typeof first.payload.text === "string");

const power = await ask("Can Gikondo take a 500 kW machine?","live-check-2");
pass("power-only answer",
  power.response.ok &&
  power.payload.json?.status === "OK" &&
  power.payload.json?.tool === "check_power_at_place");

const tablesResponse = await fetch(`${base}/api/contributable?session_id=live-check-tables`);
const tables = await tablesResponse.json();
pass("guest list_tables returns 4 tables",
  tablesResponse.ok &&
  tables.status === "OK" &&
  tables.tables?.length === 4);

const submitResponse = await fetch(`${base}/api/contribute`,{
  method:"POST",
  headers:{ "Content-Type":"application/json" },
  body:JSON.stringify({
    table:"activity",
    kind:"CORRECTION",
    row_key:"A002",
    column:"typical_kw",
    new_value:"2",
    payload:null,
    note:"Live checklist value",
    session_id:"live-check-contrib"
  })
});
const submitted = await submitResponse.json();
pass("guest submission is OK and not applied",
  submitResponse.ok &&
  submitted.status === "OK" &&
  submitted.applied === false);

const mineResponse = await fetch(`${base}/api/contributions/me?session_id=live-check-contrib&limit=10`);
const mine = await mineResponse.json();
pass("list_mine shows the submission",
  mineResponse.ok &&
  mine.status === "OK" &&
  mine.items?.some((item) => item.contribution_id === submitted.contribution_id));

const adminLoginResponse = await fetch(`${base}/api/admin/login`,{
  method:"POST",
  headers:{ "Content-Type":"application/json" },
  body:JSON.stringify({
    passphrase:process.env.ADMIN_PASSPHRASE,
    name:"Live Test Admin"
  })
});
const cookie = adminLoginResponse.headers.get("set-cookie")?.split(";")[0];
pass("admin login", adminLoginResponse.ok && Boolean(cookie));

if (cookie) {
  const pendingResponse = await fetch(`${base}/api/admin/pending?limit=100`,{
    headers:{Cookie:cookie}
  });
  const pending = await pendingResponse.json();
  pass("admin list_pending shows submission",
    pendingResponse.ok &&
    pending.status === "OK" &&
    pending.items?.some((item) => item.contribution_id === submitted.contribution_id));

  const overviewResponse = await fetch(`${base}/api/admin/overview`,{
    headers:{Cookie:cookie}
  });
  const overview = await overviewResponse.json();
  pass("admin overview returns counts",
    overviewResponse.ok &&
    overview.status === "OK" &&
    typeof overview.pending === "number");
}

const guestAdminResponse = await fetch(`${base}/api/admin/pending?limit=100`);
pass("guest route cannot call admin function",
  guestAdminResponse.status === 401);

if (first.payload.json?.request_id) {
  const explained = await ask("Explain the last answer.", "live-check-1");
  pass("explain_result first request_id",
    explained.response.ok &&
    explained.payload.json?.status === "OK");
}
