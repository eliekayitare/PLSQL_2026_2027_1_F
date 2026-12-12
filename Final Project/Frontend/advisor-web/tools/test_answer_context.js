import assert from "node:assert/strict";
import fs from "node:fs/promises";
import {buildAnswerContextLine} from "../web/js/answer-context.js";

const answers = JSON.parse(await fs.readFile(new URL("../mock/answers/check_activity.json",import.meta.url),"utf8"));
const yes = answers.find((answer) => answer.verdict === "YES");
const no = answers.find((answer) => answer.verdict === "NO");
const conditional = answers.find((answer) => answer.verdict === "CONDITIONAL");

assert.equal(
  buildAnswerContextLine(yes),
  "Average urban home in Kimironko (Gasabo district)"
);
assert.equal(
  buildAnswerContextLine(no),
  "Bakery in Remera (Gasabo district)"
);
assert.equal(
  buildAnswerContextLine(conditional),
  "Cold storage in Kimironko (Gasabo district)"
);
console.log("PASS | verdict context line is built from YES, NO, and CONDITIONAL JSON");

assert.equal(buildAnswerContextLine({
  status:"OK",
  tool:"check_power_at_place",
  power_kw:1500,
  place:{sector:"Gikondo",district:"Kicukiro"}
}),"1500 kW at Gikondo (Kicukiro district)");
assert.equal(buildAnswerContextLine({
  status:"OK",
  tool:"area_outage_risk",
  place:{sector:"Remera",district:"Gasabo"}
}),"Outage risk in Remera (Gasabo district)");
assert.equal(buildAnswerContextLine({
  status:"OK",
  tool:"suggest_places_for_activity"
},{activity:"Cold storage",district:"Rubavu"}),"Cold storage near Rubavu district");
assert.equal(buildAnswerContextLine({
  status:"OK",
  tool:"check_activity_at_place"
}),"");
console.log("PASS | power, outage, list, and missing-field context lines");
