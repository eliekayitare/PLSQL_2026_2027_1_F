import {buildAnswerContextLine} from "./answer-context.js";
import {getErrorBadge, getErrorHint, getExplainRuleIds, getReasonRows} from "./answer-details.js";
import {createCopyBlock} from "./trace-ui.js";

const form = document.querySelector("#ask-form");
const question = document.querySelector("#question");
const submit = document.querySelector("#ask-submit");
const result = document.querySelector("#result");
const examples = document.querySelector("#examples");
const sessionId = getSessionId();
let pendingQuery = null;

const exampleQuestions = [
  "Can I open a bakery in Remera?",
  "Is a flour mill allowed in Gisenyi, Rubavu district?",
  "Can Gikondo take a 1.5 MW machine?",
  "Where can I put a cold storage?",
  "Is Remera at risk of power outages?",
  "How much power does a hair salon use?"
];

for (const text of exampleQuestions) {
  const button = document.createElement("button");
  button.type = "button";
  button.textContent = text;
  button.addEventListener("click", () => {
    question.value = text;
    question.focus();
  });
  examples.append(button);
}

form.addEventListener("submit", async (event) => {
  event.preventDefault();
  await ask(question.value);
});

async function ask(text, query, reaskField) {
  submit.disabled = true;
  result.replaceChildren(createStatus("Working..."));
  try {
    const body = {text,session_id:sessionId};
    if (query) {
      body.tool = query.tool;
      body.params = {...query};
    }
    if (reaskField) body.reask = reaskField;
    const response = await fetch("/api/ask", {
      method:"POST",
      headers:{ "Content-Type":"application/json" },
      body:JSON.stringify(body)
    });
    const payload = await response.json();
    if (!response.ok && payload.json?.status !== "ERROR") {
      throw new Error(payload.text || "The request failed.");
    }
    pendingQuery = payload.context || null;
    renderResult(payload);
  } catch (error) {
    const card = createCard("ERROR", "Something went wrong on our side.", "Please try again.");
    result.replaceChildren(card);
  } finally {
    submit.disabled = false;
  }
}

