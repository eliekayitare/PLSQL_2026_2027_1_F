const groqBaseUrl = "https://api.groq.com/openai/v1";
const output = {
  tool:"check_activity_at_place",
  params:{p_place:"i Remera",p_activity:"bakery"},
  confidence:"high",
  clarify:""
};
const jsonResponse = (body,status = 200,headers = {}) => new Response(JSON.stringify(body),{
  status,
  headers:{"Content-Type":"application/json",...headers}
});

globalThis.fetch = async (input,options = {}) => {
  const url = typeof input === "string" ? input : input.url;
  if (url === `${groqBaseUrl}/models`) {
    return jsonResponse({data:[{id:"openai/gpt-oss-20b"}]});
  }
  if (url !== `${groqBaseUrl}/chat/completions`) {
    throw new Error("Unexpected network request in mocked Groq server.");
  }

  const prompt = JSON.parse(options.body).messages[1].content;
  const scenario = prompt.match(/\[test:([a-z0-9-]+)\]/i)?.[1] || process.env.MOCK_GROQ_SCENARIO;
  const isFirstKey = options.headers?.Authorization === "Bearer route-test-key-1";
  if (scenario === "429-then-next" && isFirstKey) {
    return jsonResponse({error:{message:"rate limit"}},429,{"Retry-After":"0"});
  }
  if (scenario === "all-429") {
    return jsonResponse({error:{message:"rate limit"}},429,{"Retry-After":"0"});
  }
  if (scenario === "401") {
    return jsonResponse({error:{message:"unauthorized"}},401);
  }
  if (scenario === "bad-json") {
    return jsonResponse({choices:[{message:{content:"not JSON"}}]});
  }
  if (scenario === "none") {
    return jsonResponse({choices:[{message:{content:JSON.stringify({
      tool:"none",
      params:{},
      confidence:"low",
      clarify:"Ask about a place, activity, power, or outages."
    })}}]});
  }
  return jsonResponse({choices:[{message:{content:JSON.stringify(output)}}]});
};
