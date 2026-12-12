import http from "node:http";
import fs from "node:fs/promises";
import path from "node:path";
import { fileURLToPath } from "node:url";
import dotenv from "dotenv";
import { pick as pickRules } from "./picker/rules.js";
import { normalizePlaceParams, normalizePlaceValue } from "./picker/normalize.js";
import { compareJsonResults, parsePastedJsonWithDetails } from "./render-input.js";
import {
  getGroqStatus,
  initializeGroq,
  isNoneInterpretation,
  pickWithRulesFallback,
  testGroqKey
} from "./picker/llm.js";
import { renderAnswer, renderNotices } from "./templates.js";
import {
  initOracle,
  getOracleHealth,
  callTool,
  mockError,
  renderJson,
  listTables,
  submitContribution,
  listMine,
  adminListPending,
  adminApprove,
  adminReject,
  adminEdit,
  adminAddRow,
  adminHistory,
  adminOverview,
  getWhitelistedToolCallText,
  getWhitelistedToolRunScript,
  renderPastedJson
} from "./oracle.js";

dotenv.config();
const mode = (process.env.MODE || "mock").toLowerCase();
const picker = (process.env.PICKER || process.env.LLM_PROVIDER || "rules").toLowerCase();
const useLlmPicker = picker === "llm" || picker === "gemini";
const port = Number(process.env.PORT || 3000);
const host = "127.0.0.1";
const here = path.dirname(fileURLToPath(import.meta.url));
const root = path.resolve(here, "..");
let tools = [];
let toolsLoadedAt = 0;
const sessions = new Map();
const interpretationCache = new Map();
const mockContributions = [];
let mockContributionSequence = 5000;
const adminSessions = new Map();
let pendingContributions = [];
let changeHistory = [];

await loadTools();
await loadAdminMockData();
await initOracle();
if (useLlmPicker) {
  const groqStatus = await initializeGroq();
  if (!groqStatus.keys.length) {
    console.log("Groq LLM disabled: no API keys configured; rules picker will be used.");
  } else {
    console.log(`Groq model: ${groqStatus.model} (${groqStatus.model_source}), keys: ${groqStatus.keys.length}`);
  }
}
setInterval(loadTools, 5 * 60 * 1000).unref();

const server = http.createServer(async (request, response) => {
  try {
    const url = new URL(request.url, `http://${request.headers.host || "localhost"}`);
    if (request.method === "GET" && url.pathname === "/api/health") {
      const oracleHealth = await getOracleHealth();
      return sendJson(response, 200, {mode,oracle:oracleHealth.oracle,role:oracleHealth.role,tools_loaded:tools.length});
    }
    if (request.method === "GET" && url.pathname === "/api/tools") return sendJson(response, 200, tools);
    if (request.method === "GET" && url.pathname === "/api/contributable") return handleContributable(request,response,url);
    if (request.method === "GET" && url.pathname === "/api/schema") return handleSchema(response);
    if (request.method === "POST" && url.pathname === "/api/contribute") return await handleContribute(request,response,url);
    if (request.method === "GET" && url.pathname === "/api/contributions/me") return handleMyContributions(request,response,url);
    if (request.method === "POST" && url.pathname === "/api/admin/login") return await handleAdminLogin(request,response);
    if (request.method === "POST" && url.pathname === "/api/admin/logout") return await handleAdminLogout(request,response);
    if (request.method === "GET" && url.pathname === "/api/admin/session") return await handleAdminSession(request,response);
    if (request.method === "GET" && url.pathname === "/api/admin/llm_status") return await withAdmin(request,response,() => handleAdminLlmStatus(request,response));
    if (request.method === "POST" && url.pathname === "/api/admin/llm_test") return await withAdmin(request,response,() => handleAdminLlmTest(request,response));
    if (request.method === "GET" && url.pathname === "/api/admin/pending") return await withAdmin(request,response,() => handleAdminPending(request,response,url));
    if (request.method === "POST" && /^\/api\/admin\/approve\/\d+$/.test(url.pathname)) return await withAdmin(request,response,() => handleAdminDecision(request,response,url,"APPROVE"));
    if (request.method === "POST" && /^\/api\/admin\/reject\/\d+$/.test(url.pathname)) return await withAdmin(request,response,() => handleAdminDecision(request,response,url,"REJECT"));
    if (request.method === "POST" && url.pathname === "/api/admin/edit") return await withAdmin(request,response,() => handleAdminEdit(request,response));
    if (request.method === "POST" && url.pathname === "/api/admin/add_row") return await withAdmin(request,response,() => handleAdminAddRow(request,response));
    if (request.method === "GET" && url.pathname === "/api/admin/history") return await withAdmin(request,response,() => handleAdminHistory(request,response,url));
    if (request.method === "GET" && url.pathname === "/api/admin/overview") return await withAdmin(request,response,() => handleAdminOverview(request,response));
    if (request.method === "POST" && url.pathname === "/api/ask") return await handleAsk(request, response);
    if (request.method === "POST" && url.pathname === "/api/render") return await handleRender(request,response);
    if (request.method === "GET") return serveStatic(url.pathname, response);
    sendJson(response, 404, {status:"ERROR",error_code:"E001",message:"I can't help with that kind of question yet.",hint:"Use a page or API route that is available."});
  } catch (error) {
    console.error("Request failed:", error.message);
    const failure = await mockError("E011");
    const isAskRequest = request.method === "POST" &&
      new URL(request.url,`http://${request.headers.host || "localhost"}`).pathname === "/api/ask";
    if (isAskRequest) {
      const context = emptyQueryContext();
      const traceState = {
        question:"",
        pickerUsed:"not_selected",
        decision:"The request failed before question interpretation."
      };
      return sendJson(response,500,await formatResult(failure,"guest",context,null,null,traceState));
    }
    sendJson(response,500,failure);
  }
});

