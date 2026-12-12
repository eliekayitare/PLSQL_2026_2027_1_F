const loginPanel = document.querySelector("#login-panel");
const loginForm = document.querySelector("#login-form");
const loginResult = document.querySelector("#login-result");
const adminPanel = document.querySelector("#admin-panel");
const pendingList = document.querySelector("#pending-list");
const editTable = document.querySelector("#edit-table");
const editColumn = document.querySelector("#edit-column");
const editValueHost = document.querySelector("#edit-value-host");
const editForm = document.querySelector("#edit-form");
const editResult = document.querySelector("#edit-result");
const historyTable = document.querySelector("#history-table");
const historyRow = document.querySelector("#history-row");
const historyLimit = document.querySelector("#history-limit");
const historyList = document.querySelector("#history-list");
const llmModelStatus = document.querySelector("#llm-model-status");
const llmKeyList = document.querySelector("#llm-key-list");
let schema = null;
let selectedTable = null;

checkSession();

loginForm.addEventListener("submit", async (event) => {
  event.preventDefault();
  loginResult.replaceChildren();
  const passphrase = document.querySelector("#admin-passphrase").value;
  const name = document.querySelector("#admin-name").value;
  const response = await fetch("/api/admin/login",{
    method:"POST",
    headers:{ "Content-Type":"application/json" },
    body:JSON.stringify({passphrase,name})
  });
  const payload = await response.json();
  if (response.ok) {
    showAdmin(payload.name);
  } else {
    renderMessage(loginResult,payload.message,payload.hint);
  }
});

document.querySelector("#logout-button").addEventListener("click", async () => {
  await fetch("/api/admin/logout",{method:"POST"});
  location.reload();
});

async function checkSession() {
  const response = await fetch("/api/admin/session");
  if (response.ok) {
    const payload = await response.json();
    showAdmin(payload.name);
  }
}

async function showAdmin(name) {
  loginPanel.hidden = true;
  adminPanel.hidden = false;
  document.querySelector("#admin-name-heading").textContent = name;
  await initSchema();
  await loadLlmStatus();
  await loadPending();
  await loadHistory();
  await loadOverview();
}

async function loadLlmStatus() {
  const response = await fetch("/api/admin/llm_status");
  if (!response.ok) return;
  const payload = await response.json();
  llmModelStatus.textContent = payload.model
    ? `Model: ${payload.model} (${payload.model_source || "auto"})`
    : "No model is configured.";
  llmKeyList.replaceChildren();
  if (!payload.keys?.length) {
    const empty = document.createElement("p");
    empty.textContent = "No Groq keys are configured.";
    llmKeyList.append(empty);
    return;
  }
  for (const key of payload.keys) {
    const row = document.createElement("div");
    row.className = "llm-key-row";
    const name = document.createElement("strong");
    name.textContent = key.label;
    const status = document.createElement("span");
    const lastUsed = key.last_used ? new Date(key.last_used).toLocaleString() : "never";
    status.textContent = `${key.state} | ${key.requests} requests | last used ${lastUsed} | last result ${key.last_result}`;
    const testButton = document.createElement("button");
    testButton.type = "button";
    testButton.textContent = "Test";
    testButton.addEventListener("click",() => testLlmKey(key.label,testButton,status));
    row.append(name,status,testButton);
    llmKeyList.append(row);
  }
}

async function testLlmKey(label,button,status) {
  button.disabled = true;
  button.textContent = "Testing...";
  try {
    const response = await fetch("/api/admin/llm_test",{
      method:"POST",
      headers:{"Content-Type":"application/json"},
      body:JSON.stringify({label})
    });
    const payload = await response.json();
    status.textContent = response.ok ? `Test result: ${payload.result}` : "Test failed.";
    await loadLlmStatus();
  } catch {
    status.textContent = "Test failed.";
  } finally {
    button.disabled = false;
    button.textContent = "Test";
  }
}

async function initSchema() {
  const response = await fetch("/api/schema");
  schema = await response.json();
  for (const target of [editTable,historyTable]) {
    const blank = document.createElement("option");
    blank.value = "";
    blank.textContent = target === historyTable ? "All tables" : "Choose table";
    target.append(blank);
  }
  for (const table of schema.tables) {
    const editOption = document.createElement("option");
    editOption.value = table.table_name;
    editOption.textContent = table.label || table.table_name;
    editTable.append(editOption);
    const historyOption = document.createElement("option");
    historyOption.value = table.table_name;
    historyOption.textContent = table.label || table.table_name;
    historyTable.append(historyOption);
  }
  editTable.addEventListener("change", updateEditColumns);
}

function updateEditColumns() {
  editColumn.replaceChildren();
  editValueHost.replaceChildren();
  selectedTable = schema.tables.find((table) => table.table_name === editTable.value) || null;
  if (!selectedTable) return;
  for (const column of selectedTable.columns) {
    const option = document.createElement("option");
    option.value = column.column_name;
    option.textContent = `${column.label || column.column_name}`;
    editColumn.append(option);
  }
  updateEditValue();
  editColumn.addEventListener("change", updateEditValue);
}

function updateEditValue() {
  editValueHost.replaceChildren();
  const column = selectedTable?.columns.find((item) => item.column_name === editColumn.value);
  if (!column) return;
  const control = createControl(column);
  editValueHost.append(control);
}

