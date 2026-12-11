import fs from "node:fs/promises";
import path from "node:path";
import { fileURLToPath } from "node:url";
import oracledb from "oracledb";
import dotenv from "dotenv";

dotenv.config();

const here = path.dirname(fileURLToPath(import.meta.url));
const root = path.resolve(here, "..");
const mode = (process.env.MODE || "mock").toLowerCase();
let pool = null;

export async function initOracle() {
  if (mode === "mock") return;
  try {
    pool = await oracledb.createPool({
      user: process.env.ORACLE_USER,
      password: process.env.ORACLE_PASSWORD,
      connectString: process.env.ORACLE_CONNECT || "localhost:1521/XEPDB1"
    });
  } catch (error) {
    pool = null;
    console.error("Oracle pool could not be created:", error.message);
  }
}

export async function getOracleHealth() {
  if (mode === "mock") return "mock";
  if (!pool) return "down";
  let connection;
  try {
    connection = await pool.getConnection();
    await connection.execute(
      `BEGIN pkg_session.set_user(p_user_name => :name, p_role => :role); END;`,
      {name:"GUEST",role:"GUEST"}
    );
    await connection.execute("SELECT 1 FROM dual");
    return "up";
  } catch (error) {
    console.error("Oracle health check failed:", error.message);
    return "down";
  } finally {
    if (connection) await connection.close();
  }
}

export async function getOracleTools() {
    if (!pool) throw new Error("Oracle pool is unavailable");
    let connection;
    try {
      connection = await pool.getConnection();
      const toolResult = await connection.execute(
        `SELECT tool_name, tool_kind, enabled, plsql_name
           FROM ai_tool
          ORDER BY tool_name`,
        {},
        {outFormat:oracledb.OUT_FORMAT_OBJECT}
      );
      const paramResult = await connection.execute(
        `SELECT tool_name, param_name, param_type, required_flag, default_value, max_value
           FROM ai_tool_param
          ORDER BY tool_name, param_name`,
        {},
        {outFormat:oracledb.OUT_FORMAT_OBJECT}
      );
      return toolResult.rows.map((tool) => ({
        name:tool.TOOL_NAME,
        kind:tool.TOOL_KIND,
        enabled:String(tool.ENABLED).toUpperCase() === "Y",
        plsql_name:tool.PLSQL_NAME,
        params:paramResult.rows
          .filter((param) => param.TOOL_NAME === tool.TOOL_NAME)
          .map((param) => ({
            name:param.PARAM_NAME,
            type:param.PARAM_TYPE,
            required:String(param.REQUIRED_FLAG).toUpperCase() === "Y",
            ...(param.DEFAULT_VALUE == null ? {} : {default:param.DEFAULT_VALUE}),
            ...(param.MAX_VALUE == null ? {} : {max:Number(param.MAX_VALUE)})
          }))
      }));
    } finally {
      if (connection) await connection.close();
    }
}

export async function callTool(tool, params, text) {
  if (mode === "mock") return callMockTool(tool, params, text);
  if (tool.name !== "check_activity_at_place") return mockDisabled(tool);
  return callCheckActivityLive(params, text);
}

