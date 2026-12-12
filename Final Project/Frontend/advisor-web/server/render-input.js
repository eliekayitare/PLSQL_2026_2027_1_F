export function parsePastedJson(text) {
  return parsePastedJsonWithDetails(text).json;
}

export function parsePastedJsonWithDetails(text) {
  if (typeof text !== "string") {
    throw new Error("Paste a database result containing a JSON object.");
  }
  const normalized = normalizePastedText(text);
  const input = unwrapGridValue(normalized);
  let exactValue;
  let exactParseSucceeded = false;
  try {
    exactValue = JSON.parse(input);
    exactParseSucceeded = true;
  } catch {}
  if (exactParseSucceeded) {
    if (!isRecord(exactValue)) throw new Error("The pasted result must be a JSON object.");
    return {json:exactValue,notice:null};
  }

  const candidate = scanFirstObject(input,0);
  if (!candidate) {
    throw new Error("I couldn't find a JSON object in what you pasted. Copy the whole line from Script Output (click inside the output and press Ctrl+A, then Ctrl+C).");
  }
  if (!candidate.balanced) {
    throw new Error(`The pasted result looks cut off at character ${text.length}. Copy the whole line from Script Output (click inside the output and press Ctrl+A, then Ctrl+C).`);
  }

  const parsed = parseCandidate(candidate.text);
  if (!parsed.ok) throw formatParseFailure(candidate.text,parsed.error);
  if (!isRecord(parsed.value)) {
    throw new Error("The pasted result must be a JSON object.");
  }
  const hasMoreObjects = containsAnotherJsonObject(input,candidate.end);
  return {
    json:parsed.value,
    notice:hasMoreObjects ? "Several JSON objects were pasted; the first one was used." : null
  };
}

function normalizePastedText(text) {
  return text
    .replaceAll("\uFEFF","")
    .replaceAll("\u200B","")
    .replaceAll("\u200C","")
    .replaceAll("\u200D","")
    .replaceAll("\u2060","")
    .replaceAll("\u00A0"," ")
    .replaceAll("\u201C","\"")
    .replaceAll("\u201D","\"")
    .replaceAll("\u2018","'")
    .replaceAll("\u2019","'")
    .replaceAll("\r\n","\n")
    .replaceAll("\r","\n");
}

function unwrapGridValue(text) {
  const trimmed = text.trim();
  if (trimmed.length < 4 || trimmed[0] !== "\"" || trimmed[1] !== "{" ||
      trimmed[trimmed.length - 2] !== "}" || trimmed[trimmed.length - 1] !== "\"") {
    return text;
  }
  const inner = trimmed.slice(1,-1);
  return inner.includes("\"\"") ? inner.replaceAll("\"\"","\"") : text;
}

function scanFirstObject(text,fromIndex) {
  let start = -1;
  let depth = 0;
  let inString = false;
  let escaped = false;
  for (let index = fromIndex; index < text.length; index++) {
    const character = text[index];
    if (start < 0) {
      if (character === "{") {
        start = index;
        depth = 1;
      }
      continue;
    }
    if (inString) {
      if (escaped) escaped = false;
      else if (character === "\\") escaped = true;
      else if (character === "\"") inString = false;
      continue;
    }
    if (character === "\"") inString = true;
    else if (character === "{") depth++;
    else if (character === "}") {
      depth--;
      if (depth === 0) {
        return {start,end:index + 1,text:text.slice(start,index + 1),balanced:true};
      }
    }
  }
  return start < 0
    ? null
    : {start,end:text.length,text:text.slice(start),balanced:false};
}

function parseCandidate(candidate) {
  let lastError;
  try {
    return {ok:true,value:JSON.parse(candidate)};
  } catch (error) {
    lastError = error;
  }
  for (const replacement of [" ",""]) {
    const repaired = replaceRawWhitespaceInStrings(candidate,replacement);
    if (repaired === candidate) continue;
    try {
      return {ok:true,value:JSON.parse(repaired)};
    } catch (error) {
      lastError = error;
    }
  }
  const joined = joinWrappedWords(candidate);
  if (joined !== candidate) {
    try {
      return {ok:true,value:JSON.parse(joined)};
    } catch (error) {
      lastError = error;
    }
  }
  return {ok:false,error:lastError};
}

