import assert from "node:assert/strict";
import {spawn} from "node:child_process";
import net from "node:net";
import path from "node:path";
import {fileURLToPath,pathToFileURL} from "node:url";
import {renderAnswer,renderNotices} from "../server/templates.js";

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)),"..");
const serverPath = path.join(root,"server","server.js");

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

const port = await findPort();
const child = spawn(process.execPath,[serverPath],{
  cwd:root,
  env:{...process.env,MODE:"mock",PICKER:"rules",PORT:String(port),GROQ_API_KEYS:"",LLM_API_KEY:""},
  stdio:["ignore","pipe","pipe"]
});
let output = "";
child.stdout.setEncoding("utf8").on("data",(chunk) => { output += chunk; });
child.stderr.setEncoding("utf8").on("data",(chunk) => { output += chunk; });
const closed = new Promise((resolve) => child.once("close",resolve));
const baseUrl = `http://127.0.0.1:${port}`;

async function stop() {
  if (child.exitCode === null) {
    child.kill("SIGTERM");
    await closed;
  }
}

async function post(body) {
  return fetch(`${baseUrl}/api/render`,{
    method:"POST",
    headers:{"Content-Type":"application/json"},
    body:JSON.stringify(body)
  });
}

try {
  let ready = false;
  for (let attempt = 0; attempt < 60; attempt++) {
    if (child.exitCode !== null) throw new Error(`Mock server exited early: ${output}`);
    try {
      const response = await fetch(`${baseUrl}/api/health`);
      if (response.ok) {
        ready = true;
        break;
      }
    } catch {}
    await new Promise((resolve) => setTimeout(resolve,100));
  }
  assert.ok(ready,"mock server did not start");

  const answer = {
    status:"OK",
    tool:"check_activity_at_place",
    verdict:"YES",
    activity:{activity:"Bakery"},
    place:{sector:"Remera",district:"Gasabo"},
    zoning:{status:"Allowed"},
    notices:[{message:"Check local requirements."}],
    request_id:"above-1"
  };
  const reference = {...answer,request_id:"above-2"};
  const pastedOutput = `SQL Developer output\n${JSON.stringify(answer)}\n--- plain text (PKG_RENDER) ---\nOld words.`;
  const matchingResponse = await post({json_text:pastedOutput,answer_json:reference,session_id:"render-test"});
  const matching = await matchingResponse.json();
  const expectedText = `${renderAnswer(answer)} ${renderNotices(answer.notices)}`;
  assert.equal(matchingResponse.status,200);
  assert.equal(matching.text,expectedText);
  assert.equal(matching.matches_above,true);
  assert.deepEqual(matching.differing_keys,[]);
  console.log("PASS | SQL Developer output is extracted, rendered, and compared ignoring request_id");

  const changedAnswer = {...answer,place:{...answer.place,sector:"Kimironko"}};
  const differentResponse = await post({
    json_text:JSON.stringify(answer),
    answer_json:changedAnswer
  });
  const different = await differentResponse.json();
  assert.equal(different.matches_above,false);
  assert.deepEqual(different.differing_keys,["place.sector"]);
  console.log("PASS | translate response reports differing JSON paths");

  const wrappedString = await post({
    json_text:'{"status":"ERROR","message":"wrapped\nstring","hint":"line"}'
  });
  assert.equal(wrappedString.status,200);
  assert.match((await wrappedString.json()).text,/wrapped string line/);

  const crlfInput = "{\r\n\"status\":\"ERROR\",\r\n\"message\":\"CRLF result\"\r\n}";
  const crlfResponse = await post({json_text:crlfInput});
  assert.equal(crlfResponse.status,200);
  assert.match((await crlfResponse.json()).text,/CRLF result/);

  const normalizedWhitespace = `\uFEFF\u200B{"status":\u00A0"ERROR","message":"zero-width and space"}\u200D`;
  const normalizedResponse = await post({json_text:normalizedWhitespace});
  assert.equal(normalizedResponse.status,200);
  assert.match((await normalizedResponse.json()).text,/zero-width and space/);

  const curlyQuoteInput = "{“status“:“ERROR“,“message“:“curly quotes“}";
  const curlyResponse = await post({json_text:curlyQuoteInput});
  assert.equal(curlyResponse.status,200);
  assert.match((await curlyResponse.json()).text,/curly quotes/);

  const gridJson = `"{${JSON.stringify({status:"ERROR",message:"grid output"}).slice(1,-1).replaceAll("\"","\"\"")}}}"`;
  const gridResponse = await post({json_text:gridJson});
  assert.equal(gridResponse.status,200);
  assert.match((await gridResponse.json()).text,/grid output/);
  console.log("PASS | wrapped strings, CRLF, normalized whitespace, curly quotes, and grid output translate");

  const twoObjectsResponse = await post({
    json_text:'{"status":"ERROR","message":"first"}\n{"status":"ERROR","message":"second"}'
  });
  const twoObjects = await twoObjectsResponse.json();
  assert.equal(twoObjectsResponse.status,200);
  assert.match(twoObjects.text,/first/);
  assert.equal(twoObjects.notice,"Several JSON objects were pasted; the first one was used.");
  console.log("PASS | the first valid object is used and multiple objects are reported");

  const realSample = {
    status:"OK",
    tool:"check_activity_at_place",
    verdict:"CONDITIONAL",
    place:{sector_id:78,sector:"Remera",district:"Gatsibo"},
    activity:{activity_id:"A007",activity:"Home-based small bakery (electric oven)",typical_kw:4,peak_kw:8},
    zoning:{zoning_group:"home_business",status:"Permitted",allowed_in_zones:"C1B"},
    power:{station_id:4,station:"BYUMBA",station_status:"OVER",loading_pct:83.6,headroom_kw:-203,safe_single_load_kw:0,model_run_id:1},
    reasons:[
      {code:"ZONING_PERMITTED",effect:"ALLOWS",meaning:"The zoning of the sector permits this kind of activity."},
      {code:"STATION_OVER",effect:"CONDITION",meaning:"The serving station is estimated to be over its capacity. REG must confirm before anything new is added."}
    ],
    notices:[],
    request_id:1003
  };
  const sampleResponse = await post({json_text:JSON.stringify(realSample)});
  const sample = await sampleResponse.json();
  assert.equal(sampleResponse.status,200);
  assert.match(sample.text,/Yes, under a condition/);
  console.log("PASS | real conditional-answer sample translates");

  const invalidResponse = await post({json_text:"This has no JSON object"});
  assert.equal(invalidResponse.status,400);
  assert.match((await invalidResponse.json()).message,/couldn't find a JSON object/i);
  const cutoffText = '{"status":"ERROR","message":"cut off"';
  const cutoffResponse = await post({json_text:cutoffText});
  assert.equal(cutoffResponse.status,400);
  assert.equal(
    (await cutoffResponse.json()).message,
    `The pasted result looks cut off at character ${cutoffText.length}. Copy the whole line from Script Output (click inside the output and press Ctrl+A, then Ctrl+C).`
  );
  const invalidObjectResponse = await post({json_text:'{"status":"ERROR","message":}'});
  const invalidObject = await invalidObjectResponse.json();
  assert.equal(invalidObjectResponse.status,400);
  assert.match(invalidObject.message,/JSON-like block of \d+ characters but it failed at character \d+, near:/);
  const arrayResponse = await post({json_text:"[1,2]"});
  assert.equal(arrayResponse.status,400);
  assert.match((await arrayResponse.json()).message,/JSON object/i);
  const errorEnvelopeResponse = await post({
    json_text:'{"status":"ERROR","error_code":"E003","message":"Choose a district.","hint":"Pick one."}'
  });
  const errorEnvelope = await errorEnvelopeResponse.json();
  assert.equal(errorEnvelopeResponse.status,200);
  assert.equal(errorEnvelope.text,"Choose a district. Pick one.");
  console.log("PASS | cutoff, invalid, non-object, and ERROR-envelope cases are handled");

  const largeResponse = await post({json_text:`{"large":"${"x".repeat(200 * 1024)}"}`});
  assert.equal(largeResponse.status,413);
  assert.match((await largeResponse.json()).message,/too large/i);
  console.log("PASS | pasted result is limited to 200 KB");
} finally {
  await stop();
}
