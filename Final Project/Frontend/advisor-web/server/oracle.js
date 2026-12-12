import fs from "node:fs/promises";
import path from "node:path";
import { fileURLToPath } from "node:url";
import oracledb from "oracledb";
import dotenv from "dotenv";

dotenv.config();

const here = path.dirname(fileURLToPath(import.meta.url));
const root = path.resolve(here, "..");
const mode = (process.env.MODE || "mock").toLowerCase();
const callTimeout = 10000;
const toolCalls = {
  check_activity_at_place:{
    functionName:"PKG_ADVISOR.check_activity_at_place",
    arguments:[["p_place","place"],["p_district","district"],["p_activity","activity"],["p_activity_id","activity_id"],["p_user_text","user_text"]]
  },
  check_power_at_place:{
    functionName:"PKG_TOOLS.check_power_at_place",
    arguments:[["p_place","place"],["p_district","district"],["p_power_kw","power_kw"],["p_user_text","user_text"]]
  },
  suggest_places_for_activity:{
    functionName:"PKG_TOOLS.suggest_places_for_activity",
    arguments:[["p_activity","activity"],["p_district","district"],["p_activity_id","activity_id"],["p_max_results","max_results"],["p_user_text","user_text"]],
    maxResultsDefault:5
  },
  area_outage_risk:{
    functionName:"PKG_TOOLS.area_outage_risk",
    arguments:[["p_place","place"],["p_district","district"],["p_user_text","user_text"]]
  },
  what_fits_at_place:{
    functionName:"PKG_TOOLS.what_fits_at_place",
    arguments:[["p_place","place"],["p_district","district"],["p_category","category"],["p_max_results","max_results"],["p_user_text","user_text"]],
    maxResultsDefault:10
  },
  find_activity:{
    functionName:"PKG_TOOLS.find_activity",
    arguments:[["p_text","text"],["p_power_kw","power_kw"],["p_max_results","max_results"],["p_user_text","user_text"]],
    maxResultsDefault:5
  },
  explain_result:{
    functionName:"PKG_TOOLS.explain_result",
    arguments:[["p_request_id","request_id"],["p_user_text","user_text"]]
  }
};
let guestPool = null;
let adminPool = null;

function poolOptions(user, password) {
  return {
    user,
    password,
    connectString:process.env.ORACLE_CONNECT || "localhost:1521/MYPDB",
    callTimeout
  };
}

export async function initOracle() {
  if (mode === "mock") return;
  guestPool = await createPool(poolOptions(
    process.env.ORACLE_GUEST_USER,
    process.env.ORACLE_GUEST_PASSWORD
  ));
  adminPool = await createPool(poolOptions(
    process.env.ORACLE_ADMIN_USER,
    process.env.ORACLE_ADMIN_PASSWORD
  ));
}

async function createPool(options) {
  if (!options.user || !options.password) return null;
  try {
    return await oracledb.createPool(options);
  } catch (error) {
    console.error("Oracle pool could not be created:", error.message);
    return null;
  }
}

export async function getOracleHealth() {
  if (mode === "mock") return {oracle:"mock",role:"mock"};
  if (!guestPool) return {oracle:"down",role:null};
  let connection;
  try {
    connection = await guestPool.getConnection();
    await setSchema(connection);
    const json = await callClob(connection,
      `BEGIN :r := pkg_session.whoami; END;`,
      {r:{dir:oracledb.BIND_OUT,type:oracledb.CLOB}}
    );
    let role = null;
    try { role = JSON.parse(json).role || JSON.parse(json).text || null; } catch {}
    return {oracle:"up",role};
  } catch (error) {
    console.error("Oracle health check failed:", error.message);
    return {oracle:"down",role:null};
  } finally {
    if (connection) await connection.close();
  }
}

async function setSchema(connection) {
  await connection.execute("ALTER SESSION SET CURRENT_SCHEMA = EKDEV");
  if (connection.callTimeout !== undefined) connection.callTimeout = callTimeout;
}

async function acquireGuest(sessionId) {
  if (!guestPool) throw new Error("Guest Oracle pool is unavailable");
  const connection = await guestPool.getConnection();
  await setSchema(connection);
  await callClob(connection,
    `BEGIN :r := pkg_session.start_guest(:sid); END;`,
    {
      r:{dir:oracledb.BIND_OUT,type:oracledb.CLOB},
      sid:String(sessionId || "guest").slice(0,100)
    }
  );
  return connection;
}

