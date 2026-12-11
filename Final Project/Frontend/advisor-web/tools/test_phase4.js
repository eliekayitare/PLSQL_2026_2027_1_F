const base = process.env.TEST_BASE_URL || "http://127.0.0.1:3000";

const healthResponse = await fetch(`${base}/api/health`);
const health = await healthResponse.json();
console.log(`${healthResponse.ok && health.mode ? "PASS" : "FAIL"} | health endpoint returns mode and Oracle state`);
console.log(`INFO | mode=${health.mode}, oracle=${health.oracle}, tools_loaded=${health.tools_loaded}`);

if (health.mode === "live") {
  const question = await fetch(`${base}/api/ask`,{
    method:"POST",
    headers:{ "Content-Type":"application/json" },
    body:JSON.stringify({text:"Can I open a bakery in Remera?",session_id:"phase4-live"})
  });
  const payload = await question.json();
  const pass = question.ok && payload.status === "ERROR" ? payload.data?.error_code === "E011" : payload.status === "OK";
  console.log(`${pass ? "PASS" : "FAIL"} | live check_activity_at_place returns JSON or friendly E011`);
  if (!pass) process.exitCode = 1;

  const disabled = await fetch(`${base}/api/ask`,{
    method:"POST",
    headers:{ "Content-Type":"application/json" },
    body:JSON.stringify({text:"Is Remera at risk of power outages?",session_id:"phase4-live-disabled"})
  });
  const disabledPayload = await disabled.json();
  console.log(`${disabledPayload.data?.error_code === "E012" ? "PASS" : "FAIL"} | unbuilt live tool returns E012`);
  if (disabledPayload.data?.error_code !== "E012") process.exitCode = 1;
} else {
  console.log("INFO | live acceptance is skipped because this server is in mock mode");
}
