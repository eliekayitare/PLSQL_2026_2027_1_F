# Food Safe Watch - website (Option A)

A web screen over the PL/SQL. **The website checks no rule itself**: every button calls one
procedure that already exists in Oracle, and the database accepts or refuses it.

| Screen | Calls | Rules shown |
|---|---|---|
| Log in | `pkg_security.login` | 1 (inactive user refused) |
| Restaurants | `pkg_app.search_restaurants`, `pkg_app.view_restaurant` | 2 (everyone may view) |
| Inspections | `pkg_app.record_inspection`, `pkg_app.add_violation` | 2, 3, 4, 5, 6 |
| Alerts | `pkg_app.list_open_alerts`, `confirm_alert`, `close_alert` | 2, 8 |
| Admin | `pkg_app.add_user`, `set_user_active`, `change_limit`, `pkg_predict.run_predictions`, `AUDIT_HISTORY` | 1, 2, 9 |
| Questions | `v_q1_...` to `v_q5_prediction`, `v_violation_categories` | - |
| Ask the AI | `pkg_ask.ask`, connected as **AI_READER** (read-only) | AI cannot change data |

## Files
- `server.js` - the server: logs in to Oracle, runs one PL/SQL call per button, returns what it printed
  (`DBMS_OUTPUT`) or the Oracle error. Only the listed actions and views can be run.
- `public/index.html` - the page; `public/app.js` - sends each button to the server and shows the answer.
- Uses **node-oracledb in thin mode** (pure JavaScript, no Oracle client and no DLL).

## Run it
Needs: Node.js, the database built with scripts 00-09c, and Ollama running for the AI tab.

```
cd web
npm install        (once - downloads express and oracledb into node_modules)
npm start
```
Open **http://localhost:3000** and log in as `public1`, `inspector1`, `admin1` or `inspector2` (inactive).
