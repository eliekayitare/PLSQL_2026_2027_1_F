const form = document.querySelector("#ask-form");
const question = document.querySelector("#question");
const submit = document.querySelector("#ask-submit");
const result = document.querySelector("#result");
const examples = document.querySelector("#examples");
const sessionId = getSessionId();
let lastResult = null;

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

async function ask(text, overrides) {
  submit.disabled = true;
  result.replaceChildren(createStatus("Working..."));
  try {
    const response = await fetch("/api/ask", {
      method:"POST",
      headers:{ "Content-Type":"application/json" },
      body:JSON.stringify({text,session_id:sessionId,overrides})
    });
    const payload = await response.json();
    if (!response.ok && payload.status !== "ERROR") throw new Error(payload.text || "The request failed.");
    lastResult = payload;
    renderResult(payload);
  } catch (error) {
    const card = createCard("ERROR", "Something went wrong on our side.", "Please try again.");
    result.replaceChildren(card);
  } finally {
    submit.disabled = false;
  }
}

function renderResult(payload) {
  const card = document.createElement("article");
  card.className = `answer-card ${payload.status === "ERROR" ? "ERROR" : payload.verdict || "INFO"}`;

  if (payload.status === "ERROR") {
    const heading = document.createElement("h2");
    heading.textContent = payload.data?.message || payload.text;
    const hint = document.createElement("p");
    hint.textContent = payload.data?.hint || "";
    card.append(heading,hint);
    if (Array.isArray(payload.data?.candidates)) {
      const choices = document.createElement("div");
      choices.className = "candidate-list";
      for (const candidate of payload.data.candidates) {
        const button = document.createElement("button");
        button.type = "button";
        button.textContent = candidate.sector ? `${candidate.sector}, ${candidate.district}` :
          candidate.activity ? `${candidate.activity} (${candidate.peak_kw || candidate.typical_kw || "?"} kW)` : "Choose";
        button.addEventListener("click", () => ask(question.value, candidate.sector
          ? {place:candidate.sector,district:candidate.district}
          : {activity_id:candidate.activity_id}));
        choices.append(button);
      }
      card.append(choices);
    }
  } else {
    const badge = document.createElement("span");
    badge.className = `badge ${payload.verdict || ""}`;
    badge.textContent = payload.verdict;
    const heading = document.createElement("h2");
    heading.textContent = payload.text;
    card.append(badge,heading);

    if (payload.data?.power) {
      const power = payload.data.power;
      const details = document.createElement("details");
      const summary = document.createElement("summary");
      summary.textContent = "Power details";
      const list = document.createElement("p");
      list.textContent = `Station: ${power.station}; status: ${power.station_status}; loading: ${power.loading_pct}%; headroom: ${power.headroom_kw} kW; safe single load: ${power.safe_single_load_kw} kW`;
      details.append(summary,list);
      card.append(details);
    }

    if (Array.isArray(payload.data?.notices) && payload.data.notices.length) {
      const notices = document.createElement("div");
      notices.className = "notices";
      const strong = document.createElement("strong");
      strong.textContent = "Please note";
      notices.append(strong,document.createTextNode(" "));
      for (const notice of payload.data.notices) notices.append(document.createTextNode(`${notice.message} `));
      card.append(notices);
    }

    const actions = document.createElement("div");
    actions.className = "actions";
    if (payload.request_id) {
      const why = document.createElement("button");
      why.type = "button";
      why.textContent = "Why this answer?";
      why.addEventListener("click", () => ask("Explain the last answer.", {request_id:payload.request_id}));
      actions.append(why);
    }
    const wrong = document.createElement("button");
    wrong.type = "button";
    wrong.textContent = "This looks wrong";
    wrong.addEventListener("click", () => {
      const place = payload.data?.place?.sector || "";
      const activity = payload.data?.activity?.activity || "";
      const params = new URLSearchParams();
      if (place) params.set("place", place);
      if (activity) params.set("activity", activity);
      window.location.href = `/contribute.html?${params}`;
    });
    actions.append(wrong);
    card.append(actions);
  }

  if (payload.data) {
    const details = document.createElement("details");
    const summary = document.createElement("summary");
    summary.textContent = "Raw details";
    const pre = document.createElement("pre");
    pre.textContent = JSON.stringify(payload.data,null,2);
    details.append(summary,pre);
    card.append(details);
  }
  result.replaceChildren(card);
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