function replaceRawWhitespaceInStrings(text,replacement) {
  let output = "";
  let inString = false;
  let escaped = false;
  for (const character of text) {
    if (inString && (character === "\n" || character === "\t")) {
      if (escaped) {
        output = output.slice(0,-1);
        escaped = false;
      }
      output += replacement;
      continue;
    }
    output += character;
    if (!inString) {
      if (character === "\"") inString = true;
    } else if (escaped) {
      escaped = false;
    } else if (character === "\\") {
      escaped = true;
    } else if (character === "\"") {
      inString = false;
    }
  }
  return output;
}

function joinWrappedWords(text) {
  let output = "";
  for (let index = 0; index < text.length; index++) {
    const character = text[index];
    if (character === "\n" && isWordCharacter(codePointBefore(text,index)) &&
        isWordCharacter(codePointAt(text,index + 1))) {
      continue;
    }
    output += character;
  }
  return output;
}

function isWordCharacter(character) {
  return Boolean(character && /[\p{L}\p{N}]/u.test(character));
}

function codePointAt(text,index) {
  if (index >= text.length) return "";
  return String.fromCodePoint(text.codePointAt(index));
}

function codePointBefore(text,index) {
  if (index <= 0) return "";
  let start = index - 1;
  const last = text.charCodeAt(start);
  if (last >= 0xDC00 && last <= 0xDFFF && start > 0) start--;
  return text.slice(start,index);
}

function formatParseFailure(candidate,error) {
  const positionMatch = String(error?.message || "").match(/position\s+(\d+)/i);
  const position = positionMatch ? Number(positionMatch[1]) : candidate.length;
  const excerpt = candidate
    .slice(Math.max(0,position - 30),Math.min(candidate.length,position + 30))
    .replaceAll("\n","\\n")
    .replaceAll("\t","\\t");
  return new Error(`I found a JSON-like block of ${candidate.length} characters but it failed at character ${position}, near: ${excerpt}`);
}

function containsAnotherJsonObject(text,fromIndex) {
  let cursor = fromIndex;
  while (cursor < text.length) {
    const candidate = scanFirstObject(text,cursor);
    if (!candidate) return false;
    if (candidate.balanced && parseCandidate(candidate.text).ok) return true;
    cursor = candidate.end;
  }
  return false;
}

function isRecord(value) {
  return value !== null && typeof value === "object" && !Array.isArray(value);
}

export function compareJsonResults(actual, expected) {
  const differingKeys = [];
  compareValues(stripRequestIds(actual),stripRequestIds(expected),"",differingKeys);
  return differingKeys;
}

function stripRequestIds(value) {
  if (Array.isArray(value)) return value.map(stripRequestIds);
  if (!value || typeof value !== "object") return value;
  return Object.fromEntries(
    Object.entries(value)
      .filter(([key]) => key !== "request_id")
      .map(([key,child]) => [key,stripRequestIds(child)])
  );
}

function compareValues(actual,expected,path,differingKeys) {
  if (Object.is(actual,expected)) return;
  if (Array.isArray(actual) && Array.isArray(expected)) {
    const length = Math.max(actual.length,expected.length);
    for (let index = 0; index < length; index++) {
      compareValues(actual[index],expected[index],`${path}[${index}]`,differingKeys);
    }
    return;
  }
  if (isRecord(actual) && isRecord(expected)) {
    const keys = new Set([...Object.keys(actual),...Object.keys(expected)]);
    for (const key of keys) {
      compareValues(actual[key],expected[key],path ? `${path}.${key}` : key,differingKeys);
    }
    return;
  }
  differingKeys.push(path || "$");
}