function createControl(column) {
  if (column.allowed_values?.length) {
    const select = document.createElement("select");
    select.id = "edit-new-value";
    select.required = true;
    for (const optionData of column.allowed_values) {
      const option = document.createElement("option");
      option.value = optionData.value;
      option.textContent = optionData.label;
      select.append(option);
    }
    return select;
  }
  const control = column.data_type === "DATE" ? document.createElement("input") :
    column.data_type === "NUMBER" ? document.createElement("input") :
    (column.max_length && column.max_length >= 400 ? document.createElement("textarea") : document.createElement("input"));
  control.id = "edit-new-value";
  control.required = true;
  if (control instanceof HTMLInputElement) {
    if (column.data_type === "NUMBER") { control.type = "number"; control.min = String(column.min_value ?? 0); if (column.max_value !== undefined) control.max = String(column.max_value); control.step = "any"; }
    else if (column.data_type === "DATE") control.type = "date";
    else control.type = "text";
  }
  if (control.maxLength !== undefined && column.max_length) control.maxLength = column.max_length;
  return control;
}

async function loadPending() {
  const response = await fetch("/api/admin/pending");
  if (!response.ok) return;
  const payload = await response.json();
  pendingList.replaceChildren();
  if (!payload.items.length) {
    const empty = document.createElement("p");
    empty.textContent = "No pending contributions.";
    pendingList.append(empty);
    return;
  }
  for (const item of payload.items) {
    const card = document.createElement("article");
    card.className = "admin-card";
    const heading = document.createElement("h3");
    heading.textContent = `${item.table}.${item.column}`;
    const values = document.createElement("p");
    values.textContent = `Row ${item.row_key}: ${item.old_value ?? "(not set)"} -> ${item.new_value}`;
    const details = document.createElement("p");
    details.textContent = `${item.kind} | ${item.note || "No note"} | ${item.submitted_at}`;
    const actions = document.createElement("div");
    actions.className = "actions";
    const approve = document.createElement("button");
    approve.type = "button";
    approve.textContent = "Approve";
    approve.addEventListener("click", () => decide(item.contribution_id,"approve",""));
    const reject = document.createElement("button");
    reject.type = "button";
    reject.textContent = "Reject";
    reject.className = "danger-button";
    reject.addEventListener("click", () => {
      if (!confirm(`Reject contribution ${item.contribution_id}?`)) return;
      const note = prompt("Rejection note (optional)") || "";
      decide(item.contribution_id,"reject",note);
    });
    actions.append(approve,reject);
    card.append(heading,values,details,actions);
    pendingList.append(card);
  }
}

async function decide(id, action, note) {
  const response = await fetch(`/api/admin/${action}/${id}`,{
    method:"POST",
    headers:{ "Content-Type":"application/json" },
    body:JSON.stringify({note})
  });
  if (response.ok) {
    await loadPending();
    await loadHistory();
    await loadOverview();
  }
}

editForm.addEventListener("submit", async (event) => {
  event.preventDefault();
  const newValue = document.querySelector("#edit-new-value");
  if (!newValue) return;
  const body = {
    table:editTable.value,
    row_key:document.querySelector("#edit-row-key").value,
    column:editColumn.value,
    old_value:document.querySelector("#edit-old-value").value,
    new_value:newValue.value,
    note:document.querySelector("#edit-note").value
  };
  const response = await fetch("/api/admin/edit",{
    method:"POST",
    headers:{ "Content-Type":"application/json" },
    body:JSON.stringify(body)
  });
  const payload = await response.json();
  if (response.ok) {
    renderMessage(editResult,"Data saved.",`Changed ${payload.table}.${payload.column} for row ${payload.row_key}.`);
    await loadHistory();
    await loadOverview();
  } else {
    renderMessage(editResult,payload.message,payload.hint);
  }
});

document.querySelector("#history-load").addEventListener("click",loadHistory);

async function loadHistory() {
  const params = new URLSearchParams();
  if (historyTable.value) params.set("table",historyTable.value);
  if (historyRow.value) params.set("row_key",historyRow.value);
  params.set("limit",historyLimit.value || "10");
  const response = await fetch(`/api/admin/history?${params}`);
  if (!response.ok) return;
  const payload = await response.json();
  historyList.replaceChildren();
  for (const item of payload.items) {
    const card = document.createElement("article");
    card.className = "history-item";
    const heading = document.createElement("h3");
    heading.textContent = `${item.event} - ${item.table}.${item.row_key}`;
    const details = document.createElement("p");
    details.textContent = `${item.actor} (${item.role}) | ${item.changed_at} | ${item.old_value ?? "(not set)"} -> ${item.new_value}`;
    card.append(heading,details);
    if (item.note) {
      const note = document.createElement("p");
      note.textContent = `Note: ${item.note}`;
      card.append(note);
    }
    historyList.append(card);
  }
}

async function loadOverview() {
  const response = await fetch("/api/admin/overview");
  if (!response.ok) return;
  const payload = await response.json();
  const host = document.querySelector("#overview");
  host.textContent = `Pending: ${payload.pending} | Approved: ${payload.approved} | Rejected: ${payload.rejected} | Applied/unverified: ${payload.applied_unverified} | Edits in last hour: ${payload.edits_last_hour}`;
}

function renderMessage(host,message,hint) {
  host.replaceChildren();
  const card = document.createElement("div");
  card.className = "error-message";
  const strong = document.createElement("strong");
  strong.textContent = message;
  card.append(strong);
  if (hint) card.append(document.createElement("br"),document.createTextNode(hint));
  host.append(card);
}
