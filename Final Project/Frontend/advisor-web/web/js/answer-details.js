const verdictsWithReasons = new Set(["YES","NO","CONDITIONAL"]);

export function getReasonRows(json) {
  if (!verdictsWithReasons.has(json?.verdict) || !Array.isArray(json.reasons)) return [];
  return json.reasons
    .filter((reason) => reason && typeof reason === "object" && !Array.isArray(reason))
    .map((reason) => ({
      code:typeof reason.code === "string" ? reason.code : "",
      effect:typeof reason.effect === "string" ? reason.effect : "",
      meaning:typeof reason.meaning === "string" ? reason.meaning : ""
    }))
    .filter((reason) => reason.code || reason.effect || reason.meaning);
}

export function getErrorBadge(json) {
  if (json?.status !== "ERROR" || typeof json.error_code !== "string" || !json.error_code) return "";
  return `ERROR: ${json.error_code}`;
}

export function getErrorHint(json) {
  return json?.status === "ERROR" && typeof json.hint === "string" ? json.hint : "";
}

export function getExplainRuleIds(json) {
  if (json?.tool !== "explain_result") return [];
  const found = new Set();
  collectRuleIds(json,found);
  return [...found];
}

function collectRuleIds(value,found) {
  if (typeof value === "string") {
    const matches = value.match(/\bBR[A-Z0-9_-]*\d[A-Z0-9_-]*\b/g) || [];
    for (const match of matches) found.add(match);
    return;
  }
  if (Array.isArray(value)) {
    for (const item of value) collectRuleIds(item,found);
    return;
  }
  if (!value || typeof value !== "object") return;
  for (const item of Object.values(value)) collectRuleIds(item,found);
}