async function handleContributable(request,response,url) {
  if (mode === "live") {
    const sessionId = url.searchParams.get("session_id")?.slice(0,100) || "guest";
    const result = await listTables(sessionId);
    return sendJson(response,result.status === "OK" ? 200 : 502,result);
  }
  const schema = await readMockSchema();
  sendJson(response, 200, schema);
}

async function handleSchema(response) {
  sendJson(response, 200, await readMockSchema());
}

async function handleContribute(request, response, url) {
  const body = await readJsonBody(request);
  const sessionId = typeof body.session_id === "string" ? body.session_id.slice(0,100) : "guest";
  if (!checkContributionRateLimit(sessionId)) {
    return sendJson(response, 429, await mockErrorWithMessage("E011", "Please wait before submitting another contribution.", "The submission limit was reached."));
  }
  if (mode === "live") {
    const result = await submitContribution(sessionId,{
      table:body.table,
      kind:body.kind,
      row_key:body.row_key,
      column:body.column,
      new_value:body.new_value,
      payload:body.payload ? JSON.stringify(body.payload) : null,
      note:body.note
    });
    return sendJson(response,result.status === "OK" ? 200 : 502,result);
  }

  const schema = await readMockSchema();
  const table = schema.tables.find((item) => item.table_name === body.table);
  if (!table) return sendJson(response, 400, await mockErrorWithMessage("E007", "That table cannot receive guest contributions.", "Choose an allowed table."));
  const allowedColumn = table.columns.find((item) => item.column_name === body.column);
  if (!allowedColumn) {
    return sendJson(response, 400, await mockErrorWithMessage("E007", "That column cannot be changed by a guest.", "Choose one of the allowed columns."));
  }
  const kind = String(body.kind || "").toUpperCase();
  if (!["CORRECTION","NEW_ROW","MISSING"].includes(kind)) {
    return sendJson(response, 400, await mockErrorWithMessage("E007", "Choose a valid contribution kind.", "Use Correction, New row or Missing."));
  }
  if (typeof body.row_key !== "string" || !body.row_key.trim() || body.row_key.length > 100) {
    return sendJson(response, 400, await mockErrorWithMessage("E007", "A row key is required.", "Enter or select the record that this contribution concerns."));
  }
  if (typeof body.new_value !== "string" || !body.new_value.trim() || body.new_value.length > 1000) {
    return sendJson(response, 400, await mockErrorWithMessage("E007", "Enter a contribution value.", "The value is required and must be 1,000 characters or fewer."));
  }
  const column = table.columns.find((item) => item.column_name === body.column);
  if (!column) return sendJson(response, 400, await mockErrorWithMessage("E007", "That column is not available.", "Choose a field in the form."));
  if (!validColumnValue(column, body.new_value)) {
    return sendJson(response, 400, await mockErrorWithMessage("E006", "The value for this field is not valid.", "Check the field type and enter a valid value."));
  }
  if (typeof body.note !== "string" || body.note.length > 1000) {
    return sendJson(response, 400, await mockErrorWithMessage("E007", "The note is too long.", "Use 1,000 characters or fewer."));
  }

  const contribution = {
    contribution_id: ++mockContributionSequence,
    table: body.table,
    row_key: body.row_key.trim(),
    column: body.column,
    old_value: body.old_value ? String(body.old_value).slice(0,500) : null,
    new_value: body.new_value.trim(),
    kind,
    note: body.note ? body.note.trim().slice(0,1000) : "",
    submitted_at: new Date().toISOString(),
    status:"PUBLISHED",
    tag:"GUEST_UNVERIFIED",
    session_id:sessionId
  };
  mockContributions.unshift(contribution);
  pendingContributions.unshift({...contribution,status:"PENDING",submitted_at:contribution.submitted_at});
  sendJson(response, 200, {
    status:"OK",
    contribution_id:contribution.contribution_id,
    tag:contribution.tag,
    applied:false,
    published:true,
    message:"Published as: from guest, not verified"
  });
}

async function handleMyContributions(request, response, url) {
  const sessionId = url.searchParams.get("session_id")?.slice(0,100) || "guest";
  const limit = Math.min(Math.max(Number(url.searchParams.get("limit") || 10),1),100);
  if (mode === "live") {
    const result = await listMine(sessionId,limit);
    return sendJson(response,result.status === "OK" ? 200 : 502,result);
  }
  const items = mockContributions.filter((item) => item.session_id === sessionId).slice(0,10);
  const formatted = items.slice(0,limit).map((item) => ({
    contribution_id:item.contribution_id,
    table:item.table,
    kind:item.kind,
    row_key:item.row_key,
    column:item.column,
    new_value:item.new_value,
    status:item.status,
    applied:false,
    submitted_at:item.submitted_at,
    review_note:item.status === "REJECTED" ? "Power value needs confirmation" : null
  }));
  sendJson(response, 200, {status:"OK",items:formatted});
}

async function loadAdminMockData() {
  pendingContributions = JSON.parse(await fs.readFile(path.join(root,"mock","pending.json"),"utf8"));
  changeHistory = JSON.parse(await fs.readFile(path.join(root,"mock","history.json"),"utf8"));
  mockContributionSequence = Math.max(5005,...pendingContributions.map((item) => item.contribution_id));
}

