import dotenv from "dotenv";
import path from "node:path";
import {fileURLToPath} from "node:url";
import {formatTryResult,runQuestion} from "./try_common.js";

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)),"..");
dotenv.config({path:path.join(root,".env")});
const question = process.argv.slice(2).join(" ").trim();

if (!question) {
  console.error('Usage: npm run try:question -- "your question"');
  process.exitCode = 2;
} else {
  try {
    const result = await runQuestion(question);
    console.log(formatTryResult(result));
  } catch {
    console.error("The picker test could not be completed. Check the Groq setup and try again.");
    process.exitCode = 1;
  }
}
