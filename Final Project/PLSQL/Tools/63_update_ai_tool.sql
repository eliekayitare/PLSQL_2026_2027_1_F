-- 63_update_ai_tool.sql
UPDATE ai_tool SET plsql_name='PKG_TOOLS.CHECK_POWER_AT_PLACE' WHERE tool_id=2;
UPDATE ai_tool SET plsql_name='PKG_TOOLS.SUGGEST_PLACES_FOR_ACTIVITY' WHERE tool_id=3;
UPDATE ai_tool SET plsql_name='PKG_TOOLS.AREA_OUTAGE_RISK' WHERE tool_id=4;
UPDATE ai_tool SET plsql_name='PKG_TOOLS.WHAT_FITS_AT_PLACE' WHERE tool_id=5;
UPDATE ai_tool SET plsql_name='PKG_TOOLS.FIND_ACTIVITY' WHERE tool_id=6;
UPDATE ai_tool SET plsql_name='PKG_TOOLS.EXPLAIN_RESULT' WHERE tool_id=7;

SELECT tool_id,tool_name,UPPER(plsql_name) plsql_name,result_kind,enabled
  FROM ai_tool
 ORDER BY tool_id;
