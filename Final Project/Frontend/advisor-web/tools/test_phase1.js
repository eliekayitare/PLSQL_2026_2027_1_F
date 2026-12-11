const base = process.env.TEST_BASE_URL || "http://127.0.0.1:3000";
const sessionId = "phase1-test";
const questions = [
  ["Can I open a bakery in Remera?","check_activity_at_place"],
  ["Is a flour mill allowed in Gisenyi, Rubavu district?","check_activity_at_place"],
  ["Can Gikondo take a 1.5 MW machine?","check_power_at_place"],
  ["Where can I put a cold storage?","suggest_places_for_activity"],
  ["Is Remera at risk of power outages?","area_outage_risk"],
  ["How much power does a hair salon use?","find_activity"],
  ["What can I build in Kimironko?","what_fits_at_place"],
  ["Why was that a no?","explain_result"],
  ["What is the weather?","E001"],
  ["Ambiguous place","E003"]
];

for (const [text, expected] of questions) {
  const response = await fetch(`${base}/api/ask`,{
    method:"POST",
    headers:{ "Content-Type":"application/json" },
    body:JSON.stringify({text,session_id:sessionId})
  });
  const payload = await response.json();
  const tool = payload.data?.tool || payload.data?.error_code;
  console.log(`${tool === expected ? "PASS" : "FAIL"} | ${text} -> ${tool}`);
  if (tool !== expected) process.exitCode = 1;
}

for (let number = 1; number <= 13; number++) {
  const code = `E${String(number).padStart(3, "0")}`;
  if (number === 3 || number === 5) continue;
  const response = await fetch(`${base}/api/ask`,{
    method:"POST",
    headers:{ "Content-Type":"application/json" },
    body:JSON.stringify({text:`Test error ${code}`,session_id:`error-${code}`})
  });
  const payload = await response.json();
  const actual = payload.data?.error_code;
  console.log(`${actual === code ? "PASS" : "FAIL"} | ${code} friendly error -> ${actual}`);
  if (actual !== code) process.exitCode = 1;
}

for (const [text, code] of [
  ["Ambiguous place","E003"],
  ["Ambiguous activity","E005"]
]) {
  const response = await fetch(`${base}/api/ask`,{
    method:"POST",
    headers:{ "Content-Type":"application/json" },
    body:JSON.stringify({text,session_id:`candidate-${code}`})
  });
  const payload = await response.json();
  const pass = payload.data?.error_code === code && Array.isArray(payload.data?.candidates) && payload.data.candidates.length > 0;
  console.log(`${pass ? "PASS" : "FAIL"} | ${code} candidate choices`);
  if (!pass) process.exitCode = 1;
}
