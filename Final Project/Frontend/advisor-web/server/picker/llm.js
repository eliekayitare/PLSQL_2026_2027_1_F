export async function pick(text, tools) {
  const apiKey = process.env.LLM_API_KEY;
  if (!apiKey) throw new Error("LLM_API_KEY is not configured");

  const endpoint = process.env.LLM_API_URL || "https://api.openai.com/v1/chat/completions";
  const model = process.env.LLM_MODEL || "gpt-4o-mini";
  const toolSummary = tools.map((tool) => ({
    name:tool.name,
    enabled:tool.enabled,
    params:tool.params
  }));
  const response = await fetch(endpoint,{
    method:"POST",
    headers:{
      "Authorization":`Bearer ${apiKey}`,
      "Content-Type":"application/json"
    },
    body:JSON.stringify({
      model,
      temperature:0,
      messages:[
        {
          role:"system",
          content:"Return ONLY JSON {tool, params}. Choose one enabled tool from the provided list or null. Never invent tools or parameters. Convert power to kW. Use 1 MW = 1000 kW and use the smallest safe kVA-to-kW assumption only if the model can identify no power factor."
        },
        {
          role:"user",
          content:`Approved tools: ${JSON.stringify(toolSummary)}\nUser text: ${String(text).slice(0,500)}`
        }
      ]
    })
  });
  if (!response.ok) {
    const detail = await response.text();
    console.error("LLM picker request failed:", response.status, detail.slice(0,1000));
    throw new Error("LLM picker request failed");
  }
  const payload = await response.json();
  const content = payload?.choices?.[0]?.message?.content;
  if (typeof content !== "string") throw new Error("LLM returned no message");
  return parsePickerJson(content);
}

export function parsePickerJson(content) {
  let parsed;
  try {
    const start = content.indexOf("{");
    const end = content.lastIndexOf("}");
    if (start < 0 || end < start) return {tool:null,params:{}};
    parsed = JSON.parse(content.slice(start,end + 1));
  } catch {
    return {tool:null,params:{}};
  }
  if (!parsed || typeof parsed !== "object" || Array.isArray(parsed)) return {tool:null,params:{}};
  if (parsed.tool !== null && typeof parsed.tool !== "string") return {tool:null,params:{}};
  if (!parsed.params || typeof parsed.params !== "object" || Array.isArray(parsed.params)) return {tool:null,params:{}};
  return {tool:parsed.tool,params:parsed.params};
}
