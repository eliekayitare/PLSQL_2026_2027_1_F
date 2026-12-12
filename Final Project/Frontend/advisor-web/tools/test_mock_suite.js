import assert from "node:assert/strict";
import {spawn,spawnSync} from "node:child_process";
import net from "node:net";
import path from "node:path";
import {fileURLToPath} from "node:url";

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)),"..");
const scripts = [
  "test_picker_rules.js",
  "test_try_tools.js",
  "test_groq.js",
  "test_llm_route.js",
  "test_phase1.js",
  "test_phase2.js",
  "test_phase3.js",
  "test_phase5.js",
  "test_trace.js",
  "test_trace_ui.js",
  "test_answer_context.js",
  "test_answer_details.js",
  "test_render_route.js"
];

async function findPort() {
  const server = net.createServer();
  await new Promise((resolve,reject) => {
    server.once("error",reject);
    server.listen(0,"127.0.0.1",resolve);
  });
  const port = server.address().port;
  await new Promise((resolve,reject) => server.close((error) => error ? reject(error) : resolve()));
  return port;
}

const port = await findPort();
const env = {
  ...process.env,
  MODE:"mock",
  PICKER:"rules",
  PORT:String(port),
  TEST_BASE_URL:`http://127.0.0.1:${port}`,
  TEST_ADMIN_PASSPHRASE:"change-this-passphrase",
  ADMIN_PASSPHRASE:"change-this-passphrase",
  GROQ_API_KEYS:"",
  LLM_API_KEY:"",
  GROQ_MODEL:"",
  GROQ_FALLBACK_MODEL:""
};
for (let index = 1; index <= 10; index++) env[`GROQ_KEY_${index}`] = "";

const server = spawn(process.execPath,["server/server.js"],{
  cwd:root,
  env,
  stdio:["ignore","pipe","pipe"]
});
let serverOutput = "";
server.stdout.setEncoding("utf8").on("data",(chunk) => {serverOutput += chunk;});
server.stderr.setEncoding("utf8").on("data",(chunk) => {serverOutput += chunk;});
const serverClosed = new Promise((resolve) => server.once("close",resolve));

async function stopServer() {
  if (server.exitCode === null) {
    server.kill("SIGTERM");
    await serverClosed;
  }
}

try {
  let health = null;
  for (let attempt = 0; attempt < 60; attempt++) {
    if (server.exitCode !== null) throw new Error(`Mock server exited early: ${serverOutput}`);
    try {
      const response = await fetch(`${env.TEST_BASE_URL}/api/health`);
      if (response.ok) {
        health = await response.json();
        break;
      }
    } catch {}
    await new Promise((resolve) => setTimeout(resolve,100));
  }
  assert.equal(health?.mode,"mock","The npm test server must confirm mock mode before tests run.");
  assert.equal(health?.oracle,"mock","The npm test server must not connect to Oracle.");

  for (const script of scripts) {
    const result = spawnSync(process.execPath,[path.join(root,"tools",script)],{
      cwd:root,
      env,
      stdio:"inherit"
    });
    if (result.error) throw result.error;
    if (result.status !== 0) throw new Error(`${script} failed with status ${result.status}.`);
  }
  console.log(`PASS | ${scripts.length} test programs ran against isolated mock services`);
} finally {
  await stopServer();
}