async function handleAdminLogin(request, response) {
  const body = await readJsonBody(request);
  const passphrase = String(body.passphrase || "");
  const expected = process.env.ADMIN_PASSPHRASE || "";
  if (!expected || passphrase !== expected) {
    return sendJson(response, 401, await mockErrorWithMessage("E007","The admin passphrase is not correct.","Try the passphrase configured on the server."));
  }
  const token = cryptoRandomToken();
  const name = String(body.name || "Administrator").trim().slice(0,100) || "Administrator";
  adminSessions.set(token,{name,role:"ADMIN",createdAt:Date.now()});
  response.writeHead(200,{
    "Content-Type":"application/json; charset=utf-8",
    "Cache-Control":"no-store",
    "Set-Cookie":`opa_admin=${token}; HttpOnly; SameSite=Strict; Path=/; Max-Age=28800`
  });
  response.end(JSON.stringify({status:"OK",name,role:"ADMIN"}));
}

async function handleAdminLogout(request, response) {
  const token = getAdminToken(request);
  if (token) adminSessions.delete(token);
  response.writeHead(200,{
    "Content-Type":"application/json; charset=utf-8",
    "Cache-Control":"no-store",
    "Set-Cookie":"opa_admin=; HttpOnly; SameSite=Strict; Path=/; Max-Age=0"
  });
  response.end(JSON.stringify({status:"OK"}));
}

async function handleAdminSession(request, response) {
  const admin = getAdminSession(request);
  if (!admin) return sendJson(response,401,await mockErrorWithMessage("E007","Admin login is required.","Sign in to use the admin pages."));
  sendJson(response,200,{status:"OK",name:admin.name,role:"ADMIN"});
}

function handleAdminLlmStatus(request,response) {
  sendJson(response,200,{status:"OK",...getGroqStatus()});
}

async function handleAdminLlmTest(request,response) {
  const body = await readJsonBody(request);
  if (typeof body.label !== "string" || !/^key \d+$/.test(body.label)) {
    return sendJson(response,400,{status:"ERROR",message:"Choose a listed key to test."});
  }
  const result = await testGroqKey(body.label);
  sendJson(response,200,{status:"OK",result:result.result});
}

async function handleAdminPending(request, response, url) {
  if (mode === "live") {
    const admin = getAdminSession(request);
    const limit = Math.min(Math.max(Number(url.searchParams.get("limit") || 100),1),100);
    const result = await adminListPending(admin.name,limit);
    return sendJson(response,result.status === "OK" ? 200 : 502,result);
  }
  sendJson(response,200,{status:"OK",items:pendingContributions.map(normalizePending)});
}

async function handleAdminDecision(request, response, url, action) {
  const body = await readJsonBody(request);
  const contributionId = Number(url.pathname.split("/").at(-1));
  if (mode === "live") {
    const admin = getAdminSession(request);
    const result = action === "APPROVE"
      ? await adminApprove(admin.name,contributionId,body.note)
      : await adminReject(admin.name,contributionId,body.note);
    return sendJson(response,result.status === "OK" ? 200 : 502,result);
  }
  const index = pendingContributions.findIndex((item) => item.contribution_id === contributionId);
  if (index < 0) return sendJson(response,404,await mockErrorWithMessage("E013","That contribution could not be found.","Refresh the pending list."));
  const note = typeof body.note === "string" ? body.note.trim().slice(0,1000) : "";
  const item = pendingContributions[index];
  const admin = getAdminSession(request);
  pendingContributions.splice(index,1);
  const guest = mockContributions.find((entry) => entry.contribution_id === contributionId);
  if (guest) guest.status = action === "APPROVE" ? "APPROVED" : "REJECTED";
  changeHistory.unshift({
    when:new Date().toISOString(),
    who:admin?.name || "Administrator",
    role:"ADMIN",
    table:item.table,
    row_key:item.row_key,
    action,
    old_value:item.old_value,
    new_value:item.new_value,
    contribution_id:contributionId,
    note
  });
  sendJson(response,200,{status:"OK",contribution_id:contributionId,action,note});
}

async function handleAdminEdit(request, response) {
  const body = await readJsonBody(request);
  if (mode === "live") {
    const admin = getAdminSession(request);
    const result = await adminEdit(admin.name,body);
    return sendJson(response,result.status === "OK" ? 200 : 502,result);
  }
  const schema = await readMockSchema();
  const table = schema.tables.find((item) => item.table_name === body.table);
  if (!table) return sendJson(response,400,await mockErrorWithMessage("E007","That table is outside the admin edit scope.","Choose an allowed table."));
  const column = table.columns.find((item) => item.column_name === body.column);
  if (!column) {
    return sendJson(response,400,await mockErrorWithMessage("E007","That column is outside the admin edit scope.","Choose an allowed column."));
  }
  if (typeof body.row_key !== "string" || !body.row_key.trim()) {
    return sendJson(response,400,await mockErrorWithMessage("E007","More information is needed.","Choose a row and column."));
  }
  if (typeof body.new_value !== "string" || !validColumnValue(column,body.new_value)) {
    return sendJson(response,400,await mockErrorWithMessage("E006","The new value is not valid.","Check the field type and value."));
  }
  const admin = getAdminSession(request);
  const oldValue = typeof body.old_value === "string" ? body.old_value : null;
  const note = typeof body.note === "string" ? body.note.trim().slice(0,1000) : "";
  changeHistory.unshift({
    when:new Date().toISOString(),
    who:admin?.name || "Administrator",
    role:"ADMIN",
    table:body.table,
    row_key:body.row_key.trim(),
    action:"EDIT",
    old_value:oldValue,
    new_value:body.new_value,
    contribution_id:null,
    note
  });
  sendJson(response,200,{status:"OK",table:body.table,row_key:body.row_key,column:body.column,new_value:body.new_value});
}