function renderResult(payload) {
  const json = payload.json;
  const card = document.createElement("article");
  card.className = `answer-card ${json.status === "ERROR" ? "ERROR" : json.verdict || "INFO"}`;

  if (json.status === "NEEDS") {
    const heading = document.createElement("h2");
    heading.textContent = json.message || "I need a little more information.";
    card.append(heading);
    if (pendingQuery) card.append(renderPendingQuery(pendingQuery));
    const field = json.missing?.[0];
    if (field) {
      const label = document.createElement("label");
      label.textContent = needsFieldLabel(field);
      const input = document.createElement("input");
      input.className = "needs-input";
      input.type = field === "power_kw" ? "number" : "text";
      if (field === "power_kw") {
        input.min = "0";
        input.step = "any";
      }
      input.autocomplete = "off";
      const continueButton = document.createElement("button");
      continueButton.type = "button";
      continueButton.textContent = "Continue";
      continueButton.addEventListener("click", () => {
        const value = input.value.trim();
        if (!value) {
          input.focus();
          return;
        }
        const nextQuery = {...pendingQuery,[field]:field === "power_kw" ? Number(value) : value};
        if (field === "activity") nextQuery.activity_id = null;
        ask(nextQuery.original_text || question.value, nextQuery);
      });
      label.append(input);
      card.append(label,continueButton);
    }
  } else if (json.status === "ERROR") {
    const errorBadgeText = getErrorBadge(json);
    if (errorBadgeText) {
      const errorBadge = document.createElement("span");
      errorBadge.className = "badge ERROR";
      errorBadge.textContent = errorBadgeText;
      card.append(errorBadge);
    }
    const heading = document.createElement("h2");
    heading.textContent = json.message || payload.text;
    card.append(heading);
    const errorHint = getErrorHint(json);
    if (errorHint) {
      const hint = document.createElement("p");
      hint.className = "error-hint";
      hint.textContent = errorHint;
      card.append(hint);
    }
    if (Array.isArray(json.candidates)) {
      const choices = document.createElement("div");
      choices.className = "candidate-list";
      if (pendingQuery) card.append(renderPendingQuery(pendingQuery));
      for (const candidate of json.candidates) {
        const button = document.createElement("button");
        button.type = "button";
        button.textContent = candidate.sector ? `${candidate.sector}, ${candidate.district}` :
          candidate.activity ? `${candidate.activity} (${candidate.peak_kw || candidate.typical_kw || "?"} kW)` : "Choose";
        button.addEventListener("click", () => {
          const nextQuery = {...(pendingQuery || {})};
          if (candidate.sector) {
            nextQuery.place = candidate.sector;
            nextQuery.district = candidate.district || nextQuery.district;
          } else if (candidate.activity_id) {
            nextQuery.activity = candidate.activity || nextQuery.activity;
            nextQuery.activity_id = candidate.activity_id;
          }
          ask(nextQuery.original_text || question.value, nextQuery);
        });
        choices.append(button);
      }
      card.append(choices);
    }
  } else {
    const contextText = buildAnswerContextLine(json,payload.context);
    if (contextText) {
      const contextLine = document.createElement("p");
      contextLine.className = "answer-context";
      contextLine.textContent = contextText;
      card.append(contextLine);
    }
    const badge = document.createElement("span");
    badge.className = `badge ${json.verdict || ""}`;
    badge.textContent = json.verdict || "INFO";
    const heading = document.createElement("h2");
    const displayText = splitRenderedAnswer(payload.text);
    heading.textContent = displayText.heading;
    card.append(badge,heading);

    const reasonRows = getReasonRows(json);
    if (reasonRows.length) card.append(renderReasons(reasonRows));
    const ruleIds = getExplainRuleIds(json);
    if (ruleIds.length) card.append(renderRuleIds(ruleIds));

    if (displayText.items.length) {
      const list = document.createElement("ol");
      list.className = "candidate-list";
      for (const text of displayText.items) {
        const item = document.createElement("li");
        item.textContent = text;
        list.append(item);
      }
      card.append(list);
    } else if (Array.isArray(json.candidates) && json.candidates.length) {
      const list = document.createElement("ul");
      list.className = "candidate-list";
      for (const candidate of json.candidates) {
        const item = document.createElement("li");
        if (candidate.sector) {
          item.textContent = `${candidate.sector} (${candidate.district || "district"}) - ${candidate.zoning_status || "zoning status unavailable"}${candidate.headroom_kw !== undefined ? `, ${candidate.headroom_kw} kW headroom` : ""}`;
        } else if (candidate.activity) {
          item.textContent = `${candidate.activity}${candidate.peak_kw !== undefined ? ` - ${candidate.peak_kw} kW peak` : ""}${candidate.category ? ` - ${candidate.category}` : ""}${candidate.zoning_status ? ` - ${candidate.zoning_status}` : ""}`;
        } else {
          item.textContent = JSON.stringify(candidate);
        }
        list.append(item);
      }
      card.append(list);
    }
    if (displayText.body) {
      const body = document.createElement("p");
      body.textContent = displayText.body;
      card.append(body);
    }

    if (json.power) {
      const power = json.power;
      const details = document.createElement("details");
      const summary = document.createElement("summary");
      summary.textContent = "Power details";
      const list = document.createElement("p");
      list.textContent = `Station: ${power.station}; status: ${power.station_status}; loading: ${power.loading_pct}%; headroom: ${power.headroom_kw} kW; safe single load: ${power.safe_single_load_kw} kW`;
      details.append(summary,list);
      if (/kva/i.test(question.value)) {
        const assumption = document.createElement("p");
        assumption.textContent = "Assumption: 1 kVA is treated as 1 kW.";
        details.append(assumption);
      }
      card.append(details);
    }

    if (Array.isArray(json.notices) && json.notices.length) {
      const notices = document.createElement("div");
      notices.className = "notices";
      const strong = document.createElement("strong");
      strong.textContent = "Please note";
      notices.append(strong,document.createTextNode(" "));
      for (const notice of json.notices) notices.append(document.createTextNode(`${notice.message} `));
      card.append(notices);
    }

    const actions = document.createElement("div");
    actions.className = "actions";
    if (json.request_id) {
      const why = document.createElement("button");
      why.type = "button";
      why.textContent = "Why this answer?";
      why.addEventListener("click", () => ask("Explain the last answer.", {
        tool:"explain_result",request_id:json.request_id
      }));
      actions.append(why);
    }
    const wrong = document.createElement("button");
    wrong.type = "button";
    wrong.textContent = "This looks wrong";
    wrong.addEventListener("click", () => {
      const place = json.place?.sector || "";
      const activity = json.activity?.activity || "";
      const params = new URLSearchParams();
      if (place) params.set("place", place);
      if (activity) params.set("activity", activity);
      window.location.href = `/contribute.html?${params}`;
    });
    actions.append(wrong);
    card.append(actions);
  }

  if (payload.picker_note) {
    const note = document.createElement("p");
    note.className = "picker-note";
    note.textContent = payload.picker_note;
    card.append(note);
  }

  if (payload.trace) {
    card.append(renderTracePanel(payload));
    if (payload.trace.database_call && payload.json) card.append(renderTranslationPanel(payload));
  }
  result.replaceChildren(card);
}

