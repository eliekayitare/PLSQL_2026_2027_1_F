# Outage Prevention Advisor - Phase 1

Phase 1 serves the static Ask and Tools & help pages, a mock rules-based tool picker, mock tool responses, templates, and the server API.

## Run

```powershell
cd "Z:\AAYEWA\LEAD\SEM4\PLSQL\SubmissionsRepo\PLSQL_2026_2027_1_F\Final Project\Frontend\advisor-web"
Copy-Item .env.example .env
npm install
npm start
```

Open http://127.0.0.1:3000/.

## Phase 2

Open http://127.0.0.1:3000/contribute.html to submit mock guest contributions. Tables and fields are read from `mock/schema.json`.

## Phase 3

Open http://127.0.0.1:3000/admin.html. Set `ADMIN_PASSPHRASE` in `.env`, then sign in with that passphrase. Guest access to admin APIs is denied.

## Live mode

Set `MODE=live`, `PICKER=rules`, and the two Oracle accounts in `.env`.
The server uses the guest pool for Ask and contribution routes and the admin pool only for admin routes.

Start for manual live testing:

```powershell
npm start
```

Run the fixed live checklist only after the database is available:

```powershell
$env:MODE="live"
npm run test:live
```

Do not run the live checklist against Oracle unless that testing is explicitly intended.

Live routes call package functions such as:
`PKG_ADVISOR.check_activity_at_place`, `PKG_TOOLS.*`, `PKG_CONTRIB.*`,
`PKG_ADMIN.*`, `PKG_RENDER.render`, and `PKG_SESSION.*`.

## Groq LLM picker

Set `PICKER=llm` and configure one or more Groq keys in `.env`:

```text
PICKER=llm
GROQ_MODEL=
GROQ_FALLBACK_MODEL=
GROQ_API_KEYS=key1,key2,key3
GROQ_KEY_1=
GROQ_KEY_2=
GROQ_KEY_3=
```

`GROQ_MODEL` is optional. At startup the application checks Groq's model list and selects a preferred chat model; if that list is unavailable, it uses `llama-3.3-70b-versatile`. A configured `GROQ_MODEL` overrides automatic selection. If every key is rate limited for the selected model, the optional `GROQ_FALLBACK_MODEL` is tried; otherwise `llama-3.1-8b-instant` is used when available. Put keys in `GROQ_API_KEYS`, `GROQ_KEY_1` through `GROQ_KEY_10`, or both. Duplicates and blank values are ignored; legacy `LLM_API_KEY` is also accepted as a Groq key.

Keys rotate only when necessary: a usable first key is preferred, 429 keys cool down, and rejected keys are excluded until restart. The server reports key labels and counts only; it never exposes key values. Admins can view key status and run a test from the Admin page. The only model input is the question and the seven approved tool names, parameter names, and short meanings. The server validates returned tools and parameters before an Oracle call. Failed LLM requests fall back to the rules picker with a short explanation. `PICKER=gemini` is retained as an alias for `PICKER=llm`.

Ask answers show a short case-context line from structured answer data without changing the database-rendered heading. Expand **How this answer was made** to see the question, picker interpretation, approved database call, raw returned JSON, and rendered text. The visible call literals are for display only; live database calls use bind variables. Mock mode uses representative JSON and fixed local templates.

Verdict cards list the reason codes, effects, and meaning returned in the answer JSON; explain-result cards show any returned `BR..` rule IDs. Error cards retain their error code and hint.

The trace's database-function block is a SQL Developer script (Run Script with F5) generated from the same approved parameter map as the live bind call. Trace blocks have Copy buttons. Below the trace, paste JSON or SQL Developer output to translate it with fixed templates; `/api/render` does not save pasted content and limits the JSON text to 200 KB.

To return to the offline picker:

```text
PICKER=rules
```

## Picker-only live tests

`npm run try` reads `tools/tricky_questions.json` and runs only the picker. It uses the real Groq keys from `.env` when configured, but never starts the server or calls Oracle. Each case prints its tool, parameters, picker/provider, model, key label, and pass result; key values and raw provider errors are not printed.

Try one question with:

```powershell
npm run try:question -- "Nafungura salon y' imisatsi i Remera?"
```

The regular `npm test` suite starts an isolated server, confirms mock mode, and uses mocked Groq HTTP responses. It does not call Groq or Oracle. `npm run try` and `npm run try:question` are the deliberate live-provider exceptions.

## Manual test list

1. Open http://127.0.0.1:3000/ and ask: `Can I open a bakery in Remera?`
2. Ask the flour-mill Gisenyi question and confirm the district override.
3. Ask with `1.5 MW` and confirm the power is 1500 kW.
4. Ask for a cold-storage location and click a candidate.
5. Ask for outage risk and open power details.
6. Ask `What is the weather?` and confirm friendly E001.
7. Submit `Test error E008` and confirm the friendly hint.
8. Open the Contribute page and submit a correction.
9. Confirm it is `GUEST_UNVERIFIED`.
10. Open the Admin page and test a wrong passphrase.
11. Sign in, approve one item and reject another.
12. Edit allowed data and filter history.
13. With `MODE=mock`, confirm `/api/health` returns `oracle:"mock"`.
14. With Oracle credentials configured, confirm `/api/health` reports `oracle:"up"` and a live activity answer.

Run the automated test sets:

```powershell
npm test
npm run test:phase2
npm run test:phase3
npm run test:live
npm run test:phase5
npm run test:groq
npm run test:llm-route
npm run test:context
npm run test:trace
npm run test:trace-ui
npm run test:answer-details
npm run test:render
```

## Route to Oracle function

- GET /api/health: guest connection, set EKDEV, BEGIN pkg_session.whoami
- POST /api/ask: pkg_session.start_guest then PKG_ADVISOR or PKG_TOOLS, then PKG_RENDER.render
- POST /api/render: pkg_session.start_guest then PKG_RENDER.render for pasted JSON; pasted content is not stored
- GET /api/contributable: pkg_contrib.list_tables
- POST /api/contribute: pkg_contrib.submit
- GET /api/contributions/me: pkg_contrib.list_mine
- Admin login/logout/session: server passphrase and server-side session only
- GET /api/admin/pending: pkg_admin.list_pending
- POST /api/admin/approve/:id: pkg_admin.approve
- POST /api/admin/reject/:id: pkg_admin.reject
- POST /api/admin/edit: pkg_admin.edit
- POST /api/admin/add_row: pkg_admin.add_row
- GET /api/admin/history: pkg_admin.history
- GET /api/admin/overview: pkg_admin.overview

In live mode every guest route uses the OUTAGE_GUEST pool. Every admin route uses the OUTAGE_ADMIN pool
and calls pkg_session.login_admin with the server-side admin name.

## Final mock-status summary

Mock mode was tested across Ask, contribution, admin, overview, add-row and LLM parser suites.
Browser checks covered the Ask, contribution, admin and help pages. Live Oracle was not executed.

Known gaps:
- Live Oracle credentials and real package behavior remain to be tested by the database owner.
- Browser add-row controls are not yet exposed on the admin page; the POST route exists.
- Contribution payload and list_mine live payload shapes depend on the package response exactly matching the contract.
- LLM mode remains optional and off by default.