async function handleAdminHistory(request,response,url) {
  const table = url.searchParams.get("table");
  const rowKey = url.searchParams.get("row_key");
  const limit = Math.min(Math.max(Number(url.searchParams.get("limit") || 10),1),100);
  if (mode === "live") {
    const admin = getAdminSession(request);
    const result = await adminHistory(admin.name,table,rowKey,limit);
    return sendJson(response,result.status === "OK" ? 200 : 502,result);
  }
  let items = changeHistory;
  if (table) items = items.filter((item) => item.table === table);
  if (rowKey) items = items.filter((item) => item.row_key === rowKey);
  sendJson(response,200,{status:"OK",items:items.slice(0,limit).map(normalizeHistory)});
}

function normalizePending(item) {
  return {
    contribution_id:item.contribution_id,
    table:item.table,
    row_key:item.row_key,
    column:item.column,
    old_value:item.old_value ?? null,
    new_value:item.new_value,
    kind:item.kind,
    note:item.note || "",
    submitted_at:item.submitted_at,
    status:item.status
  };
}

function normalizeHistory(item) {
  return {
    changed_at:item.changed_at || item.when,
    actor:item.actor || item.who,
    role:item.role,
    event:item.event || item.action,
    table:item.table,
    row_key:item.row_key,
    column:item.column ?? null,
    old_value:item.old_value ?? null,
    new_value:item.new_value,
    contribution_id:item.contribution_id ?? null,
    note:item.note || ""
  };
}

async function handleAdminAddRow(request, response) {
  const body = await readJsonBody(request);
  if (mode === "live") {
    const admin = getAdminSession(request);
    const result = await adminAddRow(admin.name,body);
    return sendJson(response,result.status === "OK" ? 200 : 502,result);
  }
  const schema = await readMockSchema();
  const table = schema.tables.find((item) => item.table_name === body.table);
  if (!table) return sendJson(response,400,await mockErrorWithMessage("E022","That table is outside the allowed scope.","Choose a table from the allowed list."));
  const payload = body.payload && typeof body.payload === "object" ? body.payload : {};
  const missing = table.columns.filter((column) => column.required_on_new && (
    payload[column.column_name] === undefined ||
    payload[column.column_name] === null ||
    String(payload[column.column_name]).trim() === ""
  ));
  if (missing.length) return sendJson(response,400,await mockErrorWithMessage("E027","A required field is missing.","Complete all required fields."));
  const admin = getAdminSession(request);
  const rowKey = table.key_columns.map((key) => String(payload[key] ?? "")).filter(Boolean).join(":");
  if (!rowKey) return sendJson(response,400,await mockErrorWithMessage("E018","The row key is missing or not valid.","Provide the key columns shown by the form."));
  changeHistory.unshift({
    changed_at:new Date().toISOString(),
    actor:admin?.name || "Administrator",
    role:"ADMIN",
    event:"ADD_ROW",
    table:table.table_name,
    row_key:rowKey,
    column:null,
    old_value:null,
    new_value:JSON.stringify(payload),
    contribution_id:null,
    note:typeof body.note === "string" ? body.note.slice(0,1000) : ""
  });
  sendJson(response,200,{status:"OK",table:table.table_name,row_key:rowKey,applied:true,published:false,message:"The row was added."});
}

async function handleAdminOverview(request,response) {
  if (mode === "live") {
    const admin = getAdminSession(request);
    const result = await adminOverview(admin.name);
    return sendJson(response,result.status === "OK" ? 200 : 502,result);
  }
  const approved = changeHistory.filter((item) => item.event === "APPROVE" || item.action === "APPROVE").length;
  const rejected = changeHistory.filter((item) => item.event === "REJECT" || item.action === "REJECT").length;
  const editsLastHour = changeHistory.filter((item) => {
    if (item.event !== "EDIT" && item.action !== "EDIT") return false;
    const when = item.changed_at || item.when;
    return when && Date.now() - Date.parse(when) <= 60 * 60 * 1000;
  }).length;
  sendJson(response,200,{
    status:"OK",
    pending:pendingContributions.length,
    approved,
    rejected,
    applied_unverified:mockContributions.filter((item) => item.applied).length,
    edits_last_hour:editsLastHour
  });
}

async function withAdmin(request, response, handler) {
  if (!getAdminSession(request)) {
    sendJson(response,401,await mockErrorWithMessage("E007","Admin login is required.","Sign in to use admin endpoints."));
    return;
  }
  await handler();
}

function getAdminSession(request) {
  const token = getAdminToken(request);
  return token ? adminSessions.get(token) : null;
}

function getAdminToken(request) {
  const cookie = request.headers.cookie || "";
  const match = cookie.split(";").map((part) => part.trim()).find((part) => part.startsWith("opa_admin="));
  return match ? match.slice("opa_admin=".length) : null;
}

function cryptoRandomToken() {
  return globalThis.crypto?.randomUUID ? globalThis.crypto.randomUUID() : `${Date.now()}-${Math.random()}`;
}

