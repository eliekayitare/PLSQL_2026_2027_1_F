const PLACE_PREPOSITIONS = new Set([
  "in","at","near","around",
  "i","mu","ku","muri",
  "a","à","au","aux","dans","en"
]);
const LEADING_PUNCTUATION = /^[\s,.;:!?'"“”‘’()[\]{}\-–—]+/u;
const TRAILING_PUNCTUATION = /[\s,.;:!?'"“”‘’()[\]{}\-–—]+$/u;
const AFTER_PREPOSITION_PUNCTUATION = /^[\s,.;:!?'"“”‘’()[\]{}\-–—]+/u;
const PREPOSITION_PREFIX = /^(in|at|near|around|muri|mu|ku|i|à|a|au|aux|dans|en)(?=$|[\s,.;:!?'"“”‘’()[\]{}\-–—])/iu;

export function normalizePlaceValue(value) {
  if (typeof value !== "string") return value;
  let normalized = value.replace(/\s+/gu," ").trim().replace(LEADING_PUNCTUATION,"");
  while (normalized) {
    const prefix = normalized.match(PREPOSITION_PREFIX);
    if (!prefix || !PLACE_PREPOSITIONS.has(prefix[0].toLowerCase())) break;
    normalized = normalized.slice(prefix[0].length).replace(AFTER_PREPOSITION_PUNCTUATION,"");
  }
  return normalized.replace(/\s+/gu," ").trim().replace(TRAILING_PUNCTUATION,"").trim();
}

export function normalizePlaceParams(params = {}) {
  const normalized = {...params};
  for (const field of ["place","district"]) {
    if (typeof normalized[field] === "string") {
      normalized[field] = normalizePlaceValue(normalized[field]);
    }
  }
  return normalized;
}
