import assert from "node:assert/strict";
import fs from "node:fs/promises";
import {parseModelJson,validateModelOutput} from "../server/picker/llm.js";

const base = process.env.TEST_BASE_URL || "http://127.0.0.1:3000";
const tools = JSON.parse(await fs.readFile(new URL("../mock/tools.json",import.meta.url),"utf8"));
const valid = parseModelJson('prefix {"tool":"check_activity_at_place","params":{"p_place":"Remera","p_activity":"bakery"},"confidence":"high"} suffix');
const validated = validateModelOutput(valid,tools);
const validPass = validated.tool === "check_activity_at_place" &&
  validated.params.place === "Remera" &&
  validated.params.activity === "bakery";
console.log(`${validPass ? "PASS" : "FAIL"} | LLM picker extracts and validates JSON shape`);
if (!validPass) process.exitCode = 1;

const invalidCases = [
  "not json",
  "[]",
  '{"tool":12,"params":{}}',
  '{"tool":"check_activity_at_place","params":{"p_place":12,"p_activity":"bakery"},"confidence":"high"}',
  '{"tool":"invented_tool","params":{},"confidence":"high"}'
];
const invalidPass = invalidCases.every((sample) => {
  try {
    const parsed = parseModelJson(sample);
    return parsed.tool === "none" || validateModelOutput(parsed,tools).tool === "none";
  } catch {
    return true;
  }
});
console.log(`${invalidPass ? "PASS" : "FAIL"} | malformed or invalid LLM output is rejected safely`);
if (!invalidPass) process.exitCode = 1;

const response = await fetch(`${base}/api/tools`);
const serverTools = await response.json();
const unknownToolPass = response.ok &&
  serverTools.some((tool) => tool.name === "check_activity_at_place") &&
  !serverTools.some((tool) => tool.name === "invented_tool");
console.log(`${unknownToolPass ? "PASS" : "FAIL"} | server tool list prevents invented tools`);
if (!unknownToolPass) process.exitCode = 1;

const noToolResponse = await fetch(`${base}/api/ask`,{
  method:"POST",
  headers:{ "Content-Type":"application/json" },
  body:JSON.stringify({text:"What is the weather?",session_id:"phase5-test"})
});
const noTool = await noToolResponse.json();
console.log(`${noTool.json?.error_code === "E001" ? "PASS" : "FAIL"} | no matching tool returns friendly E001`);
if (noTool.json?.error_code !== "E001") process.exitCode = 1;
