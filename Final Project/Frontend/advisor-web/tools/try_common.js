import fs from "node:fs/promises";
import {fileURLToPath} from "node:url";
import path from "node:path";
import {
  initializeGroq,
  pickWithRulesFallback
} from "../server/picker/llm.js";

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)),"..");
const toolsPath = path.join(root,"mock","tools.json");
const maxQuestionLength = 500;

export async function createTryPicker(options = {}) {
  const tools = options.tools || JSON.parse(await fs.readFile(toolsPath,"utf8"));
  const env = options.env || process.env;
  const fetchImplementation = options.fetchImplementation || globalThis.fetch;
  const now = options.now || Date.now;
  const log = options.log || (() => {});
  const status = await initializeGroq({env,fetchImplementation,now,log});
  return {
    status,
    pick:async (question) => pickWithRulesFallback(question,tools,{
      fetchImplementation,
      now,
      log
    })
  };
}

export function expandTryQuestion(testCase) {
  if (Number.isInteger(testCase.question_repeat) && testCase.question_repeat > 0) {
    return String(testCase.question || "").repeat(Math.min(testCase.question_repeat,2000));
  }
  return String(testCase.question || "");
}

export async function evaluateCase(testCase,picker) {
  const question = expandTryQuestion(testCase).slice(0,maxQuestionLength);
  const result = await picker.pick(question);
  const picked = result.picked;
  const actualTool = picked.tool || "none";
  const actualParams = picked.params || {};
  const expectedParams = testCase.expect_params || {};
  const paramsMatch = Object.entries(expectedParams).every(([name,value]) => actualParams[name] === value);
  const missingMatch = (testCase.expect_missing || []).every((name) =>
    actualParams[name] === undefined || actualParams[name] === null || actualParams[name] === ""
  );
  return {
    pass:actualTool === testCase.expect_tool && paramsMatch && missingMatch,
    question,
    tool:actualTool,
    params:actualParams,
    expected_tool:testCase.expect_tool,
    trace:result.pickerTrace,
    picker_used:result.pickerUsed,
    picker_note:result.pickerNote
  };
}

export async function runBatch(options = {}) {
  const cases = options.cases || JSON.parse(await fs.readFile(
    path.join(root,"tools","tricky_questions.json"),
    "utf8"
  ));
  const picker = options.picker || await createTryPicker(options);
  const results = [];
  for (const testCase of cases) results.push(await evaluateCase(testCase,picker));
  return {results,passed:results.filter((result) => result.pass).length,total:results.length};
}

export async function runQuestion(question,options = {}) {
  const picker = options.picker || await createTryPicker(options);
  const truncatedQuestion = String(question || "").slice(0,maxQuestionLength);
  const result = await picker.pick(truncatedQuestion);
  return {
    pass:true,
    question:truncatedQuestion,
    tool:result.picked.tool || "none",
    params:result.picked.params || {},
    trace:result.pickerTrace,
    picker_used:result.pickerUsed,
    picker_note:result.pickerNote
  };
}

export function formatTryResult(result) {
  const trace = result.trace || {};
  const params = JSON.stringify(result.params);
  const provider = trace.provider || (result.picker_used === "rules" ? "rules" : "unknown");
  const model = trace.model || "none";
  const label = trace.key_label || "none";
  const suffix = result.picker_note ? ` | note=${result.picker_note}` : "";
  return `${result.pass ? "PASS" : "FAIL"} | ${result.question.slice(0,120)} | tool=${result.tool} | params=${params} | picker=${result.picker_used} | provider=${provider} | model=${model} | key=${label}${suffix}`;
}
