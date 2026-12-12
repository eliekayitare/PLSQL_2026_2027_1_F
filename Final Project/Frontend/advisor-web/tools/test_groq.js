import assert from "node:assert/strict";
import fs from "node:fs/promises";
import {
  clearGroqState,
  chooseModel,
  getGroqStatus,
  initializeGroq,
  isNoneInterpretation,
  parseModelJson,
  pick,
  pickWithRulesFallback,
  readGroqKeys,
  testGroqKey
} from "../server/picker/llm.js";

const tools = JSON.parse(await fs.readFile(new URL("../mock/tools.json",import.meta.url),"utf8"));
const question = "Can I open a bakery in Remera?";
const output = {
  tool:"check_activity_at_place",
  params:{p_place:"Remera",p_activity:"bakery"},
  confidence:"high",
  clarify:""
};
const jsonResponse = (content,status = 200,headers = {}) => new Response(JSON.stringify({
  choices:[{message:{content:typeof content === "string" ? content : JSON.stringify(content)}}]
}),{status,headers});
const modelsResponse = (ids,status = 200) => new Response(JSON.stringify({
  data:ids.map((id) => ({id}))
}),{status});
const envForKeys = (keys,extra = {}) => ({
  GROQ_API_KEYS:keys.join(","),
  GROQ_MODEL:"test-model",
  ...extra
});
let clock = Date.UTC(2026,0,1,12,0,0);
const now = () => clock;
const log = () => {};
const modelsFetcher = async (url) => {
  assert.equal(url,"https://api.groq.com/openai/v1/models");
  return modelsResponse(["llama-3.3-70b-versatile","llama-3.1-8b-instant"]);
};

assert.deepEqual(readGroqKeys({
  GROQ_API_KEYS:"first, second, first, ",
  GROQ_KEY_1:"second",
  GROQ_KEY_2:"third",
  GROQ_KEY_10:"fourth",
  LLM_API_KEY:"legacy"
}),["first","second","third","fourth","legacy"]);
assert.equal(chooseModel([
  {id:"llama-3.1-8b-instant"},
  {id:"llama-3.3-70b-versatile"}
]),"llama-3.3-70b-versatile");
assert.equal(chooseModel([
  {id:"whisper-model"},
  {id:"guard-model"},
  {id:"some-chat-model"}
]),"some-chat-model");
console.log("PASS | key sources deduplicate and model preferences are applied");

clearGroqState();
let startup = await initializeGroq({
  env:envForKeys(["secret-one","secret-two"]),
  now,
  log,
  fetchImplementation:modelsFetcher
});
assert.equal(startup.keys.length,2);
assert.equal(startup.model,"test-model");
let firstRequestUrl;
const keyOneAccepted = await pick(question,tools,{
  now,
  log,
  fetchImplementation:async (url,options) => {
    firstRequestUrl = url;
    assert.equal(options.headers.Authorization,"Bearer secret-one");
    const body = JSON.parse(options.body);
    assert.equal(body.model,"test-model");
    assert.equal(body.temperature,0);
    assert.deepEqual(body.response_format,{type:"json_object"});
    assert.ok(body.messages[0].content.includes("Reply with one JSON object and nothing else"));
    assert.ok(body.messages[1].content.includes(question));
    assert.ok(!body.messages[1].content.includes("PKG_"));
    return jsonResponse(output);
  }
});
assert.equal(firstRequestUrl,"https://api.groq.com/openai/v1/chat/completions");
assert.equal(keyOneAccepted.provider,"groq");
assert.equal(keyOneAccepted.keyLabel,"key 1");
assert.equal(keyOneAccepted.tool,"check_activity_at_place");
assert.deepEqual(keyOneAccepted.params,{place:"Remera",activity:"bakery"});
assert.deepEqual(keyOneAccepted.attempts,[{label:"key 1",outcome:"accepted"}]);
assert.equal(keyOneAccepted.raw,JSON.stringify(output));
assert.ok(!JSON.stringify(keyOneAccepted).includes("secret-one"));
console.log("PASS | key 1 succeeds and trace exposes only its label");

clearGroqState();
clock = Date.UTC(2026,0,1,12,0,0);
startup = await initializeGroq({
  env:envForKeys(["secret-one","secret-two"]),
  now,
  log,
  fetchImplementation:modelsFetcher
});
const order = [];
const failover = await pick(question,tools,{
  now,
  log,
  fetchImplementation:async (url,options) => {
    const authorization = options.headers.Authorization;
    order.push(authorization.endsWith("secret-one") ? "key 1" : "key 2");
    if (authorization.endsWith("secret-one")) return jsonResponse({error:{message:"rate limit exceeded"}},429,{"retry-after":"90"});
    return jsonResponse(output);
  }
});
assert.deepEqual(order,["key 1","key 2"]);
assert.equal(failover.keyLabel,"key 2");
assert.deepEqual(failover.attempts,[
  {label:"key 1",outcome:"rate-limited"},
  {label:"key 2",outcome:"accepted"}
]);
assert.match(getGroqStatus(clock).keys[0].state,/^COOLING until /);
assert.equal(getGroqStatus(clock).keys[0].last_result,"rate-limited");
console.log("PASS | 429 cools key 1 and key 2 succeeds in the same request");

