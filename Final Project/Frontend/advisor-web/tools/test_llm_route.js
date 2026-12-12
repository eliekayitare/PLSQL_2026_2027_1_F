import assert from "node:assert/strict";
import {spawn} from "node:child_process";
import net from "node:net";
import path from "node:path";
import {fileURLToPath,pathToFileURL} from "node:url";

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)),"..");
const serverPath = path.join(root,"server","server.js");
const fetchMockPath = path.join(root,"tools","mock_groq_fetch.js");
const apiKeys = ["route-test-key-1","route-test-key-2"];
const question = "Can I open a bakery in Remera?";

async function findPort() {
  const probe = net.createServer();
  await new Promise((resolve,reject) => {
    probe.once("error",reject);
    probe.listen(0,"127.0.0.1",resolve);
  });
  const port = probe.address().port;
  await new Promise((resolve,reject) => probe.close((error) => error ? reject(error) : resolve()));
  return port;
}

async function startServer() {
  const port = await findPort();
  const env = {
    ...process.env,
    MODE:"mock",
    PICKER:"llm",
    PORT:String(port),
    GROQ_API_KEYS:apiKeys.join(","),
    GROQ_MODEL:"",
    GROQ_FALLBACK_MODEL:"",
    LLM_API_KEY:"",
    MOCK_GROQ_SCENARIO:"multi"
  };
  for (let index = 1; index <= 10; index++) env[`GROQ_KEY_${index}`] = "";

  const child = spawn(process.execPath,[
    "--import",
    pathToFileURL(fetchMockPath).href,
    serverPath
  ],{cwd:root,env,stdio:["ignore","pipe","pipe"]});
  let output = "";
  child.stdout.setEncoding("utf8").on("data",(chunk) => { output += chunk; });
  child.stderr.setEncoding("utf8").on("data",(chunk) => { output += chunk; });
  const closed = new Promise((resolve) => child.once("close",resolve));
  const baseUrl = `http://127.0.0.1:${port}`;

  for (let attempt = 0; attempt < 60; attempt++) {
    if (child.exitCode !== null) throw new Error(`Mock server exited early: ${output}`);
    try {
      const response = await fetch(`${baseUrl}/api/health`);
      if (response.ok) {
        assert.match(output,/Groq model: openai\/gpt-oss-20b \(auto\), keys: 2/);
        return {
          baseUrl,
          output:() => output,
          stop:async () => {
            if (child.exitCode === null) {
              child.kill("SIGTERM");
              await closed;
            }
          }
        };
      }
    } catch {}
    await new Promise((resolve) => setTimeout(resolve,100));
  }
  child.kill("SIGTERM");
  await closed;
  throw new Error(`Mock server did not become ready: ${output}`);
}

const cases = [
  {
    scenario:"success",
    label:"llm route accepts a valid Groq answer",
    check:(payload) => payload.trace?.picker_used === "llm" &&
      payload.json?.status === "OK" &&
      payload.trace?.key_label === "key 1" &&
      payload.trace?.question === question &&
      payload.trace?.interpretation?.params?.place === "Remera" &&
      payload.trace?.raw_picker_json?.includes('"tool":"check_activity_at_place"') &&
      payload.trace?.database_call?.startsWith("PKG_ADVISOR.check_activity_at_place(") &&
      payload.trace?.database_call?.includes("p_place => 'Remera'") &&
      payload.trace?.database_json === JSON.stringify(payload.json) &&
      payload.trace?.rendered_text === payload.text &&
      payload.trace?.renderer === "fixed mock templates"
  },
  {
    scenario:"429-then-next",
    label:"llm route rotates to key 2 after key 1 is rate limited",
    check:(payload) => payload.trace?.picker_used === "llm" &&
      payload.trace?.key_label === "key 2" &&
      payload.trace?.attempts?.map((item) => item.outcome).join(",") === "rate-limited,accepted"
  },
  {
    scenario:"all-429",
    label:"llm route falls back to rules when all keys are rate limited",
    check:(payload) => payload.trace?.picker_used === "rules" &&
      payload.picker_note === "The assistant is rate limited; used the basic reader." &&
      payload.trace?.attempts?.length === 2
  },
  {
    scenario:"bad-json",
    label:"llm route falls back safely on malformed model JSON",
    check:(payload) => payload.trace?.picker_used === "rules" &&
      payload.picker_note === "The assistant could not be reached; used the basic reader." &&
      payload.trace?.attempts?.length === 2
  },
  {
    scenario:"none",
    label:"llm route returns a not-specific answer for tool none",
    check:(payload) => payload.trace?.picker_used === "llm" &&
      payload.json?.tool === "none" &&
      payload.json?.message === "Your question is not specific enough." &&
      payload.trace?.database_call === null &&
      payload.trace?.database_json === null
  },
  {
    scenario:"401",
    label:"llm route falls back safely when keys are rejected",
    check:(payload) => payload.trace?.picker_used === "rules" &&
      payload.picker_note === "The assistant is not set up correctly; used the basic reader." &&
      payload.trace?.attempts?.length === 2
  }
];

const server = await startServer();
try {
  for (const testCase of cases) {
    const sentQuestion = testCase.scenario === "success"
      ? question
      : `${question} [test:${testCase.scenario}]`;
    const response = await fetch(`${server.baseUrl}/api/ask`,{
      method:"POST",
      headers:{"Content-Type":"application/json"},
      body:JSON.stringify({text:sentQuestion,session_id:`llm-route-${testCase.scenario}`})
    });
    const payload = await response.json();
    assert.equal(response.status,200);
    if (testCase.scenario === "success") {
      assert.equal(payload.trace?.question,sentQuestion);
      assert.equal(payload.trace?.interpretation?.params?.place,"Remera");
    }
    assert.ok(testCase.check(payload),testCase.label);
    const serialized = JSON.stringify(payload);
    assert.ok(!apiKeys.some((key) => serialized.includes(key)));
    assert.ok(!apiKeys.some((key) => server.output().includes(key)));
    console.log(`PASS | ${testCase.label}`);
  }
} finally {
  await server.stop();
}
