-- 10_ai_ask_system.sql
-- "Ask Your System" - AI reads only from approved views
-- Student: Mpole Qketzia (29027)
--
-- Requirement: AI reads only from views we create, never changes data, never invents information.
-- This script creates a helper view and documents the PL/SQL UTL_HTTP option.
-- The main demo is in notebooks/analysis_and_ai.ipynb (Python + optional Ollama).
-- The notebook reads CSV exports of these same approved views in data/ai_views/.

-- Approved AI views (created in 08_views_answers.sql):
--   vw_ai_region_summary, vw_ai_equity_gaps, vw_ai_load_quality, vw_ai_alerts

CREATE OR REPLACE VIEW vw_ai_prediction_summary AS
SELECT scope_level, scope_id, period_label, method_name, predicted_value, actual_value, notes
FROM predictions;

-- Optional PL/SQL UTL_HTTP example (requires ACL for local Ollama at 127.0.0.1:11434)
-- BEGIN
--   DBMS_NETWORK_ACL_ADMIN.APPEND_HOST_ACE(
--     host => '127.0.0.1', lower_port => 11434, upper_port => 11434,
--     ace => xs$ace_type(privilege_list => xs$name_list('connect'), principal_name => 'YOUR_USER', principal_type => xs_acl.ptype_db));
-- END;
-- /

CREATE OR REPLACE PACKAGE pkg_ai_ask AS
  -- Returns a text prompt context built ONLY from approved views.
  FUNCTION build_context(p_question VARCHAR2) RETURN CLOB;
END pkg_ai_ask;
/

CREATE OR REPLACE PACKAGE BODY pkg_ai_ask AS
  FUNCTION build_context(p_question VARCHAR2) RETURN CLOB IS
    v_ctx CLOB := '';
    PROCEDURE add_line(p_line VARCHAR2) IS BEGIN v_ctx := v_ctx || p_line || CHR(10); END;
  BEGIN
    add_line('You are an assistant for the Household Service-Access Equity Monitor.');
    add_line('Answer ONLY using the data below. If data is missing, say so. Do not invent values. Do not modify data.');
    add_line('Question: ' || p_question);
    add_line('--- vw_ai_region_summary (top 10 by score) ---');
    FOR r IN (SELECT * FROM (SELECT state_name,zone_name,avg_access_score,pct_improved_water,pct_improved_sanitation,pct_electricity,pct_clean_cooking FROM vw_ai_region_summary ORDER BY avg_access_score DESC) WHERE ROWNUM<=10) LOOP
      add_line(r.state_name||'|'||r.zone_name||'|score='||r.avg_access_score||'|water='||r.pct_improved_water||'|san='||r.pct_improved_sanitation||'|elec='||r.pct_electricity||'|cook='||r.pct_clean_cooking);
    END LOOP;
    add_line('--- vw_ai_load_quality ---');
    FOR r IN (SELECT batch_id,status,total_rows,loaded_rows,rejected_rows,rejection_pct FROM vw_ai_load_quality WHERE ROWNUM<=5) LOOP
      add_line('batch='||r.batch_id||'|status='||r.status||'|total='||r.total_rows||'|loaded='||r.loaded_rows||'|rejected='||r.rejected_rows||'|rej_pct='||r.rejection_pct);
    END LOOP;
    RETURN v_ctx;
  END build_context;
END pkg_ai_ask;
/