async function acquireAdmin(adminName) {
  if (!adminPool) throw new Error("Admin Oracle pool is unavailable");
  const connection = await adminPool.getConnection();
  await setSchema(connection);
  await callClob(connection,
    `BEGIN :r := pkg_session.login_admin(:name); END;`,
    {
      r:{dir:oracledb.BIND_OUT,type:oracledb.CLOB},
      name:String(adminName || "").slice(0,100)
    }
  );
  return connection;
}

async function callClob(connection, sql, binds) {
  const result = await connection.execute(sql,binds,{
    fetchInfo:{r:{type:oracledb.STRING}}
  });
  const lob = result.outBinds.r;
  if (typeof lob === "string") return lob;
  if (!lob) return "";
  return await streamToString(lob);
}

async function streamToString(stream) {
  const chunks = [];
  for await (const chunk of stream) chunks.push(chunk);
  return chunks.join("");
}

function databaseUnavailable() {
  return {
    status:"ERROR",
    error_code:"E011",
    message:"The database is unavailable right now.",
    hint:"Please try again."
  };
}

function parsePackageJson(text) {
  try {
    return JSON.parse(text);
  } catch (error) {
    console.error("Oracle returned invalid JSON:", error.message);
    return databaseUnavailable();
  }
}

async function guestPackage(sessionId, sql, binds) {
  let connection;
  try {
    connection = await acquireGuest(sessionId);
    return parsePackageJson(await callClob(connection,sql,binds));
  } catch (error) {
    console.error("Guest Oracle call failed:", error.message);
    return databaseUnavailable();
  } finally {
    if (connection) await connection.close();
  }
}

async function guestToolPackage(sessionId, sql, binds) {
  let connection;
  try {
    connection = await acquireGuest(sessionId);
    const text = await callClob(connection,sql,binds);
    const json = parsePackageJson(text);
    if (json.status !== "OK") {
      return {json,text:`${json.message || "Something went wrong."}${json.hint ? ` ${json.hint}` : ""}`,raw_json:text};
    }
    let rendered = null;
    try {
      rendered = await callClob(connection,
        `BEGIN :r := pkg_render.render(p_json => :p_json); END;`,
        {
          r:{dir:oracledb.BIND_OUT,type:oracledb.CLOB},
          p_json:JSON.stringify(json)
        }
      );
    } catch (error) {
      console.error("PKG_RENDER call failed:", error.message);
    }
    return {json,text:rendered || null,raw_json:text};
  } catch (error) {
    console.error("Guest Oracle tool call failed:", error.message);
    const json = databaseUnavailable();
    return {json,text:`${json.message} ${json.hint}`,raw_json:JSON.stringify(json)};
  } finally {
    if (connection) await connection.close();
  }
}

async function adminPackage(adminName, sql, binds) {
  let connection;
  try {
    connection = await acquireAdmin(adminName);
    return parsePackageJson(await callClob(connection,sql,binds));
  } catch (error) {
    console.error("Admin Oracle call failed:", error.message);
    return databaseUnavailable();
  } finally {
    if (connection) await connection.close();
  }
}

export async function renderJson(json) {
  if (mode !== "live") return null;
  if (!json || json.status !== "OK") return null;
  let connection;
  try {
    connection = await guestPool.getConnection();
    await setSchema(connection);
    return await callClob(connection,
      `BEGIN :r := pkg_render.render(p_json => :p_json); END;`,
      {
        r:{dir:oracledb.BIND_OUT,type:oracledb.CLOB},
        p_json:JSON.stringify(json)
      }
    );
  } catch (error) {
    console.error("PKG_RENDER call failed:", error.message);
    return null;
  } finally {
    if (connection) await connection.close();
  }
}

export async function renderPastedJson(json, sessionId) {
  if (mode !== "live") return null;
  let connection;
  try {
    connection = await acquireGuest(sessionId);
    return await callClob(connection,
      `BEGIN :r := pkg_render.render(p_json => :p_json); END;`,
      {
        r:{dir:oracledb.BIND_OUT,type:oracledb.CLOB},
        p_json:JSON.stringify(json)
      }
    );
  } finally {
    if (connection) await connection.close();
  }
}

