async function loadTools() {
  const response = await fetch("/api/tools");
  const tools = await response.json();
  const host = document.querySelector("#tools-list");
  for (const tool of tools) {
    const article = document.createElement("article");
    const heading = document.createElement("h2");
    heading.textContent = tool.name;
    const kind = document.createElement("p");
    kind.textContent = `${tool.kind}${tool.enabled ? "" : " - switched off"}`;
    const params = document.createElement("p");
    params.textContent = tool.params.map((param) => `${param.name} (${param.type}${param.required ? ", required" : ", optional"})`).join("; ");
    article.append(heading,kind,params);
    host.append(article);
  }
}
loadTools();
