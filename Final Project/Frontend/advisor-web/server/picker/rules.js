export function pick(text, tools) {
  const lower = String(text || "").trim().toLowerCase();
  const namedTools = new Set(tools.map((tool) => tool.name));
  let place = null;
  let district = null;
  let activity = null;
  let powerKw = null;

  const placeMatch = lower.match(/\b(?:in|at|near)\s+([a-z][a-z\s'-]*?)(?:,?\s*([a-z]+)\s+district|\?|$)/i);
  if (placeMatch) {
    place = placeMatch[1].trim().replace(/\b(?:can i open|can i|is|where can i put|allowed|take)\b/g, "").trim();
    place = place.split(/\b(?:a|an|the)\b/i).at(-1)?.trim() || place;
    place = place.replace(/\s+(?:a|an|the)\s+.+$/, "").trim();
  }

  const districtMatch = lower.match(/(?:in|,)\s*([a-z]+)\s+district/i);
  if (districtMatch) district = districtMatch[1];

  const powerMatch = lower.match(/([\d]+(?:\.[\d]+)?|\.[\d]+)\s*(mw|kva|kw)\b/i);
  if (powerMatch) {
    const amount = Number(powerMatch[1]);
    powerKw = powerMatch[2].toLowerCase() === "mw" ? amount * 1000 :
      powerMatch[2].toLowerCase() === "kva" ? amount : amount;
  }

  if (/(\bwhy\b|\bexplain\b|\blast answer\b)/.test(lower)) {
    return namedTools.has("explain_result")
      ? {tool:"explain_result", params:{request_id:0}}
      : {tool:null, params:{}};
  }
  if (/(\brisk\b|\boutage|\bsafe.*electric|\belectricity supply\b)/.test(lower) && namedTools.has("area_outage_risk")) {
    place ??= extractSimplePlace(lower);
    if (!place) return {tool:"area_outage_risk", params:{place:""}};
    return {tool:"area_outage_risk", params:{place:dTitle(place), district:district ? dTitle(district) : undefined}};
  }
  if (/(\bwhere\b|\bwhere can\b|\bsuggest\b|\bbest place\b)/.test(lower) && namedTools.has("suggest_places_for_activity")) {
    activity = extractActivity(lower, ["where","can","i","put","a","an","the","suggest","locations","for","best","place","in","district"]);
    if (!activity) activity = lower;
    return {tool:"suggest_places_for_activity", params:{activity, district:district ? dTitle(district) : undefined, max_results:5}};
  }
  if (/(\bwhat (?:kind|kinds|can i build|fits)\b|\bwhich factories\b|\bwhat can i build\b)/.test(lower) && namedTools.has("what_fits_at_place")) {
    place ??= extractSimplePlace(lower);
    return {tool:"what_fits_at_place", params:{place:dTitle(place || ""), district:district ? dTitle(district) : undefined, max_results:10}};
  }
  if (/(\bhow much power\b|\bhow much electricity\b|\bwhich activities\b|\bhair salon\b)/.test(lower) && namedTools.has("find_activity")) {
    return {tool:"find_activity", params:{text:extractActivity(lower, ["how","much","power","does","electricity","a","an","the","need","which","activities","draw","about"]), power_kw:powerKw || undefined, max_results:5}};
  }
  if (powerKw !== null && namedTools.has("check_power_at_place")) {
    place ??= extractSimplePlace(lower);
    return {tool:"check_power_at_place", params:{place:dTitle(place || ""), district:district ? dTitle(district) : undefined, power_kw:powerKw}};
  }
  if (namedTools.has("check_activity_at_place")) {
    place ??= extractSimplePlace(lower);
    activity = extractActivity(lower, ["can","i","open","allowed","is","a","an","the","in","at","near","for","bakery","flour","mill","welding","workshop","cold","room","storage"]);
    if (place && activity) {
      if (!["bakery","flour mill","cold storage","welding workshop","hair salon"].some((x) => activity.includes(x))) {
        activity = preserveActivity(lower, place);
      }
      return {tool:"check_activity_at_place", params:{place:dTitle(place), district:district ? dTitle(district) : undefined, activity:dTitle(activity)}};
    }
  }
  return {tool:null, params:{}};
}

function dTitle(value) {
  return String(value).replace(/\b\w/g, (letter) => letter.toUpperCase());
}

function extractSimplePlace(lower) {
  const barePowerMatch = lower.match(/^(?:can|will)\s+([a-z][a-z'-]*)\s+(?:take|handle|support|have|be)/i);
  if (barePowerMatch) return barePowerMatch[1];
  const match = lower.match(/\b(?:in|at|near)\s+([a-z][a-z'-]*)/i);
  return match ? match[1] : null;
}

function extractActivity(lower, noiseWords) {
  const known = ["flour mill","cold storage","bakery","welding workshop","hair salon","small data centre","flour"];
  for (const phrase of known) if (lower.includes(phrase)) return phrase;
  let words = lower.replace(/[?.!,]/g, "").split(/\s+/).filter((word) => word && !noiseWords.includes(word));
  return words.slice(0, 4).join(" ").trim();
}

function preserveActivity(lower, place) {
  const inIndex = lower.indexOf(" in ");
  if (inIndex > 0) {
    const prefix = lower.slice(0, inIndex).replace(/^(?:can i open|is|can|i|a|an|the)\s+/g, "").trim();
    if (prefix) return prefix;
  }
  return lower.replace(place.toLowerCase(), "").replace(/^(?:can i open|is|allowed|a|an|the)\s+/g, "").trim();
}