async function handleAsk(request, response) {
  const body = await readJsonBody(request);
  const text = typeof body.text === "string" ? body.text.trim().slice(0, 500) : "";
  const sessionId = typeof body.session_id === "string" ? body.session_id.slice(0, 100) : "guest";
  let context = emptyQueryContext();
  context.original_text = text;
  if (!text) return sendJson(response, 400, await formatResult(await mockError("E007"), sessionId, context));
  if (mode === "live" && tools.length === 0) {
    return sendJson(response, 503, await formatResult(await mockError("E011"), sessionId, context));
  }

  if (!checkRateLimit(sessionId)) {
    return sendJson(response, 429, await formatResult({
      status:"ERROR",error_code:"E011",message:"Please wait a moment before asking again.",hint:"You have made several requests too quickly."
    }, sessionId, context));
  }

  const errorMatch = text.match(/(?:test\s+)?error\s+(E\d{3})/i);
  if (mode === "mock" && errorMatch) {
    const code = errorMatch[1].toUpperCase();
    const known = await readMockErrors();
    if (known[code]) return sendJson(response, 200, await formatResult(await mockError(code), sessionId, context));
  }

  const hasStructuredQuery = typeof body.tool === "string" && body.params && typeof body.params === "object";
  if (!hasStructuredQuery && text.toLowerCase().includes("ambiguous place")) {
    const tool = {name:"check_activity_at_place"};
    const params = {place:"ambiguous",activity:"ambiguous"};
    const result = await callTool(tool,params,text,sessionId);
    context = makeQueryContext(tool.name,params,text);
    const traceState = makeTraceState(text,{tool:tool.name,params},"rules",null,tools);
    traceState.databaseCall = getWhitelistedToolCallText(tool.name,params,text);
    traceState.databaseJson = getRawDatabaseJson(result);
    return sendJson(response,200,await formatResult(result,sessionId,context,null,null,traceState));
  }
  if (!hasStructuredQuery && text.toLowerCase().includes("ambiguous activity")) {
    const tool = {name:"check_activity_at_place"};
    const params = {place:"ambiguous",activity:"ambiguous"};
    const result = await callTool(tool,params,text,sessionId);
    result.error_code = "E005";
    result.message = "Several activities match what you described.";
    result.hint = "Pick the closest one from the list.";
    result.candidates = [
      {activity_id:"A108",activity:"Bakery",scale:"Commercial",typical_kw:55,peak_kw:80},
      {activity_id:"A109",activity:"Cold storage",scale:"Industrial",typical_kw:80,peak_kw:140}
    ];
    context = makeQueryContext(tool.name,params,text);
    const traceState = makeTraceState(text,{tool:tool.name,params},"rules",null,tools);
    traceState.databaseCall = getWhitelistedToolCallText(tool.name,params,text);
    traceState.databaseJson = getRawDatabaseJson(result);
    return sendJson(response,200,await formatResult(result,sessionId,context,null,null,traceState));
  }

  let picked;
  let pickerNote = null;
  let pickerTrace = null;
  let pickerUsed = "rules";
  if (typeof body.tool === "string" && body.params && typeof body.params === "object" && !Array.isArray(body.params)) {
    const selectedTool = tools.find((item) => item.name === body.tool);
    const allowedNames = new Set((selectedTool?.params || []).map((definition) => definition.name));
    const structuredParams = {...body.params};
    if (body.tool === "find_activity" && structuredParams.activity && !structuredParams.text) {
      structuredParams.text = structuredParams.activity;
    }
    picked = {
      tool:body.tool,
      params:Object.fromEntries(Object.entries(structuredParams).filter(([name]) => name !== "tool" && name !== "original_text" && allowedNames.has(name)))
    };
    pickerUsed = "structured";
  } else if (useLlmPicker) {
    const cached = getCachedInterpretation(sessionId,text);
    if (cached) {
      picked = cached.picked;
      pickerNote = cached.pickerNote;
      pickerTrace = cached.pickerTrace;
      pickerUsed = cached.pickerUsed;
    } else {
      const result = await pickWithRulesFallback(text,tools);
      picked = result.picked;
      pickerNote = result.pickerNote;
      pickerTrace = result.pickerTrace;
      pickerUsed = result.pickerUsed;
      cacheInterpretation(sessionId,text,{picked,pickerNote,pickerUsed,pickerTrace});
    }
  } else {
    picked = pickRules(text,tools);
  }
  picked = {...picked,params:normalizePlaceParams(picked.params)};
  const originalText = typeof body.params?.original_text === "string" ? body.params.original_text : text;
  context = makeQueryContext(picked.tool, picked.params, originalText);
  const traceState = makeTraceState(originalText,picked,pickerUsed,pickerTrace,tools);
  if (pickerUsed === "llm" && (isNoneInterpretation(picked) || !picked.tool)) {
    traceState.decision = picked.tool === "none"
      ? "The model selected none; clarification was returned and no database function was called."
      : "The model selection failed server validation; no database function was called.";
    return sendJson(response,200,await formatResult(makeNotSpecificAnswer(picked),sessionId,context,pickerNote,pickerTrace,traceState));
  }
  if (!picked.tool) {
    traceState.decision = "The basic reader found no approved function to run.";
    return sendJson(response,200,await formatResult(await mockError("E001"),sessionId,context,pickerNote,pickerTrace,traceState));
  }

  const tool = tools.find((item) => item.name === picked.tool);
  if (!tool) {
    traceState.decision = "The selected function is not in the server whitelist; no database function was called.";
    return sendJson(response,200,await formatResult(await mockError("E001"),sessionId,context,pickerNote,pickerTrace,traceState));
  }
  if (!tool.enabled) {
    traceState.decision = "The selected approved function is disabled; no database function was called.";
    return sendJson(response,200,await formatResult(await mockError("E012"),sessionId,context,pickerNote,pickerTrace,traceState));
  }

  let params = {...picked.params};
  if (body.overrides && typeof body.overrides === "object") params = {...params,...body.overrides};
  if (picked.tool === "find_activity" && params.activity && !params.text) params.text = params.activity;
  context = makeQueryContext(picked.tool, params, originalText);
  if (picked.tool === "explain_result") {
    const session = sessions.get(sessionId);
    const requestId = params.request_id || session?.lastRequestId;
    if (requestId) params.request_id = requestId;
  }
  const requestedField = body.reask;
  let missing = getMissingFields(tool, params);
  if (typeof requestedField === "string" && ["place","district","activity","power_kw","category"].includes(requestedField)) {
    missing = [requestedField,...missing.filter((field) => field !== requestedField)];
  }
  if (missing.length) {
    if (pickerUsed === "llm" && picked.confidence === "low") {
      traceState.decision = "The model did not provide enough confidence or required parameters; no database function was called.";
      return sendJson(response,200,await formatResult(makeNotSpecificAnswer(picked),sessionId,context,pickerNote,pickerTrace,traceState));
    }
    const needs = makeNeedsAnswer(tool, missing, context);
    const result = {...needs,json:needs,text:needs.message,context};
    if (pickerNote) result.picker_note = pickerNote;
    traceState.decision = `Missing required information (${missing.join(", ")}); no database function was called.`;
    result.trace = createAnswerTrace(null,context,pickerNote,pickerTrace,traceState,null);
    return sendJson(response, 200, result);
  }
  const validation = validateParams(tool, params);
  if (!validation.ok) {
    traceState.decision = `Server parameter validation failed (${validation.code}); no database function was called.`;
    return sendJson(response,400,await formatResult(await mockError(validation.code),sessionId,context,pickerNote,pickerTrace,traceState));
  }

  const raw = await callTool(tool, params, text, sessionId);
  traceState.databaseCall = getWhitelistedToolCallText(tool.name,params,text);
  traceState.databaseScript = getWhitelistedToolRunScript(tool.name,params,text);
  traceState.databaseJson = getRawDatabaseJson(raw);
  traceState.decision = getPickerDecision(traceState,pickerNote);
  return sendJson(response,200,await formatResult(raw,sessionId,context,pickerNote,pickerTrace,traceState));
}

