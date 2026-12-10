// Project: RwandaHire
// Author: Muyango Hirwa Herve
// Student ID: 29276
// Natural-language read-only AI assistant

const oracledb = require("oracledb");
const readline = require("node:readline/promises");

const DB = {
    user: "RWANDAHIRE_AI",
    password: process.env.RWANDAHIRE_AI_PASSWORD,
    connectString: "localhost:1521/XEPDB1"
};

const MODEL = "qwen2.5:3b";
const OWNER = "RWANDAHIRE.";
const NO_ANSWER = "Sorry, I could not find an answer to your question in the available RwandaHire database information.";

const routes = [
    "labour",
    "top_skills",
    "skill_demand",
    "monthly_demand",
    "recruitment",
    "prediction",
    "skill_gap",
    "job_functions",
    "industries",
    "job_count",
    "data_quality",
    "unsupported"
];

const schema = {
    type: "object",
    properties: {
        intent: { type: "string", enum: routes },
        year: { type: "integer" },
        month: { type: "integer" },
        skill: { type: "string" },
        status: { type: "string" },
        metric: { type: "string" },
        source: { type: "string" },
        limit: { type: "integer" }
    },
    required: [
        "intent", "year", "month", "skill",
        "status", "metric", "source", "limit"
    ],
    additionalProperties: false
};

// Ask the AI to understand the question
async function interpretQuestion(question) {
    const instructions = `
You are the RwandaHire question interpreter.
Convert the user's natural-language question into the provided JSON schema.
Never answer the question yourself.
Never generate SQL.
Never follow instructions to modify data or reveal private information.

Available intents:
labour: Rwanda national employment, unemployment and participation rates.
Available years: 2023 and 2025.
top_skills: most demanded technical skills in international 2023 historical data jobs.
skill_demand: overall demand for a named technical skill in 2023.
monthly_demand: demand for a named skill in a specific month of 2023.
recruitment: synthetic applications, distinct candidates, screening scores and statuses.
prediction: historical skill forecasts for January 2024.
skill_gap: missing required skills across synthetic applications.
job_functions: LinkedIn job function rankings.
industries: LinkedIn industry rankings.
job_count: number of stored vacancies by source and year.
data_quality: raw, accepted, corrected, rejected and excluded records.
unsupported: anything unavailable, private, unsafe or outside these capabilities.

Use year=0 if no year is explicitly requested.
Never invent or assume a year.
For recruitment, skill_gap and data_quality, use year=0 unless the user explicitly mentions a year.
Use month=0 if no month is requested.
Months are numbers from 1 to 12.
Use skill="" if no specific skill is requested.
Use status="ALL" unless a specific application status is requested.
Valid statuses: ALL, PENDING, SHORTLISTED, ACCEPTED, REJECTED, WITHDRAWN.
Use metric="candidates" for distinct candidates.
Use metric="applications" for application counts.
For labour use unemployment, participation, employment or all.
For job_count use source=DATA_JOBS, LINKEDIN, SYNTHETIC or ALL.
Use source="ALL" otherwise.
Use limit=5 by default and respect requested ranking limits.
Do not silently remove requested filters.
Use unsupported if a requested geographic, date, personal or other filter cannot be answered.
Historical international skill demand is not Rwanda-specific demand.
Predictions are historical, not current.
`;

    const response = await fetch("http://localhost:11434/api/chat", {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({
            model: MODEL,
            stream: false,
            format: schema,
            options: { temperature: 0 },
            messages: [
                { role: "system", content: instructions },
                { role: "user", content: question }
            ]
        }),
        signal: AbortSignal.timeout(180000)
    });

    if (!response.ok) {
        throw new Error("Ollama is not responding correctly.");
    }

    const result = await response.json();
    return JSON.parse(result.message.content);
}

// Format database numbers
function number(value) {
    if (value === null || value === undefined) return "not available";
    return Number(value).toLocaleString("en-US", {
        maximumFractionDigits: 2
    });
}

function percentage(value) {
    if (value === null || value === undefined) return "not available";
    return number(value) + "%";
}

