import assert from "node:assert/strict";
import {createCopyBlock} from "../web/js/trace-ui.js";

class FakeElement {
  constructor(tagName) {
    this.tagName = tagName;
    this.children = [];
    this.listeners = {};
    this.attributes = {};
    this.style = {};
    this.textContent = "";
    this.value = "";
  }
  append(...elements) {
    for (const element of elements) {
      element.parent = this;
      this.children.push(element);
    }
  }
  addEventListener(name,listener) {
    this.listeners[name] = listener;
  }
  setAttribute(name,value) {
    this.attributes[name] = value;
  }
  select() {
    this.selected = true;
  }
  remove() {
    if (this.parent) this.parent.children = this.parent.children.filter((child) => child !== this);
    this.removed = true;
  }
}

function makeDocument(execResult = true) {
  const documentObject = {
    body:new FakeElement("body"),
    copiedText:null,
    createElement(tagName) {
      return new FakeElement(tagName);
    },
    execCommand(command) {
      assert.equal(command,"copy");
      this.copiedText = this.body.children.at(-1)?.value;
      return execResult;
    }
  };
  return documentObject;
}

const originalSetTimeout = globalThis.setTimeout;
const timers = [];
globalThis.setTimeout = (callback,delay) => {
  timers.push({callback,delay});
  return timers.length;
};
try {
  const documentObject = makeDocument();
  let clipboardText = "";
  const block = createCopyBlock("database JSON",documentObject,{
    async writeText(text) {
      clipboardText = text;
    }
  });
  const copyButton = block.children[0];
  assert.equal(copyButton.textContent,"Copy");
  await copyButton.listeners.click();
  assert.equal(clipboardText,"database JSON");
  assert.equal(copyButton.textContent,"Copied");
  assert.equal(timers.at(-1).delay,2000);
  timers.at(-1).callback();
  assert.equal(copyButton.textContent,"Copy");
  console.log("PASS | trace copy button uses clipboard and resets after two seconds");

  const fallbackDocument = makeDocument();
  const fallbackBlock = createCopyBlock("translated words",fallbackDocument,{
    async writeText() {
      throw new Error("clipboard permission denied");
    }
  });
  await fallbackBlock.children[0].listeners.click();
  assert.equal(fallbackDocument.copiedText,"translated words");
  assert.equal(fallbackDocument.body.children.length,0);
  assert.equal(fallbackBlock.children[0].textContent,"Copied");
  console.log("PASS | trace copy button falls back to a hidden textarea");
} finally {
  globalThis.setTimeout = originalSetTimeout;
}