async function handleRender(request,response) {
  let body;
  try {
    body = await readJsonBody(request,450 * 1024);
  } catch (error) {
    const tooLarge = error.message === "Request body too large";
    return sendJson(response,tooLarge ? 413 : 400,{
      status:"ERROR",
      message:tooLarge
        ? "The pasted result is too large (maximum 200 KB)."
        : "The translation request must be valid JSON."
    });
  }
  if (typeof body.json_text !== "string") {
    return sendJson(response,400,{status:"ERROR",message:"Paste a database JSON result to translate."});
  }
  if (Buffer.byteLength(body.json_text,"utf8") > 200 * 1024) {
    return sendJson(response,413,{status:"ERROR",message:"The pasted result is too large (maximum 200 KB)."});
  }

  let json;
  let parseNotice;
  try {
    const parsed = parsePastedJsonWithDetails(body.json_text);
    json = parsed.json;
    parseNotice = parsed.notice;
  } catch (error) {
    return sendJson(response,400,{status:"ERROR",message:error.message});
  }

  let text;
  try {
    if (mode === "live") {
      text = await renderPastedJson(json,body.session_id);
    } else {
      const notices = renderNotices(json.notices);
      text = `${renderAnswer(json)}${json.status === "OK" && notices ? ` ${notices}` : ""}`;
    }
  } catch (error) {
    console.error("PKG_RENDER translation failed:", error.code || "database error");
    return sendJson(response,503,{status:"ERROR",message:"The database could not translate this result right now."});
  }
  if (typeof text !== "string") {
    return sendJson(response,503,{status:"ERROR",message:"The database could not translate this result right now."});
  }

  let differingKeys = [];
  let matchesAbove = false;
  const reference = body.answer_json;
  if (reference && typeof reference === "object" && !Array.isArray(reference)) {
    differingKeys = compareJsonResults(json,reference);
    matchesAbove = differingKeys.length === 0;
  }
  return sendJson(response,200,{
    text,
    matches_above:matchesAbove,
    differing_keys:differingKeys,
    ...(parseNotice ? {notice:parseNotice} : {})
  });
}

function emptyQueryContext() {
  return {tool:null,place:null,district:null,activity:null,activity_id:null,power_kw:null,category:null,max_results:null,original_text:null};
}

function makeQueryContext(tool, params = {}, originalText = null) {
  return {
    tool:tool || null,
    place:params.place ?? null,
    district:params.district ?? null,
    activity:params.activity ?? params.text ?? null,
    activity_id:params.activity_id ?? null,
    power_kw:params.power_kw ?? null,
    category:params.category ?? null,
    max_results:params.max_results ?? null,
    original_text:params.original_text ?? originalText
  };
}

function getMissingFields(tool, params) {
  const missing = [];
  const hasValue = (value) => value !== undefined && value !== null &&
    (typeof value !== "string" || value.trim() !== "");
  for (const definition of tool.params) {
    if (definition.required && !hasValue(params[definition.name])) missing.push(definition.name);
  }
  if (tool.name === "check_activity_at_place" && !hasValue(params.activity) && !hasValue(params.activity_id)) {
    missing.push("activity");
  }
  if (tool.name === "suggest_places_for_activity" && !hasValue(params.activity) && !hasValue(params.activity_id)) {
    missing.push("activity");
  }
  if (tool.name === "find_activity" && !hasValue(params.text) && !hasValue(params.power_kw)) {
    missing.push("text");
  }
  return [...new Set(missing)];
}

function makeNeedsAnswer(tool, missing, context) {
  const first = missing[0];
  const messages = {
    place:"Which place do you mean?",
    district:"Which district do you mean?",
    activity:"Which activity do you mean?",
    power_kw:"How much power is needed in kW?",
    category:"Which category do you mean?",
    text:"What should I search for?",
    request_id:"Which earlier answer should I explain?"
  };
  return {
    status:"NEEDS",
    missing,
    context,
    candidates:[],
    message:messages[first] || "What information is missing?"
  };
}

function makeNotSpecificAnswer(picked) {
  const clarify = typeof picked.clarify === "string" && picked.clarify.trim()
    ? picked.clarify.trim()
    : "Tell me a place, activity, power amount, or outage area you'd like help with.";
  return {
    status:"ERROR",
    error_code:"E001",
    message:"Your question is not specific enough.",
    clarify,
    hint:`${clarify}\nFor example: "Can I open a bakery in Remera?" or "Can Gikondo support a 1.5 MW machine?"`,
    tool:"none",
    params:{},
    confidence:picked.confidence || "low"
  };
}

