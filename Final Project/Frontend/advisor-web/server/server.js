import http from "node:http";
import fs from "node:fs/promises";
import path from "node:path";
import { fileURLToPath } from "node:url";
import dotenv from "dotenv";
import { pick as pickRules } from "./picker/rules.js";
import { pick as pickLlm } from "./picker/llm.js";
import { renderAnswer, renderNotices } from "./templates.js";
import { initOracle, getOracleHealth, getOracleTools, callTool, mockError } from "./oracle.js";

dotenv.config();
const mode = (process.env.MODE || "mock").toLowerCase();
const picker = (process.env.PICKER || "rules").toLowerCase();
const port = Number(process.env.PORT || 3000);
const host = "127.0.0.1";
const here = path.dirname(fileURLToPath(import.meta.url));
const root = path.resolve(here, "..");
let tools = [];
let toolsLoadedAt = 0;
const sessions = new Map();
const mockContributions = [];
let mockContributionSequence = 5000;
const adminSessions = new Map();
let pendingContributions = [];
let changeHistory = [];

await loadTools();
await loadAdminMockData();
await initOracle();
setInterval(loadTools, 5 * 60 * 1000).unref();

const server = http.createServer(async (request, response) => {
  try {
    const url = new URL(request.url, `http://${request.headers.host || "localhost"}`);
    if (request.method === "GET" && url.pathname === "/api/health") return sendJson(response, 200, {mode, oracle:await getOracleHealth(), tools_loaded:tools.length});
    if (request.method === "GET" && url.pathname === "/api/tools") return sendJson(response, 200, tools);
    if (request.method === "GET" && url.pathname === "/api/contributable") return handleContributable(response);
    if (request.method === "GET" && url.pathname === "/api/schema") return handleSchema(response);
    if (request.method === "POST" && url.pathname === "/api/contribute") return await handleContribute(request,response,url);
    if (request.method === "GET" && url.pathname === "/api/contributions/me") return handleMyContributions(request,response,url);
    if (request.method === "POST" && url.pathname === "/api/admin/login") return await handleAdminLogin(request,response);
    if (request.method === "POST" && url.pathname === "/api/admin/logout") return await handleAdminLogout(request,response);
    if (request.method === "GET" && url.pathname === "/api/admin/session") return await handleAdminSession(request,response);
    if (request.method === "GET" && url.pathname === "/api/admin/pending") return withAdmin(request,response,() => sendJson(response,200,{status:"OK",items:pendingContributions}));
    if (request.method === "POST" && /^\/api\/admin\/approve\/\d+$/.test(url.pathname)) return await withAdmin(request,response,() => handleAdminDecision(request,response,url,"APPROVE"));
    if (request.method === "POST" && /^\/api\/admin\/reject\/\d+$/.test(url.pathname)) return await withAdmin(request,response,() => handleAdminDecision(request,response,url,"REJECT"));
    if (request.method === "POST" && url.pathname === "/api/admin/edit") return await withAdmin(request,response,() => handleAdminEdit(request,response));
    if (request.method === "GET" && url.pathname === "/api/admin/history") return await withAdmin(request,response,() => handleAdminHistory(response,url));
    if (request.method === "POST" && url.pathname === "/api/ask") return await handleAsk(request, response);
    if (request.method === "GET") return serveStatic(url.pathname, response);
    sendJson(response, 404, {status:"ERROR",error_code:"E001",message:"I can't help with that kind of question yet.",hint:"Use a page or API route that is available."});
  } catch (error) {
    console.error("Request failed:", error.message);
    sendJson(response, 500, await mockError("E011"));
  }
});

async function handleContributable(response) {
  const schema = await readMockSchema();
  sendJson(response, 200, {
    tables: schema.tables.map((table) => ({
      name: table.name,
      primary_key: table.primary_key,
      allowed_columns: table.allowed_columns
    }))
  });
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

  const schema = await readMockSchema();
  const table = schema.tables.find((item) => item.name === body.table);
  if (!table) return sendJson(response, 400, await mockErrorWithMessage("E007", "That table cannot receive guest contributions.", "Choose an allowed table."));
  if (!table.allowed_columns.includes(body.column)) {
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
  const column = table.columns.find((item) => item.name === body.column);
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
    published_message:"Published as: from guest, not verified",
    status_text:contribution.status
  });
}

