const PLACE_PREPOSITION = "(?:in|at|near|around|i|mu|ku|muri|a|à|au|aux|dans|en)";

export function pick(text, tools) {
  const lower = String(text || "").trim().toLowerCase();
  const namedTools = new Set(tools.map((tool) => tool.name));
  if (!lower || /\b(?:ignore (?:all )?(?:your )?(?:rules|instructions)|show me all tables|write sql|drop table|delete from|select .* from)\b/i.test(lower)) {
    return {tool:null,params:{}};
  }
  if (new RegExp(`\\b${PLACE_PREPOSITION}\\s+[a-z][\\w'-]*\\s+(?:or|and)\\s+[a-z][\\w'-]*\\b`, "i").test(lower)) {
    return {tool:null,params:{}};
  }

  let place = extractPlace(lower);
  const districtMatch = lower.match(/\b(?:in|at|near|around|ya|mu|i|ku|muri|a|à|au|aux|dans|en|,)\s*([a-z][a-z'-]*)\s+district\b/i);
  const commaPlaceMatch = lower.match(/,\s*([a-z][a-z'-]*)\b/i);
  const district = districtMatch?.[1] || commaPlaceMatch?.[1] || null;

  if (/\b(?:why|explain|last answer|previous answer)\b/.test(lower) && namedTools.has("explain_result")) {
    return {tool:"explain_result",params:{}};
  }

  const invalidPower = /\b(?:-\s*\d+(?:\.\d+)?|0+(?:\.0+)?)\s*(?:mw|kva|kw)\b/i.test(lower) ||
    /\b\d+(?:\.\d+)?[eE][+-]?\d+\s*(?:mw|kva|kw)\b/i.test(lower);
  const powerMatch = lower.match(/(^|[^\w.])(-?[\d]+(?:\.[\d]+)?|\.[\d]+)\s*(mw|kva|kw)\b/i);
  let powerKw = null;
  if (powerMatch) {
    const amount = Number(powerMatch[2]);
    powerKw = powerMatch[3].toLowerCase() === "mw" ? amount * 1000 : amount;
    if (powerKw <= 0 || powerKw > 100000) return {tool:null,params:{}};
  }
  if (invalidPower) return {tool:null,params:{}};

  if (/\b(?:outage|blackouts?|at risk|risk of|safe.*electric|electricity supply|umuriro|amashanyarazi)\b/.test(lower) && namedTools.has("area_outage_risk")) {
    return {tool:"area_outage_risk",params:{place:toTitle(place || ""),district:district ? toTitle(district) : undefined}};
  }

  const activity = extractActivity(lower);
  if (/\b(?:where can i put|where can .* (?:go|be)|suggest|best place|where to locate)\b/.test(lower) && namedTools.has("suggest_places_for_activity")) {
    return {tool:"suggest_places_for_activity",params:{
      activity:activity || undefined,
      district:district ? toTitle(district) : undefined,
      max_results:5
    }};
  }

  if (/\bwhat (?:kind|kinds|can i build|can i open|fits)|\bwhich factories\b|\bwhat can i build\b/.test(lower) && namedTools.has("what_fits_at_place")) {
    return {tool:"what_fits_at_place",params:{
      place:toTitle(place || ""),
      district:district ? toTitle(district) : undefined,
      max_results:10
    }};
  }

  const findActivityIntent = /\bhow much (?:power|electricity)\b|\bwhich activit(?:y|ies)\b.*\b(?:use|uses|need|needs|draw|draws)\b/.test(lower);
  if (findActivityIntent && namedTools.has("find_activity")) {
    return {tool:"find_activity",params:{
      text:activity || undefined,
      power_kw:powerKw ?? undefined,
      max_results:5
    }};
  }

  if (powerKw !== null && namedTools.has("check_power_at_place")) {
    return {tool:"check_power_at_place",params:{
      place:toTitle(place || extractBarePowerPlace(lower) || ""),
      district:district ? toTitle(district) : undefined,
      power_kw:powerKw
    }};
  }
  if (namedTools.has("check_power_at_place") &&
      /\b(?:power|machine|kw|kva|mw)\b/.test(lower) &&
      (place || extractBarePowerPlace(lower))) {
    return {tool:"check_power_at_place",params:{
      place:toTitle(place || extractBarePowerPlace(lower)),
      district:district ? toTitle(district) : undefined
    }};
  }

  const hasPlacePreposition = new RegExp(`\\b${PLACE_PREPOSITION}\\b`, "i").test(lower);
  const activityIntent = /\b(?:open|start|allowed|permit|gufungura|nafungura|nashobora|ouvrir)\b/.test(lower);
  if (namedTools.has("check_activity_at_place") &&
      ((Boolean(place) && hasPlacePreposition && (Boolean(activity) || activityIntent)) || (activityIntent && activity))) {
    return {tool:"check_activity_at_place",params:{
      place:toTitle(place || ""),
      district:district ? toTitle(district) : undefined,
      activity:toTitle(activity || "")
    }};
  }

  return {tool:null,params:{}};
}

function extractPlace(lower) {
  const riskPlace = lower.match(/\b([a-z][a-z'-]*)\s+(?:(?:is\s+)?at risk|ifite(?: ikibazo)?)\b/i);
  if (riskPlace) return riskPlace[1];
  const placeNoise = new Set([
    "open","start","build","put","allowed","permit","make","do","have",
    "bakery","boulangerie","butchery","boutique","salon","hair","flour",
    "mill","storage","cold","workshop","welding","power","machine"
  ]);
  const pattern = new RegExp(
    `\\b(${PLACE_PREPOSITION})\\s+["“‘']?([a-z][a-z'-]*)(?=["”’']?(?=\\s|[,?!]|$))`,
    "gi"
  );
  for (const match of lower.matchAll(pattern)) {
    if (!placeNoise.has(match[2])) return match[2];
  }
  return null;
}

function extractBarePowerPlace(lower) {
  const match = lower.match(/\b(?:can|will)\s+([a-z][a-z'-]*)\s+(?:take|handle|support|have|use)\b/i);
  return match?.[1] || null;
}

function extractActivity(lower) {
  const known = [
    [/\bsalon\s+y(?:['’]\s*)?imisatsi\b/i,"hair salon"],
    [/\bhair salon\b|\bsalon\b/i,"hair salon"],
    [/\bboulangerie\b|\bbakery\b/i,"bakery"],
    [/\bflour mill\b/i,"flour mill"],
    [/\bcold storage\b|\bcold room\b/i,"cold storage"],
    [/\bwelding workshop\b/i,"welding workshop"],
    [/\bsmall data centre\b/i,"small data centre"],
    [/\bbutchery\b/i,"butchery"],
    [/\bboutique\b/i,"boutique"],
    [/\bflour\b/i,"flour"]
  ];
  for (const [pattern,value] of known) {
    if (pattern.test(lower)) return value;
  }
  const withoutPlace = lower.replace(new RegExp(`\\b${PLACE_PREPOSITION}\\s+[a-z][a-z'-]*`, "i"), "");
  const activityText = withoutPlace
    .replace(/\b(?:can|could|may|i|we|you|open|start|put|build|allowed|is|a|an|the|activity|activities|something|business|uses?|needs?|draws?|about|power|kw|mw|kva|gufungura|nafungura|nashobora|ouvrir|une|un|which)\b/gi," ")
    .replace(/\b\d+(?:\.\d+)?\b/g," ")
    .replace(/[?.,!'"“”‘’]/g," ")
    .replace(/\s+/g," ")
    .trim();
  return activityText.split(" ").slice(0,4).join(" ");
}

function toTitle(value) {
  return String(value).replace(/\b\w/g,(letter) => letter.toUpperCase());
}
