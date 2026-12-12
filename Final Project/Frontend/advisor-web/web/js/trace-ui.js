export function createCopyBlock(text, documentObject = document, clipboard = navigator.clipboard) {
  const block = documentObject.createElement("div");
  block.className = "trace-copy-block";
  const button = documentObject.createElement("button");
  button.type = "button";
  button.className = "trace-copy-button";
  button.textContent = "Copy";
  button.title = "Copy";
  button.addEventListener("click", async () => {
    try {
      await copyText(text,documentObject,clipboard);
      button.textContent = "Copied";
    } catch {
      button.textContent = "Copy failed";
      button.title = "Could not copy this text.";
    }
    setTimeout(() => {
      button.textContent = "Copy";
      button.title = "Copy";
    },2000);
  });
  const pre = documentObject.createElement("pre");
  pre.textContent = text;
  block.append(button,pre);
  return block;
}

async function copyText(text,documentObject,clipboard) {
  if (clipboard && typeof clipboard.writeText === "function") {
    try {
      await clipboard.writeText(text);
      return;
    } catch {
      // Fall through to the local clipboard fallback.
    }
  }
  const textarea = documentObject.createElement("textarea");
  textarea.value = text;
  textarea.setAttribute("readonly","");
  textarea.setAttribute("aria-hidden","true");
  textarea.style.position = "fixed";
  textarea.style.left = "-10000px";
  textarea.style.top = "0";
  documentObject.body.append(textarea);
  textarea.select();
  let copied;
  try {
    copied = documentObject.execCommand("copy");
  } finally {
    textarea.remove();
  }
  if (!copied) throw new Error("Clipboard copy failed.");
}
