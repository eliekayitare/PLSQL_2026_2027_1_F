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

## Phase 4 live mode

Set `MODE=live`, Oracle credentials, and `PICKER=rules` in `.env`, then start the server:

```powershell
npm start
npm run make:schema
npm run test:live
```

Only `check_activity_at_place` is enabled in live mode. Other tools return E012 until their database functions exist.

## Phase 5 optional LLM picker

Set `PICKER=llm` and provide the API settings in `.env`:

```text
PICKER=llm
LLM_API_KEY=your-key
LLM_API_URL=https://api.openai.com/v1/chat/completions
LLM_MODEL=gpt-4o-mini
```

The server sends only the approved tool list and user text to the provider. It validates the returned tool name, parameters, types and required fields before any Oracle call. Malformed, unknown or extra-parameter output never reaches the database.

To return to the offline picker:

```text
PICKER=rules
```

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
```
