const base = process.env.TEST_BASE_URL || "http://127.0.0.1:3000";
const passphrase = process.env.TEST_ADMIN_PASSPHRASE || "change-this-passphrase";

const guestResponse = await fetch(`${base}/api/admin/pending`);
const guestPayload = await guestResponse.json();
console.log(`${guestResponse.status === 401 && guestPayload.status === "ERROR" ? "PASS" : "FAIL"} | guest cannot read pending contributions`);
if (guestResponse.status !== 401) process.exitCode = 1;

const badLogin = await fetch(`${base}/api/admin/login`,{
  method:"POST",
  headers:{ "Content-Type":"application/json" },
  body:JSON.stringify({passphrase:"wrong",name:"Bad Guest"})
});
console.log(`${badLogin.status === 401 ? "PASS" : "FAIL"} | wrong admin passphrase is rejected`);
if (badLogin.status !== 401) process.exitCode = 1;

const login = await fetch(`${base}/api/admin/login`,{
  method:"POST",
  headers:{ "Content-Type":"application/json" },
  body:JSON.stringify({passphrase,name:"Phase 3 Admin"})
});
const setCookie = login.headers.get("set-cookie");
const cookie = setCookie?.split(";")[0];
console.log(`${login.ok && cookie?.startsWith("opa_admin=") ? "PASS" : "FAIL"} | admin login creates server-side session cookie`);
if (!login.ok || !cookie) process.exitCode = 1;

const headers = {"Cookie":cookie,"Content-Type":"application/json"};
const pendingResponse = await fetch(`${base}/api/admin/pending`,{headers});
const pending = await pendingResponse.json();
console.log(`${pendingResponse.ok && Array.isArray(pending.items) && pending.items.length >= 1 ? "PASS" : "FAIL"} | admin sees pending contributions`);
if (!pendingResponse.ok || !Array.isArray(pending.items) || pending.items.length < 1) process.exitCode = 1;

const approveId = pending.items[0].contribution_id;
const approveResponse = await fetch(`${base}/api/admin/approve/${approveId}`,{
  method:"POST",headers,body:JSON.stringify({note:"Checked and approved"})
});
const approve = await approveResponse.json();
console.log(`${approveResponse.ok && approve.action === "APPROVE" ? "PASS" : "FAIL"} | approve adds a decision`);
if (!approveResponse.ok || approve.action !== "APPROVE") process.exitCode = 1;

const remainingResponse = await fetch(`${base}/api/admin/pending`,{headers});
const remaining = await remainingResponse.json();
const rejectId = remaining.items?.[0]?.contribution_id;
const rejectResponse = await fetch(`${base}/api/admin/reject/${rejectId}`,{
  method:"POST",headers,body:JSON.stringify({note:"Power value needs confirmation"})
});
const reject = await rejectResponse.json();
console.log(`${rejectResponse.ok && reject.action === "REJECT" ? "PASS" : "FAIL"} | reject adds a decision`);
if (!rejectResponse.ok || reject.action !== "REJECT") process.exitCode = 1;

const editResponse = await fetch(`${base}/api/admin/edit`,{
  method:"POST",headers,
  body:JSON.stringify({
    table:"station",
    row_key:"4",
    column:"current_place_name",
    old_value:"Kigali",
    new_value:"Kigali Central",
    note:"Phase 3 test edit"
  })
});
const edit = await editResponse.json();
console.log(`${editResponse.ok && edit.status === "OK" ? "PASS" : "FAIL"} | scoped admin edit succeeds`);
if (!editResponse.ok || edit.status !== "OK") process.exitCode = 1;

const historyResponse = await fetch(`${base}/api/admin/history?table=station&row_key=4&limit=10`,{headers});
const history = await historyResponse.json();
const historyPass = historyResponse.ok && history.items?.some((item) => item.action === "EDIT") &&
  history.items.some((item) => item.action === "APPROVE") === false;
console.log(`${historyPass ? "PASS" : "FAIL"} | history viewer filters and returns records`);
if (!historyPass) process.exitCode = 1;
