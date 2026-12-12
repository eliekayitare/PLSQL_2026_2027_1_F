import assert from "node:assert/strict";
import fs from "node:fs/promises";
import {
  clearGroqState
} from "../server/picker/llm.js";
import {
  formatTryResult,
  runBatch,
  runQuestion
} from "./try_common.js";

const secret = "local-test-secret";
const cases = JSON.parse(await fs.readFile(new URL("./tricky_questions.json",import.meta.url),"utf8"));
function mockedFetch(testCases) {
  let answerIndex = 0;
  return async (url,options = {}) => {
    if (url === "https://api.groq.com/openai/v1/models") {
      return new Response(JSON.stringify({data:[{id:"test-model"}]}),{status:200});
    }
    assert.equal(url,"https://api.groq.com/openai/v1/chat/completions");
    assert.equal(options.headers.Authorization,`Bearer ${secret}`);
    const testCase = testCases[answerIndex++];
    assert.ok(testCase,"unexpected extra model request");
    const params = Object.fromEntries(Object.entries(testCase.expect_params || {})
      .map(([name,value]) => [`p_${name}`,value]));
    const output = {
      tool:testCase.expect_tool,
      params,
      confidence:testCase.expect_tool === "none" ? "low" : "high",
      clarify:testCase.expect_tool === "none" ? "Ask about a place, activity, power, or outages." : ""
    };
    return new Response(JSON.stringify({
      choices:[{message:{content:JSON.stringify(output)}}]
    }),{status:200});
  };
}

try {
  const summary = await runBatch({
    cases,
    env:{GROQ_API_KEYS:secret,GROQ_MODEL:"test-model"},
    fetchImplementation:mockedFetch(cases),
    log:() => {}
  });
  assert.equal(summary.passed,cases.length,JSON.stringify(summary.results));
  assert.equal(summary.total,cases.length);
  assert.equal(summary.results.find((result) => result.question.length === 500)?.question.length,500);
  const single = await runQuestion("hello",{
    env:{GROQ_API_KEYS:secret,GROQ_MODEL:"test-model"},
    fetchImplementation:mockedFetch([{question:"hello",expect_tool:"none"}]),
    log:() => {}
  });
  assert.equal(single.pass,true);
  assert.equal(single.tool,"none");
  assert.ok(!formatTryResult(single).includes(secret));
  console.log(`PASS | picker try tools validated ${cases.length} cases with mocked HTTP and exposed no key material`);
} finally {
  clearGroqState();
}
