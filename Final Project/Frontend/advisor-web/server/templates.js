export function renderAnswer(data) {
  if (data.status === "ERROR") {
    return `${data.message}${data.hint ? ` ${data.hint}` : ""}`;
  }
  if (!data || data.status !== "OK") return "The answer was not available.";
  const place = data.place;
  const activity = data.activity;
  if (data.verdict === "YES") {
    return `Yes. ${activity?.activity || "This activity"} can be done in ${place?.sector || "this place"} (${place?.district || "district"}). ${getZoningSentence(data)} ${getPowerSentence(data)}`;
  }
  if (data.verdict === "NO") {
    const blocking = data.reasons?.find((reason) => reason.effect === "BLOCKS");
    return `No. ${activity?.activity || "This activity"} should not go in ${place?.sector || "this place"} (${place?.district || "district"}) because ${blocking?.meaning || "it is not suitable here."}`;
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