order.length = 0;
const sticky = await pick(question,tools,{
  now,
  log,
  fetchImplementation:async (url,options) => {
    order.push(options.headers.Authorization.endsWith("secret-one") ? "key 1" : "key 2");
    return jsonResponse(output);
  }
});
assert.equal(sticky.keyLabel,"key 2");
assert.deepEqual(order,["key 2"]);
clock += 91_000;
order.length = 0;
const expiredCooldown = await pick(question,tools,{
  now,
  log,
  fetchImplementation:async (url,options) => {
    order.push(options.headers.Authorization.endsWith("secret-one") ? "key 1" : "key 2");
    return jsonResponse(output);
  }
});
assert.equal(expiredCooldown.keyLabel,"key 1");
assert.deepEqual(order,["key 1"]);
console.log("PASS | sticky rotation and expired cooldown restore key 1 preference");

clearGroqState();
clock = Date.UTC(2026,0,1,12,0,0);
await initializeGroq({
  env:envForKeys(["daily-key"],{GROQ_MODEL:"main-model",GROQ_FALLBACK_MODEL:"backup-model"}),
  now,
  log,
  fetchImplementation:modelsFetcher
});
await pickWithRulesFallback(question,tools,{
  now,
  log,
  fetchImplementation:async () => new Response(
    JSON.stringify({error:{message:"requests per day quota exceeded"}}),
    {status:429}
  )
});
assert.match(getGroqStatus(clock).keys[0].state,/^COOLING until /);
clock += 59 * 60 * 1000;
assert.match(getGroqStatus(clock).keys[0].state,/^COOLING until /);
clock += 2 * 60 * 1000;
assert.equal(getGroqStatus(clock).keys[0].state,"ACTIVE");
console.log("PASS | daily quota limit cools the key for one hour");

clearGroqState();
clock = Date.UTC(2026,0,1,12,0,0);
await initializeGroq({
  env:envForKeys(["secret-one","secret-two"],{GROQ_MODEL:"main-model",GROQ_FALLBACK_MODEL:"backup-model"}),
  now,
  log,
  fetchImplementation:modelsFetcher
});
const allLimitedCalls = [];
const allLimited = await pickWithRulesFallback(question,tools,{
  now,
  log,
  fetchImplementation:async (url,options) => {
    const body = JSON.parse(options.body);
    allLimitedCalls.push(`${body.model}:${options.headers.Authorization.endsWith("secret-one") ? "1" : "2"}`);
    return jsonResponse({error:{message:"tokens per minute limit"}},429);
  }
});
assert.equal(allLimited.pickerUsed,"rules");
assert.equal(allLimited.pickerNote,"The assistant is rate limited; used the basic reader.");
assert.equal(allLimited.picked.tool,"check_activity_at_place");
assert.deepEqual(allLimitedCalls,[
  "main-model:1","main-model:2","backup-model:1","backup-model:2"
]);
assert.ok(allLimited.pickerTrace.attempts.every((attempt) => attempt.outcome === "rate-limited"));
console.log("PASS | all keys rate limited uses fallback model then basic reader");

clearGroqState();
clock = Date.UTC(2026,0,1,12,0,0);
await initializeGroq({
  env:envForKeys(["very-secret-401"]),
  now,
  log,
  fetchImplementation:modelsFetcher
});
let rejectionLog = "";
const rejected = await pickWithRulesFallback(question,tools,{
  now,
  log:(message) => { rejectionLog += message; },
  fetchImplementation:async () => jsonResponse({error:{message:"do not print provider body"}},401)
});
assert.equal(rejected.pickerNote,"The assistant is not set up correctly; used the basic reader.");
assert.equal(getGroqStatus(clock).keys[0].state,"REJECTED");
assert.equal(getGroqStatus(clock).keys[0].last_result,"rejected");
assert.ok(!rejectionLog.includes("very-secret-401"));
assert.ok(!JSON.stringify(rejected).includes("very-secret-401"));
assert.ok(!JSON.stringify(getGroqStatus(clock)).includes("very-secret-401"));
console.log("PASS | 401 rejects key without exposing it in logs or outputs");

const fenced = parseModelJson(`Result follows:\n\`\`\`json\n${JSON.stringify(output)}\n\`\`\``);
assert.equal(fenced.tool,"check_activity_at_place");
console.log("PASS | JSON inside code fences is parsed");