function getCachedInterpretation(sessionId,text) {
  const cached = interpretationCache.get(sessionId);
  if (!cached) return null;
  if (cached.expiresAt <= Date.now()) {
    interpretationCache.delete(sessionId);
    return null;
  }
  return cached.text === text ? cached : null;
}

function cacheInterpretation(sessionId,text,interpretation) {
  interpretationCache.set(sessionId,{
    ...interpretation,
    text,
    expiresAt:Date.now() + 60_000
  });
}

async function formatResult(raw, sessionId, context = emptyQueryContext(), pickerNote = null, pickerTrace = null, traceState = null) {
  if (raw?.json) {
    const session = sessions.get(sessionId) || {lastRequestId:null};
    if (raw.json.request_id) session.lastRequestId = raw.json.request_id;
    sessions.set(sessionId, session);
    const result = {json:raw.json,text:raw.text,context};
    if (pickerNote) result.picker_note = pickerNote;
    result.trace = createAnswerTrace(raw,context,pickerNote,pickerTrace,traceState,raw.text);
    return result;
  }
  const session = sessions.get(sessionId) || {lastRequestId:null};
  if (raw.request_id) session.lastRequestId = raw.request_id;
  sessions.set(sessionId, session);
  let text;
  if (mode === "live") {
    text = await renderJson(raw);
  } else {
    text = raw.status === "OK" ? `${renderAnswer(raw)}${renderNotices(raw.notices) ? ` ${renderNotices(raw.notices)}` : ""}` : `${raw.message}${raw.hint ? ` ${raw.hint}` : ""}`;
  }
  if (!text) text = raw.status === "ERROR"
    ? `${raw.message || "Something went wrong."}${raw.hint ? ` ${raw.hint}` : ""}`
    : "The database could not render this answer.";
  const result = {json:raw,text,context};
  if (pickerNote) result.picker_note = pickerNote;
  result.trace = createAnswerTrace(raw,context,pickerNote,pickerTrace,traceState,text);
  return result;
}

function makeTraceState(question,picked,pickerUsed,pickerTrace,tools) {
  return {question,picked,pickerUsed,pickerTrace,tools};
}

function createAnswerTrace(raw,context,pickerNote,pickerTrace,traceState,renderedText) {
  const picked = traceState?.picked || null;
  const pickerUsed = traceState?.pickerUsed || pickerTrace?.picker_used || "not_selected";
  const interpretation = picked ? {
    tool:picked.tool || "none",
    params:picked.params || {},
    ...(picked.confidence ? {confidence:picked.confidence} : {}),
    ...(typeof picked.clarify === "string" ? {clarify:picked.clarify} : {})
  } : pickerTrace?.raw_object || null;
  const databaseCall = traceState?.databaseCall || null;
  const renderer = !databaseCall
    ? null
    : mode === "mock"
      ? "fixed mock templates"
      : raw?.json?.status === "OK" && raw.text
        ? "PKG_RENDER.render"
        : "database error message";
  return {
    question:traceState?.question ?? context?.original_text ?? "",
    picker_used:pickerUsed,
    provider:pickerTrace?.provider || (pickerUsed === "llm" ? "groq" : null),
    model:pickerTrace?.model || null,
    key_label:pickerTrace?.key_label || null,
    attempts:pickerTrace?.attempts || [],
    raw_picker_json:pickerTrace?.raw ?? null,
    interpretation,
    decision:traceState?.decision || getPickerDecision(traceState,pickerNote),
    database_call:databaseCall,
    database_json:databaseCall
      ? traceState?.databaseJson ?? getRawDatabaseJson(raw)
      : null,
    database_script:databaseCall ? traceState?.databaseScript || null : null,
    rendered_text:databaseCall ? renderedText || "" : null,
    renderer
  };
}

function getPickerDecision(traceState,pickerNote) {
  if (pickerNote) {
    const reason = pickerNote
      .replace(/^The assistant\s+/,"")
      .replace(/;\s*used the basic reader\.?$/i,"")
      .trim();
    return `Fell back to the basic reader because the assistant ${reason}.`;
  }
  const picked = traceState?.picked;
  if (!picked?.tool || picked.tool === "none") {
    const rawTool = traceState?.pickerTrace?.raw_object?.tool;
    return rawTool && rawTool !== "none"
      ? "The model tool or parameters were rejected by server validation; no database function was called."
      : "No approved function was selected; no database function was called.";
  }
  if (traceState?.pickerUsed === "llm" && pickerParamsWereDropped(traceState)) {
    return "The tool was accepted, but the server dropped unapproved or unusable parameters.";
  }
  if (traceState?.databaseCall) return "The server accepted the approved tool and validated parameters.";
  if (traceState?.pickerUsed === "structured") return "The server accepted the structured choices; no database function was called.";
  return "The server accepted the approved tool and parameters; no database function was called.";
}

function pickerParamsWereDropped(traceState) {
  const raw = traceState?.pickerTrace?.raw_object;
  const picked = traceState?.picked;
  const tool = traceState?.tools?.find((item) => item.name === picked?.tool);
  if (!raw || !raw.params || !tool || !picked.params) return false;
  const allowed = new Set(tool.params.filter((item) => !item.internal).map((item) => item.name));
  return Object.entries(raw.params).some(([rawName,value]) => {
    const name = rawName.startsWith("p_") ? rawName.slice(2) : rawName;
    if (!allowed.has(name) || (typeof value === "string" && !value.trim())) return true;
    const normalized = typeof value === "string"
      ? ["place","district"].includes(name) ? normalizePlaceValue(value.trim()) : value.trim()
      : value;
    return !Object.prototype.hasOwnProperty.call(picked.params,name) || picked.params[name] !== normalized;
  });
}