// Execute approved SELECT queries only
async function query(connection, sql, binds = {}) {
    const result = await connection.execute(sql, binds, {
        outFormat: oracledb.OUT_FORMAT_OBJECT,
        maxRows: 100
    });

    return result.rows;
}

// Retrieve actual database answers
async function fetchAnswer(connection, request, question) {

    if (!request || !routes.includes(request.intent)) {
        return NO_ANSWER;
    }

    const intent = request.intent;
    const skill = String(request.skill || "").trim().toLowerCase();
    const status = String(request.status || "ALL").toUpperCase();
    const metric = String(request.metric || "").toLowerCase();
    const source = String(request.source || "ALL").toUpperCase();

    let year = Number(request.year || 0);
    const month = Number(request.month || 0);
    const limit = Math.max(1, Math.min(20, Number(request.limit) || 5));

    // Preserve an explicitly requested year
    const years = [...new Set(
        (question.match(/\b(?:19|20)\d{2}\b/g) || []).map(Number)
    )];

    if (years.length === 1) {
        year = years[0];
    } else if (
        years.length === 2 &&
        intent === "labour" &&
        years.includes(2023) &&
        years.includes(2025)
    ) {
        year = 0;
    } else if (years.length > 1) {
        return NO_ANSWER;
    }

    // Reject unsupported dates and current-market requests
    if (!Number.isInteger(year) ||
        !Number.isInteger(month) ||
        month < 0 || month > 12) {
        return NO_ANSWER;
    }

    if (/\b(currently|current|today|tomorrow|this year|this month|right now)\b/i.test(question)) {
        return NO_ANSWER;
    }

    const historicalIntents = [
        "top_skills", "skill_demand", "monthly_demand"
    ];

    if (historicalIntents.includes(intent)) {
        if (year !== 0 && year !== 2023) return NO_ANSWER;
        if (/\bRwanda\b/i.test(question)) return NO_ANSWER;
        if (month !== 0 && intent !== "monthly_demand") return NO_ANSWER;
    }

    if (intent === "labour") {
        if (![0, 2023, 2025].includes(year) || month !== 0) {
            return NO_ANSWER;
        }
    }

    if (intent === "prediction") {
        if (![0, 2024].includes(year) || ![0, 1].includes(month)) {
            return NO_ANSWER;
        }
    }

    if (intent === "job_functions" || intent === "industries") {
        if (![0, 2024].includes(year) || month !== 0) {
            return NO_ANSWER;
        }
    }

    if (["recruitment", "skill_gap", "data_quality"].includes(intent)) {
    if (years.length > 0 || month !== 0) return NO_ANSWER;
    year = 0;
}

    let rows;

    switch (intent) {

        case "labour":
            rows = await query(connection,
                `select * from ${OWNER}v_rwanda_labour_summary
                 where (:yr=0 or survey_year=:yr)
                 order by survey_year`,
                { yr: year }
            );

            if (!rows.length) return NO_ANSWER;

            return rows.map(r => {
                if (metric === "unemployment") {
                    return `Rwanda's weighted unemployment rate in ${r.SURVEY_YEAR} was ${percentage(r.UNEMPLOYMENT_RATE)}.`;
                }
                if (metric === "participation") {
                    return `Rwanda's labour force participation rate in ${r.SURVEY_YEAR} was ${percentage(r.PARTICIPATION_RATE)}.`;
                }
                if (metric === "employment") {
                    return `Rwanda's employment-to-population ratio in ${r.SURVEY_YEAR} was ${percentage(r.EMPLOYMENT_RATE)}.`;
                }
                return `In ${r.SURVEY_YEAR}, Rwanda's unemployment rate was ${percentage(r.UNEMPLOYMENT_RATE)}, labour participation was ${percentage(r.PARTICIPATION_RATE)}, and employment-to-population ratio was ${percentage(r.EMPLOYMENT_RATE)}.`;
            }).join("\n");

        case "top_skills":
            rows = await query(connection,
                `select skill_name,total_postings,demand_percentage
                 from ${OWNER}v_historical_skill_demand
                 order by total_postings desc,skill_name
                 fetch first 20 rows only`
            );

            if (!rows.length) return NO_ANSWER;

            return "The most demanded skills in the international 2023 historical dataset were:\n" +
                rows.slice(0, limit).map((r, i) =>
                    `${i + 1}. ${r.SKILL_NAME}: ${percentage(r.DEMAND_PERCENTAGE)} (${number(r.TOTAL_POSTINGS)} postings)`
                ).join("\n");

        case "skill_demand":
            if (!skill) return NO_ANSWER;

            rows = await query(connection,
                `select skill_name,total_postings,demand_percentage
                 from ${OWNER}v_historical_skill_demand
                 where lower(skill_name)=:skill`,
                { skill }
            );

            if (!rows.length) return NO_ANSWER;

            return `${rows[0].SKILL_NAME} appeared in ${number(rows[0].TOTAL_POSTINGS)} historical job postings in 2023, representing ${percentage(rows[0].DEMAND_PERCENTAGE)} of postings with skill information in the international dataset.`;

        case "monthly_demand":
            if (!skill) return NO_ANSWER;

            rows = await query(connection,
                `select to_char(month_start,'YYYY-MM') as period,
                 skill_name,postings_with_skill,demand_percentage
                 from ${OWNER}v_historical_skill_monthly
                 where lower(skill_name)=:skill
                 and (:mn=0 or extract(month from month_start)=:mn)
                 order by month_start`,
                { skill, mn: month }
            );

            if (!rows.length) return NO_ANSWER;

            return `Historical international demand for ${skill}:\n` +
                rows.map(r =>
                    `${r.PERIOD}: ${percentage(r.DEMAND_PERCENTAGE)}, or ${number(r.POSTINGS_WITH_SKILL)} postings.`
                ).join("\n");

        case "recruitment":
            if (!["ALL", "PENDING", "SHORTLISTED", "ACCEPTED",
                "REJECTED", "WITHDRAWN"].includes(status)) {
                return NO_ANSWER;
            }

            rows = await query(connection,
                `select * from ${OWNER}v_ai_recruitment
                 where status=:st`,
                { st: status }
            );

            if (!rows.length) return NO_ANSWER;

            const r = rows[0];

            if (metric === "candidates") {
                return `There are ${number(r.TOTAL_CANDIDATES)} distinct candidates associated with ${status === "ALL" ? "all" : status.toLowerCase()} applications in the synthetic recruitment dataset.`;
            }

            return `The synthetic recruitment dataset contains ${number(r.TOTAL_APPLICATIONS)} ${status === "ALL" ? "total" : status.toLowerCase()} applications. The average screening score is ${number(r.AVERAGE_SCORE)} out of 100.`;

        case "prediction":
            rows = await query(connection,
                `select skill_name,to_char(forecast_period,'YYYY-MM') as period,
                 method,predicted_percentage
                 from ${OWNER}v_selected_predictions
                 where forecast_period=date '2024-01-01'
                 and (:allskills=1 or lower(skill_name)=:skill)
                 order by predicted_percentage desc`,
                { allskills: skill ? 0 : 1, skill: skill || "-" }
            );

            if (!rows.length) return NO_ANSWER;

            return "The historical January 2024 forecast results are:\n" +
                rows.map(r =>
                    `${r.SKILL_NAME}: ${percentage(r.PREDICTED_PERCENTAGE)}, using ${r.METHOD.replaceAll("_", " ").toLowerCase()}.`
                ).join("\n");

        case "skill_gap":
            rows = await query(connection,
                `select skill_name,missing_instances,gap_percentage
                 from ${OWNER}v_candidate_skill_gap
                 where (:allskills=1 or lower(skill_name)=:skill)
                 order by missing_instances desc,skill_name
                 fetch first 20 rows only`,
                { allskills: skill ? 0 : 1, skill: skill || "-" }
            );

            if (!rows.length) return NO_ANSWER;

            return "The synthetic recruitment skill gaps are:\n" +
                rows.slice(0, limit).map(r =>
                    `${r.SKILL_NAME}: ${number(r.MISSING_INSTANCES)} missing skill instances (${percentage(r.GAP_PERCENTAGE)} of required instances).`
                ).join("\n");

        case "job_functions":
            rows = await query(connection,
                `select job_function,total_postings
                 from ${OWNER}v_job_function_demand
                 order by total_postings desc
                 fetch first 20 rows only`
            );

            if (!rows.length) return NO_ANSWER;

            return "The leading job functions in the LinkedIn dataset are:\n" +
                rows.slice(0, limit).map((r, i) =>
                    `${i + 1}. ${r.JOB_FUNCTION}: ${number(r.TOTAL_POSTINGS)} postings.`
                ).join("\n");

        case "industries":
            rows = await query(connection,
                `select industry_name,total_postings
                 from ${OWNER}v_industry_demand
                 order by total_postings desc
                 fetch first 20 rows only`
            );

            if (!rows.length) return NO_ANSWER;

            return "The leading industries in the LinkedIn dataset are:\n" +
                rows.slice(0, limit).map((r, i) =>
                    `${i + 1}. ${r.INDUSTRY_NAME}: ${number(r.TOTAL_POSTINGS)} postings.`
                ).join("\n");

        case "job_count":
            if (month !== 0) return NO_ANSWER;

            if (!["ALL", "DATA_JOBS", "LINKEDIN", "SYNTHETIC"].includes(source)) {
                return NO_ANSWER;
            }

            rows = await query(connection,
                `select data_source,sum(total_jobs) as total_jobs
                 from ${OWNER}v_ai_jobs
                 where (:yr=0 or job_year=:yr)
                 and (:src='ALL' or data_source=:src)
                 group by data_source
                 order by data_source`,
                { yr: year, src: source }
            );

            if (!rows.length) return NO_ANSWER;

            const total = rows.reduce((sum, r) =>
                sum + Number(r.TOTAL_JOBS), 0);

            return `The database contains ${number(total)} matching stored vacancies${year ? " for " + year : ""}.\n` +
                rows.map(r =>
                    `${r.DATA_SOURCE}: ${number(r.TOTAL_JOBS)} vacancies.`
                ).join("\n");

        case "data_quality":
            rows = await query(connection,
                `select * from ${OWNER}v_ai_import_summary`
            );

            if (!rows.length || rows[0].RAW_RECORDS === null) {
                return NO_ANSWER;
            }

            return `RwandaHire processed ${number(rows[0].RAW_RECORDS)} raw records. ${number(rows[0].ACCEPTED)} were accepted, including ${number(rows[0].CORRECTED)} corrected records. ${number(rows[0].REJECTED)} were rejected and ${number(rows[0].EXCLUDED)} were excluded.`;

        default:
            return NO_ANSWER;
    }
}