clearGroqState();
clock = Date.UTC(2026,0,1,12,0,0);
const discovered = await initializeGroq({
  env:{GROQ_API_KEYS:"discover-key"},
  now,
  log,
  fetchImplementation:async (url) => {
    assert.equal(url,"https://api.groq.com/openai/v1/models");
    return modelsResponse([
      "whisper-large-v3",
      "qwen/qwen3-32b",
      "llama-3.1-8b-instant",
      "llama-3.3-70b-versatile"
    ]);
  }
});
assert.equal(discovered.model,"llama-3.3-70b-versatile");
assert.equal(discovered.model_source,"auto");
assert.equal(discovered.fallback_model,"llama-3.1-8b-instant");
console.log("PASS | model discovery applies preference order and fallback model");

clearGroqState();
const defaulted = await initializeGroq({
  env:{GROQ_API_KEYS:"discover-key"},
  now,
  log,
  fetchImplementation:async () => new Response("unavailable",{status:503})
});
assert.equal(defaulted.model,"llama-3.3-70b-versatile");
assert.equal(defaulted.model_source,"auto");
console.log("PASS | unavailable model list uses the specified default");

clearGroqState();
const explicit = await initializeGroq({
  env:{GROQ_API_KEYS:"discover-key",GROQ_MODEL:"user-model"},
  now,
  log,
  fetchImplementation:async () => modelsResponse(["llama-3.1-8b-instant","user-model"])
});
assert.equal(explicit.model,"user-model");
assert.equal(explicit.model_source,"from .env");
assert.equal(explicit.fallback_model,"llama-3.1-8b-instant");
console.log("PASS | explicit model overrides auto selection");

clearGroqState();
const noKey = await initializeGroq({env:{},now,log,fetchImplementation:async () => {
  throw new Error("No fetch expected without keys");
}});
assert.equal(noKey.keys.length,0);
assert.equal(noKey.model,"llama-3.3-70b-versatile");
const disabled = await pickWithRulesFallback(question,tools,{log});
assert.equal(disabled.pickerUsed,"rules");
assert.equal(disabled.pickerNote,"The assistant is not set up correctly; used the basic reader.");
console.log("PASS | no key disables LLM and uses rules");

clearGroqState();
clock = Date.UTC(2026,0,1,12,0,0);
await initializeGroq({
  env:envForKeys(["none-key"]),
  now,
  log,
  fetchImplementation:modelsFetcher
});
const nonsense = await pick("What is the weather?",tools,{
  now,
  log,
  fetchImplementation:async () => jsonResponse({
    tool:"none",params:{},confidence:"low",clarify:"Ask about a place, activity, power, or outages."
  })
});
assert.equal(nonsense.tool,"none");
assert.equal(nonsense.clarify,"Ask about a place, activity, power, or outages.");
let oracleCallCount = 0;
if (!isNoneInterpretation(nonsense)) oracleCallCount++;
assert.equal(oracleCallCount,0);
console.log("PASS | nonsense is classified none before any tool execution");

clearGroqState();
clock = Date.UTC(2026,0,1,12,0,0);
await initializeGroq({
  env:envForKeys(["test-key"]),
  now,
  log,
  fetchImplementation:modelsFetcher
});
const tested = await testGroqKey("key 1",{
  now,
  log,
  fetchImplementation:async (url,options) => {
    assert.equal(options.headers.Authorization,"Bearer test-key");
    return jsonResponse('{"ok":true}');
  }
});
assert.equal(tested.result,"ok");
assert.ok(!JSON.stringify(getGroqStatus(clock)).includes("test-key"));
console.log("PASS | admin key test only returns a safe result");

clearGroqState();
clock = 0;
const refreshCalls = [];
await initializeGroq({
  env:{GROQ_API_KEYS:"model-refresh-key"},
  now,
  log,
  fetchImplementation:async (url) => {
    refreshCalls.push(url);
    if (url.endsWith("/models")) return modelsResponse(["llama-3.3-70b-versatile"]);
    return jsonResponse({error:{message:"model not found"}},404);
  }
});
clock += 60 * 60 * 1000 + 1;
const staleModel = await pickWithRulesFallback(question,tools,{
  now,
  log,
  fetchImplementation:async (url) => {
    refreshCalls.push(url);
    if (url.endsWith("/models")) return modelsResponse(["llama-3.1-8b-instant"]);
    return jsonResponse({error:{message:"model not found"}},404);
  }
});
assert.equal(staleModel.pickerUsed,"rules");
assert.equal(getGroqStatus(clock).model,"llama-3.1-8b-instant");
assert.equal(refreshCalls.filter((url) => url.endsWith("/models")).length,2);
clock += 1000;
await pickWithRulesFallback(question,tools,{
  now,
  log,
  fetchImplementation:async (url) => {
    refreshCalls.push(url);
    if (url.endsWith("/models")) return modelsResponse(["llama-3.3-70b-versatile"]);
    return jsonResponse({error:{message:"model not found"}},404);
  }
});
assert.equal(refreshCalls.filter((url) => url.endsWith("/models")).length,2);
console.log("PASS | missing models refresh at most once per hour");