function getRawDatabaseJson(raw) {
  if (typeof raw?.raw_json === "string") return raw.raw_json;
  return JSON.stringify(raw?.json ?? raw ?? null);
}

function validateParams(tool, params) {
  for (const definition of tool.params) {
    const value = params[definition.name];
    if (definition.required && (value === undefined || value === null || String(value).trim() === "")) {
      return {ok:false,code:"E007"};
    }
    if (value === undefined || value === null) continue;
    if (definition.type === "TEXT" && typeof value !== "string") return {ok:false,code:"E007"};
    if (definition.type === "TEXT" && value.length > 500) return {ok:false,code:"E007"};
    if (definition.type === "NUMBER") {
      const number = Number(value);
      if (!Number.isFinite(number) || number <= 0) return {ok:false,code:"E006"};
      if (definition.name === "power_kw" && number > 100000) return {ok:false,code:"E006"};
      if (definition.max !== undefined && number > definition.max) params[definition.name] = definition.max;
      if (definition.name === "request_id" && number <= 0) return {ok:false,code:"E013"};
    }
  }
  for (const name of Object.keys(params)) {
    if (!tool.params.some((definition) => definition.name === name)) return {ok:false,code:"E007"};
  }
  if (tool.name === "check_activity_at_place" &&
      !params.activity && !params.activity_id) return {ok:false,code:"E007"};
  if (tool.name === "suggest_places_for_activity" &&
      !params.activity && !params.activity_id) return {ok:false,code:"E007"};
  if (tool.name === "find_activity" &&
      !params.text && params.power_kw === undefined) return {ok:false,code:"E007"};
  return {ok:true};
}

function checkRateLimit(sessionId) {
  const now = Date.now();
  const session = sessions.get(sessionId) || {timestamps:[]};
  session.timestamps = (session.timestamps || []).filter((time) => now - time < 60_000);
  if (session.timestamps.length >= 10) {
    sessions.set(sessionId, session);
    return false;
  }
  session.timestamps.push(now);
  sessions.set(sessionId, session);
  return true;
}

function checkContributionRateLimit(sessionId) {
  const now = Date.now();
  const session = sessions.get(sessionId) || {timestamps:[],contributionTimestamps:[]};
  session.contributionTimestamps = (session.contributionTimestamps || []).filter((time) => now - time < 60_000);
  if (session.contributionTimestamps.length >= 10) {
    sessions.set(sessionId, session);
    return false;
  }
  session.contributionTimestamps.push(now);
  sessions.set(sessionId, session);
  return true;
}

async function readMockSchema() {
  return JSON.parse(await fs.readFile(path.join(root,"mock","schema.json"),"utf8"));
}

async function mockErrorWithMessage(code, message, hint) {
  return {status:"ERROR",error_code:code,message,hint,request_id:null};
}

function validColumnValue(column, value) {
  if (column.allowed_values?.length) {
    return column.allowed_values.some((option) => String(option.value) === value);
  }
  if (column.data_type === "NUMBER") {
    const number = Number(value);
    return Number.isFinite(number) &&
      number >= (column.min_value ?? 0) &&
      (column.max_value === undefined || number <= column.max_value);
  }
  if (column.data_type === "DATE") {
    return /^\d{4}-\d{2}-\d{2}$/.test(value);
  }
  if (column.data_type === "CHAR(1)") {
    return ["Y","N"].includes(String(value).toUpperCase());
  }
  if (column.max_length && value.length > column.max_length) return false;
  return true;
}

async function loadTools() {
  try {
    tools = JSON.parse(await fs.readFile(path.join(root,"mock","tools.json"),"utf8"));
    toolsLoadedAt = Date.now();
  } catch (error) {
    console.error("Could not load tools:", error.message);
  }
}

async function readMockErrors() {
  return JSON.parse(await fs.readFile(path.join(root,"mock","errors.json"),"utf8"));
}

async function serveStatic(pathname, response) {
  let relative = pathname === "/" ? "index.html" : pathname.replace(/^\/+/,"");
  if (relative.includes("..")) return sendJson(response,400,{status:"ERROR",error_code:"E011",message:"The page could not be opened.",hint:"Please try again."});
  const file = path.join(root,"web",relative);
  try {
    const content = await fs.readFile(file);
    const ext = path.extname(file).toLowerCase();
    const types={".html":"text/html; charset=utf-8",".css":"text/css; charset=utf-8",".js":"text/javascript; charset=utf-8",".json":"application/json; charset=utf-8"};
    response.writeHead(200,{"Content-Type":types[ext] || "application/octet-stream","Cache-Control":"no-store"});
    response.end(content);
  } catch {
    sendJson(response,404,await mockError("E001"));
  }
}

async function readJsonBody(request,maxBytes = 10000) {
  const chunks = [];
  let size = 0;
  for await (const chunk of request) {
    const buffer = Buffer.isBuffer(chunk) ? chunk : Buffer.from(chunk);
    size += buffer.length;
    if (size > maxBytes) throw new Error("Request body too large");
    chunks.push(buffer);
  }
  const body = Buffer.concat(chunks).toString("utf8");
  if (!body) return {};
  try { return JSON.parse(body); } catch { throw new Error("Invalid JSON"); }
}

function sendJson(response, status, value) {
  response.writeHead(status,{"Content-Type":"application/json; charset=utf-8","Cache-Control":"no-store"});
  response.end(JSON.stringify(value));
}

server.listen(port,host,()=>{
  console.log(`Outage Prevention Advisor listening on http://${host}:${port} (${mode} mode, picker=${picker})`);
});
