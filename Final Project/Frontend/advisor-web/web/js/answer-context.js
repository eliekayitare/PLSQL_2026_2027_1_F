export function buildAnswerContextLine(json,context = {}) {
  if (!json || json.status !== "OK") return "";
  const tool = json.tool || context.tool;
  const location = formatLocation(json.place);

  if (tool === "check_activity_at_place") {
    const activity = readText(json.activity?.activity);
    if (activity && location) return `${activity} in ${location}`;
    if (activity) return activity;
    return location ? `In ${location}` : "";
  }

  if (tool === "check_power_at_place") {
    const powerKw = json.power_kw ?? context.power_kw;
    const power = Number.isFinite(Number(powerKw)) && powerKw !== null && powerKw !== ""
      ? `${powerKw} kW`
      : "";
    if (power && location) return `${power} at ${location}`;
    if (power) return power;
    return location ? `At ${location}` : "";
  }

  if (tool === "area_outage_risk") {
    return location ? `Outage risk in ${location}` : "";
  }

  if (tool === "suggest_places_for_activity") {
    const activity = readText(json.activity?.activity) || readText(context.activity);
    const category = readText(json.category) || readText(context.category);
    const subject = activity || category;
    const target = location || districtLocation(json.place?.district || context.district);
    if (subject && target) return `${subject} near ${target}`;
    if (subject) return `${subject} suggestions`;
    return target ? `Suggestions near ${target}` : "";
  }

  if (tool === "what_fits_at_place") {
    const category = readText(json.category) || readText(context.category);
    const subject = category || "Activities";
    return location ? `${subject} near ${location}` : category ? `${category} suggestions` : "";
  }

  if (tool === "find_activity") {
    const search = readText(json.activity?.activity) ||
      readText(context.activity) ||
      readText(json.candidates?.[0]?.activity) ||
      readText(json.candidates?.[0]?.category);
    const powerKw = json.power_kw ?? context.power_kw;
    const subject = search || (powerKw ? `${powerKw} kW activities` : "");
    const target = location || districtLocation(json.place?.district || context.district);
    if (subject && target) return `${subject} near ${target}`;
    if (subject) return `${subject} matches`;
    return target ? `Activities near ${target}` : "";
  }

  return "";
}

function formatLocation(place) {
  const sector = readText(place?.sector);
  const district = readText(place?.district);
  if (sector && district) return `${sector} (${district} district)`;
  if (sector) return sector;
  return district ? `${district} district` : "";
}

function districtLocation(district) {
  const value = readText(district);
  return value ? `${value} district` : "";
}

function readText(value) {
  return typeof value === "string" && value.trim() ? value.trim() : "";
}
