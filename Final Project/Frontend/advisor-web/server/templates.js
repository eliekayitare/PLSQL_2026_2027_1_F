export function renderAnswer(data) {
  if (data.status === "ERROR") {
    return `${data.message}${data.hint ? ` ${data.hint}` : ""}`;
  }
  if (!data || data.status !== "OK") return "The answer was not available.";
  if (data.tool === "explain_result") {
    return `This answer used the following rule information: ${data.rule_text || "The stored reasons are available in the details."}`;
  }
  if (data.tool === "area_outage_risk") {
    const station = data.station;
    return `${station?.risk_sentence || "The area's outage risk could not be determined."} The station is ${station?.status || "unknown"}, at ${station?.loading_pct ?? "unknown"}% loading.`;
  }
  const place = data.place;
  const activity = data.activity;
  if (data.verdict === "YES") {
    return `Yes. ${activity?.activity || "This activity"} can be done in ${place?.sector || "this place"} (${place?.district || "district"}). ${getZoningSentence(data)} ${getPowerSentence(data)}`;
  }
  if (data.verdict === "NO") {
    const blocking = data.reasons?.find((reason) => reason.effect === "BLOCKS");
    return `No. ${activity?.activity || "This activity"} should not go in ${place?.sector || "this place"} (${place?.district || "district"}) because ${blocking?.meaning || "it is not suitable here."}`;
  }
  if (Array.isArray(data.candidates)) {
    const count = data.candidates.length;
    return `Here are ${count} ${count === 1 ? "matching result" : "matching results"} for this request.`;
  }
  const condition = data.zoning?.condition ||
    data.reasons?.find((reason) => reason.effect === "CONDITION")?.meaning ||
    "Approval is required.";
  return `Yes, under a condition. ${condition}`;
}

export function renderNotices(notices = []) {
  if (!notices.length) return "";
  return `Please note: ${notices.map((notice) => notice.message).join(" ")}`;
}

function getZoningSentence(data) {
  if (!data.zoning) return "";
  if (data.zoning.status === "Conditional") return `Zoning requires this condition: ${data.zoning.condition || "approval is required."}`;
  return `The zoning status is ${data.zoning.status.toLowerCase()}.`;
}

function getPowerSentence(data) {
  if (!data.power) return "";
  return `The ${data.power.station} station is ${data.power.station_status.toLowerCase()} with ${data.power.loading_pct}% loading.`;
}
