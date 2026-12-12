import assert from "node:assert/strict";
import {
  getWhitelistedToolCallArguments,
  getWhitelistedToolCallText,
  getWhitelistedToolRunScript
} from "../server/oracle.js";

const verdictCall = getWhitelistedToolCallText("check_activity_at_place",{
  place:"O'Connor",
  district:"Gasabo",
  activity:"Bakery",
  activity_id:"A108"
},"Can I open a bakery in O'Connor?");
assert.equal(
  verdictCall,
  "PKG_ADVISOR.check_activity_at_place(p_place => 'O''Connor', p_district => 'Gasabo', p_activity => 'Bakery', p_activity_id => 'A108', p_user_text => 'Can I open a bakery in O''Connor?')"
);

const powerCall = getWhitelistedToolCallText("check_power_at_place",{
  place:"Gikondo",
  power_kw:1500
},"Can Gikondo support a 1.5 MW machine?");
assert.equal(
  powerCall,
  "PKG_TOOLS.check_power_at_place(p_place => 'Gikondo', p_district => NULL, p_power_kw => 1500, p_user_text => 'Can Gikondo support a 1.5 MW machine?')"
);
assert.equal(getWhitelistedToolCallText("unknown_tool",{},""),null);
assert.equal(getWhitelistedToolRunScript("unknown_tool",{},""),null);

const question = "Can O'Connor; A&B host a bakery?";
const params = {
  place:"O'Connor; A&B",
  district:"Gasabo",
  activity:"Bakery",
  activity_id:"A'108"
};
const script = getWhitelistedToolRunScript("check_activity_at_place",params,question);
assert.ok(script.startsWith(
  "-- Run in SQL Developer as EKDEV. From another account run first: ALTER SESSION SET CURRENT_SCHEMA = EKDEV;\n" +
  "-- The result is the same as below except request_id, because each run is logged.\n"
));
assert.match(script,/^SET SERVEROUTPUT ON SIZE UNLIMITED$/m);
assert.match(script,/^SET DEFINE OFF$/m);
assert.match(script,/v_json := PKG_ADVISOR\.check_activity_at_place\(/);
assert.match(script,/DBMS_OUTPUT\.PUT_LINE\(pkg_render\.render\(v_json\)\);/);
assert.deepEqual(parseScriptArguments(script),getWhitelistedToolCallArguments(
  "check_activity_at_place",params,question
));
console.log("PASS | SQL Developer script round-trips the exact approved Oracle arguments, including apostrophes");

function parseScriptArguments(scriptText) {
  const call = scriptText.match(/v_json := [A-Z_]+\.[a-z_]+\(([\s\S]*?)\);/i);
  assert.ok(call,"script must contain the whitelisted function invocation");
  const tokens = [];
  let token = "";
  let inString = false;
  for (let index = 0; index < call[1].length; index++) {
    const character = call[1][index];
    if (character === "'") {
      token += character;
      if (inString && call[1][index + 1] === "'") {
        token += call[1][++index];
      } else {
        inString = !inString;
      }
    } else if (character === "," && !inString) {
      tokens.push(token.trim());
      token = "";
    } else {
      token += character;
    }
  }
  if (token.trim()) tokens.push(token.trim());
  return tokens.map((argument) => {
    const match = argument.match(/^([a-z_]+)\s*=>\s*(NULL|'(?:[^']|'')*'|-?\d+(?:\.\d+)?)$/i);
    assert.ok(match,`unexpected named parameter literal: ${argument}`);
    const literal = match[2];
    const value = literal === "NULL"
      ? null
      : literal.startsWith("'")
        ? literal.slice(1,-1).replace(/''/g,"'")
        : Number(literal);
    return [match[1],value];
  });
}