async function handleMyContributions(request, response, url) {
  const sessionId = url.searchParams.get("session_id")?.slice(0,100) || "guest";
  const items = mockContributions.filter((item) => item.session_id === sessionId).slice(0,10);
  sendJson(response, 200, {status:"OK",items});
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

async function handleAdminDecision(request, response, url, action) {
  const body = await readJsonBody(request);
  const contributionId = Number(url.pathname.split("/").at(-1));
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
  const schema = await readMockSchema();
  const table = schema.tables.find((item) => item.name === body.table);
  if (!table) return sendJson(response,400,await mockErrorWithMessage("E007","That table is outside the admin edit scope.","Choose an allowed table."));
  if (!table.allowed_columns.includes(body.column)) {
    return sendJson(response,400,await mockErrorWithMessage("E007","That column is outside the admin edit scope.","Choose an allowed column."));
  }
  const column = table.columns.find((item) => item.name === body.column);
  if (!column || typeof body.row_key !== "string" || !body.row_key.trim()) {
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

async function handleAdminHistory(response, url) {
  const table = url.searchParams.get("table");
  const rowKey = url.searchParams.get("row_key");
  const limit = Math.min(Math.max(Number(url.searchParams.get("limit") || 10),1),100);
  let items = changeHistory;
  if (table) items = items.filter((item) => item.table === table);
  if (rowKey) items = items.filter((item) => item.row_key === rowKey);
  sendJson(response,200,{status:"OK",items:items.slice(0,limit)});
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
  if (!text) return sendJson(response, 400, await mockError("E007"));
  if (mode === "live" && tools.length === 0) {
    return sendJson(response, 503, await formatResult(await mockError("E011"), sessionId));
  }

  if (!checkRateLimit(sessionId)) {
    return sendJson(response, 429, {status:"ERROR",error_code:"E011",message:"Please wait a moment before asking again.",hint:"You have made several requests too quickly."});
  }

  const errorMatch = text.match(/(?:test\s+)?error\s+(E\d{3})/i);
  if (mode === "mock" && errorMatch) {
    const code = errorMatch[1].toUpperCase();
    const known = await readMockErrors();
    if (known[code]) return sendJson(response, 200, await formatResult(await mockError(code), sessionId));
  }

  if (text.toLowerCase().includes("ambiguous place")) {
    const result = await callTool({name:"check_activity_at_place"}, {place:"ambiguous",activity:"bakery"}, text);
    return sendJson(response, 200, await formatResult(result, sessionId));
  }
  if (text.toLowerCase().includes("ambiguous activity")) {
    const result = await callTool({name:"check_activity_at_place"}, {place:"Remera",activity:"ambiguous"}, text);
    return sendJson(response, 200, await formatResult(result, sessionId));
  }

  let picked;
  try {
    picked = picker === "llm"
      ? await pickLlm(text, tools)
      : pickRules(text, tools);
  } catch (error) {
    console.error("Tool picker failed:", error.message);
    return sendJson(response, 200, await formatResult(await mockError("E011"), sessionId));
  }
  if (!picked.tool) return sendJson(response, 200, await formatResult(await mockError("E001"), sessionId));

  const tool = tools.find((item) => item.name === picked.tool);
  if (!tool) return sendJson(response, 200, await formatResult(await mockError("E001"), sessionId));
  if (!tool.enabled) return sendJson(response, 200, await formatResult(await mockError("E012"), sessionId));

  let params = {...picked.params};
  if (body.overrides && typeof body.overrides === "object") params = {...params,...body.overrides};
  if (picked.tool === "explain_result") {
    const session = sessions.get(sessionId);
    const requestId = params.request_id || session?.lastRequestId;
    if (requestId) params.request_id = requestId;
  }
  const validation = validateParams(tool, params);
  if (!validation.ok) return sendJson(response, 400, await formatResult(await mockError(validation.code), sessionId));

  const raw = await callTool(tool, params, text);
  return sendJson(response, 200, await formatResult(raw, sessionId));
}

async function formatResult(raw, sessionId) {
  const session = sessions.get(sessionId) || {lastRequestId:null};
  if (raw.request_id) session.lastRequestId = raw.request_id;
  sessions.set(sessionId, session);
  const text = raw.status === "OK" ? `${renderAnswer(raw)}${renderNotices(raw.notices) ? ` ${renderNotices(raw.notices)}` : ""}` : `${raw.message}${raw.hint ? ` ${raw.hint}` : ""}`;
  return {request_id:raw.request_id || session.lastRequestId || null,status:raw.status,verdict:raw.verdict || null,text,data:raw};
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
  return {ok:true};
}

function checkRateLimit(sessionId) {
  const now = Date.now();
  const session = sessions.get(sessionId) || {timestamps:[]};
  session.timestamps = (session.timestamps || []).filter((time) => now - time < 60_000);
  if (session.timestamps.length >= 30) {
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
  if (column.options) {
    return column.options.some((option) => String(option.value) === value);
  }
  if (column.data_type === "NUMBER") {
    const number = Number(value);
    return Number.isFinite(number) && number >= 0;
  }
  if (column.data_type === "DATE") {
    return /^\d{4}-\d{2}-\d{2}$/.test(value);
  }
  if (column.data_type === "CHAR(1)") {
    return ["Y","N"].includes(String(value).toUpperCase());
  }
  if (column.length && value.length > column.length) return false;
  return true;
}

async function loadTools() {
  try {
    if (mode === "mock") {
      tools = JSON.parse(await fs.readFile(path.join(root,"mock","tools.json"),"utf8"));
    } else {
      try {
        tools = await getOracleTools();
      } catch (error) {
        console.error("Could not load live tools:", error.message);
      }
    }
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

async function readJsonBody(request) {
  let body="";
  for await (const chunk of request) {
    body += chunk;
    if (body.length > 10000) throw new Error("Request body too large");
  }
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