function renderReasons(reasons) {
  const section = document.createElement("section");
  section.className = "answer-reasons";
  const label = document.createElement("strong");
  label.textContent = "Because:";
  const list = document.createElement("ul");
  for (const reason of reasons) {
    const item = document.createElement("li");
    item.className = "reason-line";
    if (reason.code) {
      const code = document.createElement("span");
      code.className = "reason-code";
      code.textContent = reason.code;
      item.append(code);
    }
    if (reason.effect) {
      const effect = document.createElement("span");
      effect.className = `reason-effect ${reason.effect.toLowerCase()}`;
      effect.textContent = reason.effect;
      item.append(effect);
    }
    if (reason.meaning) {
      const meaning = document.createElement("span");
      meaning.className = "reason-meaning";
      meaning.textContent = reason.meaning;
      item.append(meaning);
    }
    list.append(item);
  }
  section.append(label,list);
  return section;
}

function renderRuleIds(ruleIds) {
  const section = document.createElement("div");
  section.className = "rule-id-list";
  const label = document.createElement("span");
  label.textContent = "Rule IDs:";
  section.append(label);
  for (const ruleId of ruleIds) {
    const badge = document.createElement("span");
    badge.className = "rule-id-badge";
    badge.textContent = ruleId;
    section.append(badge);
  }
  return section;
}

