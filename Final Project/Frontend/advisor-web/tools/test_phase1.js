const base = process.env.TEST_BASE_URL || "http://127.0.0.1:3000";
const sessionId = "phase1-test";
const questions = [
  ["Can I open a bakery in Remera?","check_activity_at_place"],
  ["Can I open a hair salon in Remera?","check_activity_at_place"],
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

function hasTrace(payload) {
  return payload.trace && typeof payload.trace.question === "string" &&
    typeof payload.trace.decision === "string" &&
    Array.isArray(payload.trace.attempts);
}

for (const [text, expected] of questions) {
  const response = await fetch(`${base}/api/ask`,{
    method:"POST",
    headers:{ "Content-Type":"application/json" },
    body:JSON.stringify({text,session_id:text === "Ambiguous place" ? `${sessionId}-ambiguous` : sessionId})
  });
  const payload = await response.json();
  const tool = payload.json?.tool || payload.json?.error_code;
  const pass = tool === expected && hasTrace(payload);
  console.log(`${pass ? "PASS" : "FAIL"} | ${text} -> ${tool}`);
  if (!pass) process.exitCode = 1;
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
  const actual = payload.json?.error_code;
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
  const pass = payload.json?.error_code === code && Array.isArray(payload.json?.candidates) &&
    payload.json.candidates.length > 0 && hasTrace(payload);
  console.log(`${pass ? "PASS" : "FAIL"} | ${code} candidate choices`);
  if (!pass) process.exitCode = 1;
}

for (let number = 14; number <= 27; number++) {
  const code = `E${String(number).padStart(3,"0")}`;
  const response = await fetch(`${base}/api/ask`,{
    method:"POST",
    headers:{ "Content-Type":"application/json" },
    body:JSON.stringify({text:`Test error ${code}`,session_id:`error-${code}`})
  });
  const payload = await response.json();
  const pass = response.ok && payload.json?.error_code === code &&
    typeof payload.text === "string" &&
    payload.json.message &&
    payload.json.hint;
  console.log(`${pass ? "PASS" : "FAIL"} | ${code} mock error envelope`);
  if (!pass) process.exitCode = 1;
}

async function askStructuredFlow(text, sessionId, tool, params) {
  const response = await fetch(`${base}/api/ask`,{
    method:"POST",
    headers:{ "Content-Type":"application/json" },
    body:JSON.stringify({text,session_id:sessionId,tool,params})
  });
  return response.json();
}

const districtFirstSession = "candidate-flow-district-first";
let flow = await fetch(`${base}/api/ask`,{
  method:"POST",
  headers:{ "Content-Type":"application/json" },
  body:JSON.stringify({text:"Ambiguous place",session_id:districtFirstSession})
}).then((response) => response.json());
const districtChoice = flow.json?.candidates?.find((candidate) => candidate.district === "Gasabo");
flow = await askStructuredFlow("Ambiguous place",districtFirstSession,flow.context?.tool,{
  ...flow.context,place:`i ${districtChoice?.sector}`,district:districtChoice?.district
});
const activityChoice = flow.json?.candidates?.find((candidate) => candidate.activity_id === "A108");
flow = await askStructuredFlow("Ambiguous place",districtFirstSession,flow.context?.tool,{
  ...flow.context,activity:activityChoice?.activity,activity_id:activityChoice?.activity_id
});
const districtFirstPass = flow.json?.status === "OK" && flow.json?.activity?.activity === "Bakery" &&
  flow.context?.district === "Gasabo" &&
  flow.context?.place === districtChoice?.sector &&
  flow.trace?.database_call?.includes("p_activity_id => 'A108'");
console.log(`${districtFirstPass ? "PASS" : "FAIL"} | structured candidate flow: district then activity`);
if (!districtFirstPass) process.exitCode = 1;

const activityFirstSession = "candidate-flow-activity-first";
flow = await fetch(`${base}/api/ask`,{
  method:"POST",
  headers:{ "Content-Type":"application/json" },
  body:JSON.stringify({text:"Ambiguous activity",session_id:activityFirstSession})
}).then((response) => response.json());
const firstActivity = flow.json?.candidates?.find((candidate) => candidate.activity_id === "A108");
flow = await askStructuredFlow("Ambiguous activity",activityFirstSession,flow.context?.tool,{
  ...flow.context,activity:firstActivity?.activity,activity_id:firstActivity?.activity_id
});
const secondDistrict = flow.json?.candidates?.find((candidate) => candidate.district === "Gasabo");
flow = await askStructuredFlow("Ambiguous activity",activityFirstSession,flow.context?.tool,{
  ...flow.context,place:secondDistrict?.sector,district:secondDistrict?.district
});
const activityFirstPass = flow.json?.status === "OK" && flow.json?.activity?.activity === "Bakery" &&
  flow.context?.district === "Gasabo" &&
  flow.trace?.database_call?.includes("p_activity_id => 'A108'");
console.log(`${activityFirstPass ? "PASS" : "FAIL"} | structured candidate flow: activity then district`);
if (!activityFirstPass) process.exitCode = 1;

const originalText = "Can I open a bakery in Remera?";
const incompleteActivity = {
  tool:"check_activity_at_place",
  place:"Remera",
  district:"Gasabo",
  activity:null,
  activity_id:null,
  power_kw:null,
  category:null,
  max_results:null,
  original_text:originalText
};
flow = await askStructuredFlow(originalText,"needs-activity",incompleteActivity.tool,incompleteActivity);
const missingActivityPass = flow.status === "NEEDS" && flow.json?.status === "NEEDS" &&
  hasTrace(flow) && flow.trace.database_call === null &&
  JSON.stringify(flow.json.missing) === JSON.stringify(["activity"]) &&
  flow.json.context?.district === "Gasabo" &&
  flow.context?.original_text === originalText;
console.log(`${missingActivityPass ? "PASS" : "FAIL"} | missing activity returns NEEDS with saved context`);
if (!missingActivityPass) process.exitCode = 1;

const removedActivity = await fetch(`${base}/api/ask`,{
  method:"POST",
  headers:{ "Content-Type":"application/json" },
  body:JSON.stringify({
    text:originalText,
    session_id:"needs-activity-after-remove",
    tool:incompleteActivity.tool,
    params:incompleteActivity,
    reask:"activity"
  })
}).then((response) => response.json());
const resumedQuery = {
  ...removedActivity.context,
  activity:"Bakery",
  activity_id:null
};
flow = await askStructuredFlow(originalText,"needs-activity-after-remove",resumedQuery.tool,resumedQuery);
const resumedPass = flow.json?.status === "OK" &&
  flow.json?.activity?.activity === "Bakery" &&
  flow.context?.place === "Remera" &&
  flow.context?.district === "Gasabo";
console.log(`${resumedPass ? "PASS" : "FAIL"} | removed chip can be answered without losing other context`);
if (!resumedPass) process.exitCode = 1;

const missingPlace = {
  tool:"check_activity_at_place",
  place:null,
  district:"Gasabo",
  activity:"Bakery",
  activity_id:null,
  power_kw:null,
  category:null,
  max_results:null,
  original_text:originalText
};
flow = await askStructuredFlow(originalText,"needs-place",missingPlace.tool,missingPlace);
const missingPlacePass = flow.status === "NEEDS" && flow.json?.status === "NEEDS" &&
  hasTrace(flow) && flow.trace.database_call === null &&
  JSON.stringify(flow.json.missing) === JSON.stringify(["place"]) &&
  flow.json.context?.activity === "Bakery" &&
  flow.json.context?.district === "Gasabo";
console.log(`${missingPlacePass ? "PASS" : "FAIL"} | missing place returns NEEDS and preserves activity/district`);
if (!missingPlacePass) process.exitCode = 1;

let rateLimitResponse;
for (let requestNumber = 0; requestNumber < 11; requestNumber++) {
  rateLimitResponse = await fetch(`${base}/api/ask`,{
    method:"POST",
    headers:{ "Content-Type":"application/json" },
    body:JSON.stringify({text:"What is the weather?",session_id:"ask-rate-limit-test"})
  });
  if (requestNumber < 10 && rateLimitResponse.status !== 200) process.exitCode = 1;
}
const rateLimit = await rateLimitResponse.json();
const rateLimitPass = rateLimitResponse.status === 429 &&
  rateLimit.json?.message === "Please wait a moment before asking again.";
console.log(`${rateLimitPass ? "PASS" : "FAIL"} | per-session ask limit is ten per minute`);
if (!rateLimitPass) process.exitCode = 1;
