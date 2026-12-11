const base = process.env.TEST_BASE_URL || "http://127.0.0.1:3000";
const {parsePickerJson} = await import("../server/picker/llm.js");

const valid = parsePickerJson('prefix {"tool":"check_activity_at_place","params":{"place":"Remera","activity":"bakery"}} suffix');
const validPass = valid.tool === "check_activity_at_place" &&
  valid.params.place === "Remera" &&
  valid.params.activity === "bakery";
console.log(`${validPass ? "PASS" : "FAIL"} | LLM picker extracts strict JSON shape`);
if (!validPass) process.exitCode = 1;

const invalidCases = [
  "not json",
  "[]",
  '{"tool":12,"params":{}}',
  '{"tool":"check_activity_at_place","params":[]}'
];
const invalidPass = invalidCases.every((sample) => {
  const parsed = parsePickerJson(sample);
  return parsed.tool === null && Object.keys(parsed.params).length === 0;
});
console.log(`${invalidPass ? "PASS" : "FAIL"} | malformed LLM output becomes null picker result`);
if (!invalidPass) process.exitCode = 1;

const response = await fetch(`${base}/api/tools`);
const tools = await response.json();
const unknownToolPass = response.ok &&
  tools.some((tool) => tool.name === "check_activity_at_place") &&
  !tools.some((tool) => tool.name === "invented_tool");
console.log(`${unknownToolPass ? "PASS" : "FAIL"} | server tool list prevents invented tools`);
if (!unknownToolPass) process.exitCode = 1;

const noToolResponse = await fetch(`${base}/api/ask`,{
  method:"POST",
  headers:{ "Content-Type":"application/json" },
  body:JSON.stringify({text:"What is the weather?",session_id:"phase5-test"})
});
const noTool = await noToolResponse.json();
console.log(`${noTool.data?.error_code === "E001" ? "PASS" : "FAIL"} | no matching tool returns friendly E001`);
if (noTool.data?.error_code !== "E001") process.exitCode = 1;