function renderTracePanel(payload) {
  const trace = payload.trace;
  const details = document.createElement("details");
  details.className = "answer-trace";
  const summary = document.createElement("summary");
  summary.textContent = "How this answer was made";
  details.append(summary);

  const questionBlock = document.createElement("section");
  questionBlock.append(createTraceHeading("Your question"));
  questionBlock.append(createTraceText(trace.question || ""));
  details.append(questionBlock);

  const understanding = document.createElement("section");
  understanding.append(createTraceHeading("What the assistant understood"));
  const picker = trace.picker_used === "llm"
    ? trace.provider === "groq" ? "Groq LLM picker" : `LLM picker (${trace.provider || "provider not specified"})`
    : trace.picker_used === "rules"
      ? "Basic reader"
      : trace.picker_used === "structured" ? "Structured selection" : "No picker was used";
  understanding.append(createTraceText(`Picker used: ${picker}.`));
  if (trace.model) understanding.append(createTraceText(`Model: ${trace.model}.`));
  if (trace.key_label) understanding.append(createTraceText(`Key label: ${trace.key_label}.`));
  if (Array.isArray(trace.attempts) && trace.attempts.length) {
    understanding.append(createTraceText(
      `Attempts: ${trace.attempts.map((attempt) => `${attempt.label} (${attempt.outcome})`).join(", ")}.`
    ));
  }
  if (trace.raw_picker_json) {
    understanding.append(createTraceLabel("Raw JSON returned by the model"));
    understanding.append(createCopyBlock(trace.raw_picker_json));
  }
  if (trace.interpretation) {
    understanding.append(createTraceLabel(
      trace.picker_used === "llm" ? "Validated interpretation" : "Picker interpretation"
    ));
    understanding.append(createCopyBlock(JSON.stringify(trace.interpretation,null,2)));
  }
  if (!trace.raw_picker_json && !trace.interpretation) {
    understanding.append(createTraceText("No picker JSON was produced."));
  }
  understanding.append(createTraceLabel("Server decision"));
  understanding.append(createTraceText(trace.decision || "The answer was not sent to a database function."));
  if (payload.json) {
    const rawDetails = document.createElement("details");
    const rawSummary = document.createElement("summary");
    rawSummary.textContent = "Raw details";
    rawDetails.append(rawSummary,createCopyBlock(JSON.stringify(payload.json,null,2)));
    understanding.append(rawDetails);
  }
  details.append(understanding);

  if (trace.database_call) {
    const callBlock = document.createElement("section");
    callBlock.append(createTraceHeading("The database function that was run"));
    callBlock.append(createCopyBlock(trace.database_script || trace.database_call));
    callBlock.append(createTraceText(
      "The assistant only chooses from approved functions. It cannot write its own database code. The real call uses bind variables; visible literals are for display only."
    ));
    details.append(callBlock);

    const returned = document.createElement("section");
    returned.append(createTraceHeading("What the database returned"));
    returned.append(createCopyBlock(trace.database_json || "No raw database JSON was returned."));
    details.append(returned);

    const rendered = document.createElement("section");
    rendered.append(createTraceHeading("How it was turned into words"));
    rendered.append(createCopyBlock(trace.rendered_text || ""));
    const rendererDescription = trace.renderer === "PKG_RENDER.render"
      ? "This wording came from fixed templates in the database, not AI."
      : trace.renderer === "fixed mock templates"
        ? "Mock wording comes from fixed local templates standing in for PKG_RENDER.render, not AI."
        : "The database returned an error; PKG_RENDER.render was not run.";
    rendered.append(createTraceText(rendererDescription));
    details.append(rendered);
  }
  return details;
}

function renderTranslationPanel(payload) {
  const section = document.createElement("section");
  section.className = "translate-panel";
  section.append(createTraceHeading("Paste a database result here to translate it"));
  const textarea = document.createElement("textarea");
  textarea.rows = 7;
  textarea.setAttribute("aria-label","Paste a database JSON result or SQL Developer output");
  const translateButton = document.createElement("button");
  translateButton.type = "button";
  translateButton.textContent = "Translate";
  const status = document.createElement("p");
  status.setAttribute("aria-live","polite");
  const output = document.createElement("div");
  translateButton.addEventListener("click", async () => {
    if (!textarea.value.trim()) {
      status.textContent = "Paste a database result first.";
      textarea.focus();
      return;
    }
    translateButton.disabled = true;
    status.textContent = "Translating...";
    output.replaceChildren();
    try {
      const response = await fetch("/api/render",{
        method:"POST",
        headers:{"Content-Type":"application/json"},
        body:JSON.stringify({
          json_text:textarea.value,
          answer_json:payload.json,
          session_id:sessionId
        })
      });
      const resultPayload = await response.json();
      if (!response.ok) throw new Error(resultPayload.message || "The result could not be translated.");
      status.textContent = resultPayload.notice ? `${resultPayload.notice} ` : "";
      status.textContent += "Translated by fixed templates in the database, not by AI.";
      if (resultPayload.matches_above) status.textContent += " Same as the answer above.";
      else if (resultPayload.differing_keys?.length) {
        status.textContent += ` Differs in: ${resultPayload.differing_keys.join(", ")}.`;
      }
      output.append(createCopyBlock(resultPayload.text));
    } catch (error) {
      status.textContent = error.message || "The result could not be translated.";
    } finally {
      translateButton.disabled = false;
    }
  });
  section.append(textarea,translateButton,status,output);
  return section;
}