export async function callTool(tool, params, text, sessionId) {
  if (mode === "mock") return callMockTool(tool,params,text);
  const entry = toolCalls[tool.name];
  if (!entry) return databaseUnavailable();
  const binds = {
    r:{dir:oracledb.BIND_OUT,type:oracledb.CLOB},
    ...Object.fromEntries(getWhitelistedToolCallArguments(tool.name,params,text))
  };
  return guestToolPackage(sessionId,buildToolSql(entry),binds);
}

export function getWhitelistedToolCallText(toolName,params,text) {
  const entry = toolCalls[toolName];
  if (!entry) return null;
  const argumentsText = getWhitelistedToolCallArguments(toolName,params,text)
    .map(([bindName,value]) => `${bindName} => ${formatSqlLiteral(value)}`)
    .join(", ");
  return `${entry.functionName}(${argumentsText})`;
}

export function getWhitelistedToolCallArguments(toolName,params,text) {
  const entry = toolCalls[toolName];
  if (!entry) return null;
  const values = buildToolArgumentValues(entry,params,text);
  return entry.arguments.map(([bindName]) => [bindName,values[bindName]]);
}

export function getWhitelistedToolRunScript(toolName,params,text) {
  const entry = toolCalls[toolName];
  const callArguments = getWhitelistedToolCallArguments(toolName,params,text);
  if (!entry || !callArguments) return null;
  const argumentsText = callArguments
    .map(([bindName,value]) => `${bindName} => ${formatSqlLiteral(value)}`)
    .join(", ");
  const lines = [
    "-- Run in SQL Developer as EKDEV. From another account run first: ALTER SESSION SET CURRENT_SCHEMA = EKDEV;",
    "-- The result is the same as below except request_id, because each run is logged.",
    "SET SERVEROUTPUT ON SIZE UNLIMITED"
  ];
  if (callArguments.some(([,value]) => typeof value === "string" && /[;&]/.test(value))) {
    lines.push("SET DEFINE OFF");
  }
  lines.push(
    "DECLARE v_json CLOB; BEGIN",
    `  v_json := ${entry.functionName}(${argumentsText});`,
    "  DBMS_OUTPUT.PUT_LINE(v_json);",
    "  DBMS_OUTPUT.PUT_LINE('--- plain text (PKG_RENDER) ---');",
    "  DBMS_OUTPUT.PUT_LINE(pkg_render.render(v_json));",
    "END;",
    "/"
  );
  return lines.join("\n");
}

function buildToolSql(entry) {
  const argumentsText = entry.arguments
    .map(([bindName]) => `${bindName} => :${bindName}`)
    .join(", ");
  return `BEGIN :r := ${entry.functionName}(${argumentsText}); END;`;
}

function buildToolArgumentValues(entry,params,text) {
  const values = {};
  for (const [bindName,paramName] of entry.arguments) {
    if (paramName === "user_text") {
      values[bindName] = text || null;
      continue;
    }
    let value = params[paramName] ?? null;
    if (paramName === "max_results" && value === null && entry.maxResultsDefault !== undefined) {
      value = entry.maxResultsDefault;
    }
    if (["power_kw","max_results","request_id"].includes(paramName) && value !== null) {
      value = Number(value);
    }
    values[bindName] = value;
  }
  return values;
}

function formatSqlLiteral(value) {
  if (value === null || value === undefined) return "NULL";
  if (typeof value === "number") return Number.isFinite(value) ? String(value) : "NULL";
  return `'${String(value).replace(/'/g,"''")}'`;
}

export async function listTables(sessionId) {
  if (mode === "mock") return readMockJson("schema.json");
  return guestPackage(sessionId,
    `BEGIN :r := pkg_contrib.list_tables; END;`,
    {r:{dir:oracledb.BIND_OUT,type:oracledb.CLOB}}
  );
}

