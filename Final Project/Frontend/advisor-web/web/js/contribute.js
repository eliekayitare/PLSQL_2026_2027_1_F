const form = document.querySelector("#contribute-form");
const tableSelect = document.querySelector("#table-select");
const kindSelect = document.querySelector("#kind-select");
const rowKey = document.querySelector("#row-key");
const dynamicFields = document.querySelector("#dynamic-fields");
const note = document.querySelector("#note");
const submit = document.querySelector("#contribute-submit");
const result = document.querySelector("#contribution-result");
const recent = document.querySelector("#recent-contributions");
const sessionId = getSessionId();
let schema = null;
let selectedTable = null;

init();

async function init() {
  const [contributableResponse, schemaResponse] = await Promise.all([
    fetch("/api/contributable"),
    fetch("/api/schema")
  ]);
  const contributable = await contributableResponse.json();
  schema = await schemaResponse.json();

  const defaultOption = document.createElement("option");
  defaultOption.value = "";
  defaultOption.textContent = "Choose table";
  tableSelect.append(defaultOption);

  for (const table of contributable.tables) {
    const option = document.createElement("option");
    option.value = table.table_name;
    option.textContent = table.label || table.table_name;
    tableSelect.append(option);
  }

  tableSelect.addEventListener("change", () => {
    selectedTable = schema.tables.find((table) => table.table_name === tableSelect.value) || null;
    buildFields(selectedTable);
  });

  const place = new URLSearchParams(window.location.search).get("place");
  const activity = new URLSearchParams(window.location.search).get("activity");
  if (place) {
    tableSelect.value = "sector_alias";
    selectedTable = schema.tables.find((table) => table.table_name === "sector_alias");
    buildFields(selectedTable);
  } else if (activity) {
    tableSelect.value = "activity";
    selectedTable = schema.tables.find((table) => table.table_name === "activity");
    buildFields(selectedTable);
  }

  await loadRecent();
}

function buildFields(table) {
  dynamicFields.replaceChildren();
  if (!table) return;

  const columnLabel = document.createElement("label");
  columnLabel.htmlFor = "column-select";
  columnLabel.textContent = "Column";
  const columnSelect = document.createElement("select");
  columnSelect.id = "column-select";
  columnSelect.required = true;

  for (const column of table.columns) {
    const option = document.createElement("option");
    option.value = column.column_name;
    option.textContent = `${column.label || column.column_name}`;
    columnSelect.append(option);
  }
  dynamicFields.append(columnLabel,columnSelect);

  const oldLabel = document.createElement("label");
  oldLabel.htmlFor = "old-value";
  oldLabel.textContent = "Old value (optional)";
  const oldInput = document.createElement("input");
  oldInput.id = "old-value";
  oldInput.maxLength = 500;

  const valueLabel = document.createElement("label");
  valueLabel.htmlFor = "new-value";
  valueLabel.textContent = "New value";
  dynamicFields.append(oldLabel,oldInput,valueLabel);

  let valueControl = null;
  const updateValueControl = () => {
    const column = table.columns.find((item) => item.column_name === columnSelect.value);
    valueControl = createValueControl(column);
    const previous = dynamicFields.querySelector("#new-value");
    if (previous) previous.remove();
    dynamicFields.append(valueControl);
  };
  columnSelect.addEventListener("change", updateValueControl);
  updateValueControl();
  preservePrefill(table,columnSelect,tableSelect.value);
}

function preservePrefill(table, columnSelect, tableName) {
  const params = new URLSearchParams(window.location.search);
  if (tableName === "sector_alias" && params.get("place")) {
    columnSelect.value = "alias_text";
  }
  if (tableName === "activity" && params.get("activity")) {
    columnSelect.value = "activity_name";
  }
  columnSelect.dispatchEvent(new Event("change"));
  if (params.get("place")) rowKey.value = params.get("place");
  if (params.get("activity")) rowKey.value = params.get("activity");
}