function createTraceHeading(text) {
  const heading = document.createElement("h3");
  heading.textContent = text;
  return heading;
}

function createTraceText(text) {
  const paragraph = document.createElement("p");
  paragraph.textContent = text;
  return paragraph;
}

function createTraceLabel(text) {
  const label = document.createElement("strong");
  label.textContent = text;
  return label;
}

function renderPendingQuery(query) {
  const line = document.createElement("div");
  line.className = "pending-query";
  const prefix = document.createElement("strong");
  prefix.textContent = "So far: ";
  line.append(prefix);
  const labels = [
    ["place","place"],
    ["district","district"],
    ["activity","activity"],
    ["power_kw","power (kW)"],
    ["category","category"]
  ];
  for (const [field,label] of labels) {
    if (!line.textContent.endsWith(" ")) line.append(document.createTextNode(", "));
    line.append(document.createTextNode(`${label} `));
    if (query[field]) {
      const value = document.createElement("span");
      value.className = "query-value";
      value.textContent = query[field];
      line.append(value);
      const remove = document.createElement("button");
      remove.type = "button";
      remove.className = "query-remove";
      remove.textContent = "x";
      remove.title = "Remove";
      remove.setAttribute("aria-label",`Remove ${label}`);
      remove.addEventListener("click", () => {
        const nextQuery = {...pendingQuery,[field]:null};
        if (field === "activity") nextQuery.activity_id = null;
        ask(nextQuery.original_text || question.value,nextQuery,field);
      });
      line.append(remove);
    } else {
      line.append(document.createTextNode("?"));
    }
  }
  return line;
}

function needsFieldLabel(field) {
  const labels = {
    place:"Place",
    district:"District",
    activity:"Activity",
    power_kw:"Power needed (kW)",
    category:"Category",
    text:"Activity or search terms",
    request_id:"Earlier answer ID"
  };
  return labels[field] || "More information";
}

function splitRenderedAnswer(text) {
  const withoutNotices = String(text || "").split(/please note:/i)[0].trim();
  const lines = withoutNotices.split(/\r?\n/).map((line) => line.trim()).filter(Boolean);
  const firstLine = lines.shift() || "";
  const firstLineItem = firstLine.search(/\b1\)\s*/);
  const heading = firstLineItem < 0 ? firstLine : firstLine.slice(0,firstLineItem).trim();
  const content = firstLineItem < 0
    ? lines.join(" ")
    : `${firstLine.slice(firstLineItem)} ${lines.join(" ")}`.trim();
  const firstItem = content.search(/\b1\)\s*/);
  if (firstItem < 0) return {heading,items:[],body:lines.join(" ")};
  const numbered = content.slice(firstItem).match(/\d+\)\s*.*?(?=\s+\d+\)\s*|$)/g) || [];
  return {
    heading,
    items:numbered.map((item) => item.replace(/^\d+\)\s*/,"").trim()).filter(Boolean),
    body:""
  };
}

function createStatus(text) {
  const card = document.createElement("article");
  card.className = "answer-card";
  const heading = document.createElement("h2");
  heading.textContent = text;
  card.append(heading);
  return card;
}

function createCard(kind, headingText, hintText) {
  const card = document.createElement("article");
  card.className = `answer-card ${kind}`;
  const heading = document.createElement("h2");
  heading.textContent = headingText;
  const hint = document.createElement("p");
  hint.textContent = hintText;
  card.append(heading,hint);
  return card;
}

function getSessionId() {
  const key = "opa-session-id";
  let value = sessionStorage.getItem(key);
  if (!value) {
    value = crypto.randomUUID();
    sessionStorage.setItem(key,value);
  }
  return value;
}