export async function submitContribution(sessionId, body) {
  if (mode === "mock") return null;
  return guestPackage(sessionId,
    `BEGIN :r := pkg_contrib.submit(p_table => :p_table, p_kind => :p_kind, p_row_key => :p_row_key, p_column => :p_column, p_new_value => :p_new_value, p_payload => :p_payload, p_note => :p_note); END;`,
    {
      r:{dir:oracledb.BIND_OUT,type:oracledb.CLOB},
      p_table:body.table,
      p_kind:body.kind,
      p_row_key:body.row_key,
      p_column:body.column,
      p_new_value:body.new_value,
      p_payload:body.payload ?? null,
      p_note:body.note ?? null
    }
  );
}

export async function listMine(sessionId, limit) {
  if (mode === "mock") return null;
  return guestPackage(sessionId,
    `BEGIN :r := pkg_contrib.list_mine(p_limit => :p_limit); END;`,
    {
      r:{dir:oracledb.BIND_OUT,type:oracledb.CLOB},
      p_limit:Number(limit || 10)
    }
  );
}

export async function adminListPending(adminName, limit) {
  return adminPackage(adminName,
    `BEGIN :r := pkg_admin.list_pending(p_limit => :p_limit); END;`,
    {r:{dir:oracledb.BIND_OUT,type:oracledb.CLOB},p_limit:Number(limit || 100)}
  );
}

export async function adminApprove(adminName, contributionId, note) {
  return adminPackage(adminName,
    `BEGIN :r := pkg_admin.approve(p_contribution_id => :p_contribution_id, p_note => :p_note); END;`,
    {r:{dir:oracledb.BIND_OUT,type:oracledb.CLOB},p_contribution_id:Number(contributionId),p_note:note || null}
  );
}

export async function adminReject(adminName, contributionId, note) {
  return adminPackage(adminName,
    `BEGIN :r := pkg_admin.reject(p_contribution_id => :p_contribution_id, p_note => :p_note); END;`,
    {r:{dir:oracledb.BIND_OUT,type:oracledb.CLOB},p_contribution_id:Number(contributionId),p_note:note || null}
  );
}

export async function adminEdit(adminName, body) {
  return adminPackage(adminName,
    `BEGIN :r := pkg_admin.edit(p_table => :p_table, p_row_key => :p_row_key, p_column => :p_column, p_new_value => :p_new_value, p_note => :p_note); END;`,
    {r:{dir:oracledb.BIND_OUT,type:oracledb.CLOB},p_table:body.table,p_row_key:body.row_key,p_column:body.column,p_new_value:body.new_value,p_note:body.note || null}
  );
}

export async function adminAddRow(adminName, body) {
  return adminPackage(adminName,
    `BEGIN :r := pkg_admin.add_row(p_table => :p_table, p_payload => :p_payload, p_note => :p_note); END;`,
    {r:{dir:oracledb.BIND_OUT,type:oracledb.CLOB},p_table:body.table,p_payload:JSON.stringify(body.payload || {}),p_note:body.note || null}
  );
}

export async function adminHistory(adminName, table, rowKey, limit) {
  return adminPackage(adminName,
    `BEGIN :r := pkg_admin.history(p_table => :p_table, p_row_key => :p_row_key, p_limit => :p_limit); END;`,
    {r:{dir:oracledb.BIND_OUT,type:oracledb.CLOB},p_table:table || null,p_row_key:rowKey || null,p_limit:Number(limit || 10)}
  );
}

export async function adminOverview(adminName) {
  return adminPackage(adminName,
    `BEGIN :r := pkg_admin.overview; END;`,
    {r:{dir:oracledb.BIND_OUT,type:oracledb.CLOB}}
  );
}

async function readMockJson(relative) {
  return JSON.parse(await fs.readFile(path.join(root,"mock",relative),"utf8"));
}