async function callMockTool(tool, params, text) {
  if (tool.name === "check_activity_at_place") {
    const activity = (params.activity || "").toLowerCase();
    const place = (params.place || "").toLowerCase();
    if (place === "remera" && activity.includes("bakery")) {
      const answers = await readJson("answers/check_activity.json");
      return answers.find((answer) => answer.verdict === "NO");
    }
    if (place === "gisenyi" && activity.includes("flour")) {
      const answers = await readJson("answers/check_activity.json");
      return answers.find((answer) => answer.place.sector === "Gisenyi");
    }
    if (activity.includes("cold")) {
      const answers = await readJson("answers/check_activity.json");
      return answers.find((answer) => answer.activity.activity === "Cold storage");
    }
    if (place === "ambiguous" || place === "remera" && text && /which district/i.test(text)) {
      return ambiguousPlace(text);
    }
    if (activity.includes("ambiguous")) return ambiguousActivity();
    const answers = await readJson("answers/check_activity.json");
    return answers.find((answer) => answer.verdict === "YES");
  }

  if (tool.name === "check_power_at_place") {
    return {
      status:"OK", tool:tool.name, verdict:"CONDITIONAL",
      place:{sector_id:12,sector:params.place || "Gikondo",district:params.district || "Kicukiro"},
      power:{station_id:5,station:"KIGALI SOUTH",station_status:"AMBER",loading_pct:76,headroom_kw:500,safe_single_load_kw:350,model_run_id:1},
      reasons:[{code:"POWER_TIGHT",effect:"CONDITION",meaning:"The requested load is within spare capacity but needs confirmation."}],
      notices:[{code:"N002",message:"Station capacity and load are estimates from a model, not REG measurements."},{code:"N006",message:"The answer is at sector level."}],
      request_id:nextRequestId()
    };
  }
  if (tool.name === "suggest_places_for_activity") {
    return {status:"OK",tool:tool.name,candidates:[{sector_id:60,sector:"Kimironko",district:"Gasabo",zoning_status:"Permitted",headroom_kw:4200},{sector_id:51,sector:"Gisenyi",district:"Rubavu",zoning_status:"Permitted",headroom_kw:800}],notices:[{code:"N007",message:"The activity's power is a typical value, not a measurement."}],request_id:nextRequestId()};
  }
  if (tool.name === "area_outage_risk") {
    return {status:"OK",tool:tool.name,place:{sector:params.place || "Remera",district:params.district || "Gasabo"},station:{station:"KIGALI",status:"AMBER",loading_pct:78,headroom_kw:4200,risk_sentence:"This area has some outage risk and should be monitored."},notices:[{code:"N005",message:"Station capacity and load are estimated."},{code:"N006",message:"The answer is at sector level."}],request_id:nextRequestId()};
  }
  if (tool.name === "what_fits_at_place") {
    return {status:"OK",tool:tool.name,place:{sector:params.place || "Gahanga",district:params.district || "Kicukiro"},candidates:[{activity_id:"A108",activity:"Bakery",peak_kw:80,zoning_status:"Permitted"},{activity_id:"A109",activity:"Cold storage",peak_kw:140,zoning_status:"Conditional"}],notices:[{code:"N007",message:"Activity power values are typical estimates."}],request_id:nextRequestId()};
  }
  if (tool.name === "find_activity") {
    return {status:"OK",tool:tool.name,candidates:[{activity_id:"A201",activity:"Hair salon",category:"Commercial",scale:"Small",typical_kw:12,peak_kw:18},{activity_id:"A202",activity:"Barber shop",category:"Commercial",scale:"Small",typical_kw:8,peak_kw:12}],notices:[{code:"N007",message:"The activity's power is a typical value, not a measurement."}],request_id:nextRequestId()};
  }
  if (tool.name === "explain_result") {
    return {status:"OK",tool:tool.name,request_id:params.request_id || 1002,reasons:[{code:"ZONING_PROHIBITED",meaning:"No zone assumed in the sector permits this kind of activity."}],rule_text:"Zoning is checked before power, and any blocking reason produces NO.",notices:[{code:"N001",message:"Zoning in this prototype is simulated."}],request_id:params.request_id || 1002};
  }
  return mockDisabled(tool);
}

async function callCheckActivityLive(params, text) {
  let connection;
  try {
    connection = await pool.getConnection();
    const result = await connection.execute(
      `BEGIN :r := pkg_advisor.check_activity_at_place(p_place => :place, p_district => :district, p_activity => :activity, p_activity_id => :activity_id, p_user_text => :user_text); END;`,
      {
        r:{dir:oracledb.BIND_OUT,type:oracledb.CLOB},
        place:params.place || null,
        district:params.district || null,
        activity:params.activity || null,
        activity_id:params.activity_id || null,
        user_text:text || params.text || null
      },
      {fetchInfo:{r:{type:oracledb.STRING}}}
    );
    const text = typeof result.outBinds.r === "string" ? result.outBinds.r : await streamToString(result.outBinds.r);
    return JSON.parse(text);
  } catch (error) {
    console.error("Oracle call failed:", error.message);
    return await readMockError("E011");
  } finally {
    if (connection) await connection.close();
  }
}

async function streamToString(stream) {
  const chunks = [];
  for await (const chunk of stream) chunks.push(chunk);
  return chunks.join("");
}

async function mockDisabled(tool) {
  return readMockError("E012");
}

async function readJson(relative) {
  return JSON.parse(await fs.readFile(path.join(root, "mock", relative), "utf8"));
}

async function readMockError(code) {
  const errors = await readJson("errors.json");
  return {status:"ERROR",error_code:code,...errors[code],request_id:nextRequestId()};
}

function ambiguousPlace() {
  return {status:"ERROR",error_code:"E003",message:"That place name exists in more than one district.",hint:"Tell me which district you mean.",candidates:[{sector_id:4,sector:"Remera",district:"Gasabo"},{sector_id:78,sector:"Remera",district:"Gatsibo"}],request_id:nextRequestId()};
}

function ambiguousActivity() {
  return {status:"ERROR",error_code:"E005",message:"Several activities match what you described.",hint:"Pick the closest one from the list.",candidates:[{activity_id:"A108",activity:"Bakery",scale:"Commercial",typical_kw:55,peak_kw:80},{activity_id:"A109",activity:"Cold storage",scale:"Industrial",typical_kw:80,peak_kw:140}],request_id:nextRequestId()};
}

let requestSequence = 2000;
function nextRequestId() { return ++requestSequence; }

export async function mockError(code) {
  return readMockError(code);
}
