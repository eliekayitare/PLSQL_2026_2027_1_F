import assert from "node:assert/strict";
import {getErrorBadge,getErrorHint,getExplainRuleIds,getReasonRows} from "../web/js/answer-details.js";

const yes = {
  verdict:"YES",
  reasons:[{code:"ZONING_PERMITTED",effect:"ALLOWS",meaning:"The zone permits this activity."}]
};
const no = {
  verdict:"NO",
  reasons:[{code:"ZONING_PROHIBITED",effect:"BLOCKS",meaning:"This activity is not permitted here."}]
};
const conditional = {
  verdict:"CONDITIONAL",
  reasons:[{code:"STATION_OVER",effect:"CONDITION",meaning:"REG must confirm first."}]
};
assert.deepEqual(getReasonRows(yes),yes.reasons);
assert.deepEqual(getReasonRows(no),no.reasons);
assert.deepEqual(getReasonRows(conditional),conditional.reasons);
assert.deepEqual(getReasonRows({status:"ERROR",reasons:no.reasons}),[]);
console.log("PASS | YES, NO, and CONDITIONAL reason rows come only from JSON");

const error = {status:"ERROR",error_code:"E003",hint:"Choose a district."};
assert.equal(getErrorBadge(error),"ERROR: E003");
assert.equal(getErrorBadge({status:"OK",error_code:"E003"}),"");
assert.equal(getErrorHint(error),"Choose a district.");
console.log("PASS | error badge retains the JSON error code");

assert.deepEqual(getExplainRuleIds({
  tool:"explain_result",
  rules:[{rule_id:"BR001"},{id:"BR-02"}],
  rule_text:"Rule BR003 applies."
}),["BR001","BR-02","BR003"]);
assert.deepEqual(getExplainRuleIds({tool:"check_activity_at_place",rule_text:"BR001"}),[]);
console.log("PASS | explain_result shows rule IDs found in its JSON");
