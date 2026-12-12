import dotenv from "dotenv";
import path from "node:path";
import {fileURLToPath} from "node:url";
import {formatTryResult,runBatch} from "./try_common.js";

const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)),"..");
dotenv.config({path:path.join(root,".env")});

try {
  const summary = await runBatch();
  for (const result of summary.results) console.log(formatTryResult(result));
  console.log(`passed ${summary.passed} of ${summary.total}`);
  if (summary.passed !== summary.total) process.exitCode = 1;
} catch {
  console.error("The picker test could not be completed. Check the Groq setup and try again.");
  process.exitCode = 1;
}