function createValueControl(column) {
  if (!column) return document.createElement("input");
  if (column.allowed_values?.length) {
    const select = document.createElement("select");
    select.id = "new-value";
    select.required = true;
    const blank = document.createElement("option");
    blank.value = "";
    blank.textContent = "Choose value";
    select.append(blank);
    for (const optionData of column.allowed_values) {
      const option = document.createElement("option");
      option.value = optionData.value;
      option.textContent = optionData.label;
      select.append(option);
    }
    return select;
  }

  const dataType = String(column.data_type).toUpperCase();
  if (dataType === "CHAR(1)") {
    const select = document.createElement("select");
    select.id = "new-value";
    select.required = true;
    for (const value of ["Y","N"]) {
      const option = document.createElement("option");
      option.value = value;
      option.textContent = value;
      select.append(option);
    }
    return select;
  }
  const control = dataType === "CLOB" || (column.max_length && column.max_length >= 400)
    ? document.createElement("textarea")
    : document.createElement("input");
  control.id = "new-value";
  control.required = true;
  if (control instanceof HTMLInputElement) {
    if (dataType === "NUMBER") {
      control.type = "number";
      control.min = String(column.min_value ?? 0);
      if (column.max_value !== undefined) control.max = String(column.max_value);
      control.step = "any";
    } else if (dataType === "DATE") {
      control.type = "date";
    } else {
      control.type = "text";
    }
  }
  if (control.maxLength !== undefined && column.max_length) control.maxLength = column.max_length;
  return control;
}

form.addEventListener("submit", async (event) => {
  event.preventDefault();
  submit.disabled = true;
  result.replaceChildren();
  const columnSelect = document.querySelector("#column-select");
  const newValue = document.querySelector("#new-value");
  const oldValue = document.querySelector("#old-value");
  if (!selectedTable || !columnSelect || !newValue) {
    renderResultError("Choose a table and column.");
    submit.disabled = false;
    return;
  }
  const body = {
    table:selectedTable.table_name,
    row_key:rowKey.value.trim(),
    column:columnSelect.value,
    old_value:oldValue?.value.trim() || null,
    new_value:newValue.value,
    kind:kindSelect.value,
    note:note.value,
    session_id:sessionId
  };
  try {
    const response = await fetch("/api/contribute",{
      method:"POST",
      headers:{ "Content-Type":"application/json" },
      body:JSON.stringify(body)
    });
    const payload = await response.json();
    if (response.ok && payload.status === "OK") {
      const success = document.createElement("p");
      success.className = "success";
      success.textContent = `${payload.message || "Published."} (${payload.tag || "GUEST_UNVERIFIED"})`;
      result.append(success);
      form.reset();
      dynamicFields.replaceChildren();
      await loadRecent();
    } else {
      renderResultError(payload.message || "The contribution could not be submitted.", payload.hint);
    }
  } catch {
    renderResultError("Something went wrong on our side.","Please try again.");
  } finally {
    submit.disabled = false;
  }
});

function renderResultError(message, hint) {
  const card = document.createElement("div");
  card.className = "error-message";
  const heading = document.createElement("strong");
  heading.textContent = message;
  card.append(heading);
  if (hint) card.append(document.createElement("br"),document.createTextNode(hint));
  result.replaceChildren(card);
}

async function loadRecent() {
  const response = await fetch(`/api/contributions/me?session_id=${encodeURIComponent(sessionId)}`);
  const payload = await response.json();
  recent.replaceChildren();
  if (!payload.items?.length) {
    const empty = document.createElement("p");
    empty.textContent = "No contributions yet.";
    recent.append(empty);
    return;
  }
  for (const item of payload.items) {
    const card = document.createElement("article");
    card.className = "contribution-item";
    const heading = document.createElement("h3");
    heading.textContent = `${item.table}.${item.column || "(row)"}`;
    const value = document.createElement("p");
    value.textContent = `${item.row_key}: ${item.new_value}`;
    const status = document.createElement("p");
    status.textContent = `GUEST_UNVERIFIED - ${item.status}`;
    card.append(heading,value,status);
    recent.append(card);
  }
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