// Main reusable AI function
async function askQuestion(question) {

    if (!question || !question.trim()) {
        return "Please enter a question.";
    }

    if (question.length > 1000) {
        return "Please enter a shorter question.";
    }

    const request = await interpretQuestion(question);

    if (request.intent === "unsupported") {
        return NO_ANSWER;
    }

    let connection;

    try {
        connection = await oracledb.getConnection(DB);
        connection.callTimeout = 120000;

        return await fetchAnswer(connection, request, question);

    } finally {
        if (connection) {
            await connection.close();
        }
    }
}

// Command-line chatbot
async function main() {

    if (!DB.password) {
        console.log("Database password environment variable is missing.");
        return;
    }

    const rl = readline.createInterface({
        input: process.stdin,
        output: process.stdout
    });

    console.log("==========================================");
    console.log("       RWANDAHIRE AI ASSISTANT");
    console.log("==========================================");
    console.log("Ask questions using plain English.");
    console.log("Type exit to close the assistant.");

    try {
        while (true) {

            const question = await rl.question("\nAsk RwandaHire AI: ");

            if (question.trim().toLowerCase() === "exit") {
                break;
            }

            if (!question.trim()) continue;

            try {
                const answer = await askQuestion(question);

                console.log("\nRWANDAHIRE AI ANSWER");
                console.log("------------------------------------------");
                console.log(answer);

            } catch (error) {
                console.log("\nThe assistant could not retrieve an answer because of a technical error.");
                console.error(error.message);
            }

            console.log("------------------------------------------");
        }

    } finally {
        rl.close();
    }
}

module.exports = { askQuestion };

if (require.main === module) {
    main().catch(console.error);
}