# 6. AI-powered database assistant

Code: `app/ai_assistant.py` (logic) and the "AI assistant" page in `app/app.py`. It is available to every role.

## 6.1 How an answer is produced

1. The user asks a question in ordinary language.
2. **With `ANTHROPIC_API_KEY` set:** Claude receives the list of approved views, their columns (read live from
   `ALL_TAB_COLUMNS` as SOKO_AI) and strict rules. It may call one tool, `run_sql`. Every SQL statement it
   writes passes through `validate_sql()` and is run on the **SOKO_AI** connection. The results go back to the
   model, which answers from them and names the views it used.
   **Without a key:** a deterministic keyword router maps the question to fixed queries on the same views,
   through the same guard. Questions it cannot map get the reply "The SokoTrust database does not contain
   information to answer that question."
3. The page shows the answer, the result tables, and the exact SQL executed (**source information**).

## 6.2 Security (defence in depth)

| Layer | Control |
|---|---|
| Oracle account | `SOKO_AI` has CREATE SESSION + SELECT on `AI_*` views only (`40_security_grants.sql`). No table, no package, no DML |
| Approved views | 15 `AI_*` views. They contain no customer identities, no password hashes, no audit details. Simulation parameters are hidden |
| SQL guard | One statement only; must start with SELECT/WITH; DML, DDL, PL/SQL, `DBMS_`/`UTL_`, `FOR UPDATE` and DB links are blocked; every FROM/JOIN source must be an approved view or a CTE; results are capped at 200 rows |
| Prompt | Answer only from tool results, never invent data, say when the data is missing, name the sources, mention that imported licences and complaint handling are simulated |

## 6.3 Evidence

* `tests/30_ai_readonly_test.sql`, run **as SOKO_AI**: approved views can be read (AI01–02); raw tables are
  refused with ORA-00942 (AI03–04); INSERT/UPDATE/DELETE, EXECUTE and CREATE are refused (AI05–09).
* `app/tests/test_ai_guard.py`: 21 unit tests for the guard and the routing.
  **Executed while building the project: 21 passed** (`python -m pytest app/tests`).
* The AI page has a button that tries `DELETE FROM sokotrust.ai_violations` and shows Oracle's refusal.

## 6.4 The four demonstration questions

| # | Question | Expected behaviour |
|---|---|---|
| 1 | "How many sellers are suspended and how many complaints are unanswered?" | Reads `AI_KPIS` |
| 2 | "Which sellers break the rules most often, and which rules?" | Reads `AI_TOP_VIOLATORS` |
| 3 | "How many complaints are expected next month?" | Reads `AI_COMPLAINT_FORECAST`: both methods, MAE, best method |
| 4 | "What is the weather in Kigali tomorrow?" | Says that the database does not contain this information |