async function callMockTool(tool,params,text) {
  if (tool.name === "check_activity_at_place") {
    const activity = String(params.activity || "").toLowerCase();
    const place = String(params.place || "").toLowerCase();
    const answers = await readMockJson("answers/check_activity.json");
    if (place === "ambiguous" && !params.district) {
      return {status:"ERROR",error_code:"E003",message:"That place name exists in more than one district.",hint:"Tell me which district you mean.",candidates:[{sector_id:4,sector:"Remera",district:"Gasabo"},{sector_id:78,sector:"Remera",district:"Gatsibo"}],request_id:nextRequestId()};
    }
    if (activity.includes("ambiguous") && !params.activity_id) return {status:"ERROR",error_code:"E005",message:"Several activities match what you described.",hint:"Pick the closest one from the list.",candidates:[{activity_id:"A108",activity:"Bakery",scale:"Commercial",typical_kw:55,peak_kw:80},{activity_id:"A109",activity:"Cold storage",scale:"Industrial",typical_kw:80,peak_kw:140}],request_id:nextRequestId()};
    if (place === "remera" && activity.includes("bakery")) return answers.find((item) => item.verdict === "NO");
    if (place === "gisenyi" && activity.includes("flour")) return answers.find((item) => item.place.sector === "Gisenyi");
    if (activity.includes("cold")) return answers.find((item) => item.activity.activity === "Cold storage");
    return answers.find((item) => item.verdict === "YES");
  }
  if (tool.name === "check_power_at_place") return {status:"OK",tool:"check_power_at_place",verdict:"CONDITIONAL",place:{sector_id:12,sector:params.place || "Gikondo",district:params.district || "Kicukiro"},power_kw:Number(params.power_kw || 0),power:{station_id:5,station:"KIGALI SOUTH",station_status:"AMBER",loading_pct:76,headroom_kw:500,safe_single_load_kw:350,model_run_id:1},reasons:[{code:"POWER_TIGHT",effect:"CONDITION",meaning:"The requested load is within spare capacity but needs confirmation."}],notices:[{code:"N002",message:"Station capacity and load are estimates from a model, not REG measurements."},{code:"N006",message:"The answer is at sector level."}],request_id:nextRequestId()};
  if (tool.name === "suggest_places_for_activity") return {status:"OK",tool:"suggest_places_for_activity",candidates:[{sector_id:60,sector:"Kimironko",district:"Gasabo",zoning_status:"Permitted",headroom_kw:4200},{sector_id:51,sector:"Gisenyi",district:"Rubavu",zoning_status:"Permitted",headroom_kw:800}],notices:[{code:"N001",message:"Zoning in this prototype is simulated."},{code:"N007",message:"The activity's power is a typical value, not a measurement."}],request_id:nextRequestId()};
  if (tool.name === "area_outage_risk") return {status:"OK",tool:"area_outage_risk",place:{sector:params.place || "Remera",district:params.district || "Gasabo"},station:{station:"KIGALI",status:"AMBER",loading_pct:78,headroom_kw:4200,risk_sentence:"This area has some outage risk and should be monitored."},notices:[{code:"N005",message:"Station capacity and load are estimated."},{code:"N006",message:"The answer is at sector level."}],request_id:nextRequestId()};
  if (tool.name === "what_fits_at_place") return {status:"OK",tool:"what_fits_at_place",place:{sector:params.place || "Gahanga",district:params.district || "Kicukiro"},candidates:[{activity_id:"A108",activity:"Bakery",peak_kw:80,zoning_status:"Permitted"},{activity_id:"A109",activity:"Cold storage",peak_kw:140,zoning_status:"Conditional"}],notices:[{code:"N007",message:"Activity power values are typical estimates."}],request_id:nextRequestId()};
  if (tool.name === "find_activity") return {status:"OK",tool:"find_activity",candidates:[{activity_id:"A201",activity:"Hair salon",category:"Commercial",scale:"Small",typical_kw:12,peak_kw:18},{activity_id:"A202",activity:"Barber shop",category:"Commercial",scale:"Small",typical_kw:8,peak_kw:12}],notices:[{code:"N007",message:"The activity's power is a typical value, not a measurement."}],request_id:nextRequestId()};
  if (tool.name === "explain_result") return {status:"OK",tool:"explain_result",request_id:params.request_id || 1002,reasons:[{code:"ZONING_PROHIBITED",meaning:"No zone assumed in the sector permits this kind of activity."}],rule_text:"Zoning is checked before power, and any blocking reason produces NO.",notices:[{code:"N001",message:"Zoning in this prototype is simulated."}]};
  return mockDisabled();
}

async function mockDisabled() {
  const errors = await readMockJson("errors.json");
  return {status:"ERROR",error_code:"E012",...errors.E012,request_id:nextRequestId()};
}

export async function mockError(code) {
  const errors = await readMockJson("errors.json");
  return {status:"ERROR",error_code:code,...errors[code],request_id:nextRequestId()};
}

let requestSequence = 2000;
function nextRequestId() { return ++requestSequence; }
