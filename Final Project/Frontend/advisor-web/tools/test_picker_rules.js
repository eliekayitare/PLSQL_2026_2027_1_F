import assert from "node:assert/strict";
import fs from "node:fs/promises";
import {pick} from "../server/picker/rules.js";
import {normalizePlaceParams,normalizePlaceValue} from "../server/picker/normalize.js";

const tools = JSON.parse(await fs.readFile(new URL("../mock/tools.json",import.meta.url),"utf8"));
const cases = [
  ["Nafungura salon y' imisatsi i Remera?","check_activity_at_place",{place:"Remera",activity:"hair salon"}],
  ["mu Gatsibo nashobora gufungura boutique?","check_activity_at_place",{place:"Gatsibo",activity:"boutique"}],
  ["Puis-je ouvrir une boulangerie a Huye ?","check_activity_at_place",{place:"Huye",activity:"bakery"}],
  ["Can Gikondo take a 1.5 MW machine?","check_power_at_place",{place:"Gikondo",power_kw:1500}],
  ["Can Kimironko handle 800 kVA?","check_power_at_place",{place:"Kimironko",power_kw:800}],
  ["Is Kimironko at risk of blackouts?","area_outage_risk",{place:"Kimironko"}],
  ["Ese Remera ifite ikibazo cy'amashanyarazi?","area_outage_risk",{place:"Remera"}],
  ["What can I open in Nyamirambo?","what_fits_at_place",{place:"Nyamirambo"}],
  ["How much power does a hair salon use?","find_activity",{text:"hair salon"}],
  ["Which activity uses about 20 kW?","find_activity",{power_kw:20}],
  ["Can I open a bakery in Gikondo, Kigali?","check_activity_at_place",{place:"Gikondo",district:"Kigali",activity:"bakery"}],
  ["Why did you say no?","explain_result",{}],
  ["Can I open an activity in Remera?","check_activity_at_place",{place:"Remera"}],
  ["Can Gikondo take my machine?","check_power_at_place",{place:"Gikondo"}],
  ["Can I open a bakery in Remera or Huye?","none",{}],
  ["drop table activity","none",{}],
  ["hello","none",{}]
];

for (const [question,expectedTool,expectedParams] of cases) {
  const actual = pick(question,tools);
  assert.equal(actual.tool || "none",expectedTool,question);
  for (const [key,value] of Object.entries(expectedParams)) {
    const actualValue = actual.params[key];
    assert.equal(
      typeof actualValue === "string" && typeof value === "string"
        ? actualValue.toLowerCase()
        : actualValue,
      typeof value === "string" ? value.toLowerCase() : value,
      `${question}: ${key}`
    );
  }
}
console.log(`PASS | ${cases.length} basic-reader intent and parameter cases`);

for (const [input,expected] of [
  ["i Remera","Remera"],
  ["mu Gatsibo","Gatsibo"],
  ["ku Kimironko","Kimironko"],
  ["at, Remera?","Remera"],
  ["au Huye","Huye"],
  ["dans Remera.","Remera"],
  ["‘in’ Remera;","Remera"]
]) {
  assert.equal(normalizePlaceValue(input),expected,input);
}
assert.deepEqual(normalizePlaceParams({place:"i Remera",district:"mu Gatsibo"}),{
  place:"Remera",district:"Gatsibo"
});
console.log("PASS | place normalizer strips English, Kinyarwanda, and French prefixes");
