// =====================================================================
// Food Safe Watch - server.js  (the website, Option A)
//
// The website is only a SCREEN. It never checks a rule itself:
//   every button calls the PL/SQL that already exists in Oracle
//   (pkg_app, pkg_predict, the views, and pkg_ask as AI_READER).
//   If a rule says no, the DATABASE raises the error and the
//   website just shows it.
//
// Run:   npm install     (once)
//        npm start       then open http://localhost:3000
// =====================================================================

const express  = require('express');
const oracledb = require('oracledb');   // thin mode: pure JavaScript, no Oracle client / DLL needed
const crypto   = require('crypto');
const path     = require('path');

// ---------------------------------------------------------------------
// 1. Database connections (same users as in SQL Developer)
// ---------------------------------------------------------------------
const CONNECT_STRING = process.env.DB_CONNECT || 'localhost:1521/XEPDB1';

const APP_DB = {                        // the application schema
  user: 'foodsafe',
  password: process.env.FOODSAFE_PASSWORD || 'FoodSafe2026',
  connectString: CONNECT_STRING
};

const AI_DB = {                         // the read-only AI user (step 9)
  user: 'ai_reader',
  password: process.env.AI_READER_PASSWORD || 'AiReader2026',
  connectString: CONNECT_STRING
};

oracledb.outFormat     = oracledb.OUT_FORMAT_OBJECT;  // rows come back as { COLUMN: value }
oracledb.fetchAsString = [oracledb.CLOB];             // the AI answer is a CLOB -> plain text

// ---------------------------------------------------------------------
// 2. Who is logged in in which browser
//    The browser keeps a random token in a cookie; the server remembers
//    token -> username. The ROLE is never trusted from here: the database
//    looks it up again on every action (pkg_security.login).
// ---------------------------------------------------------------------
const sessions = new Map();

function currentUser(req) {
  const cookie = req.headers.cookie || '';
  const match  = cookie.match(/(?:^|;\s*)fsw_token=([a-f0-9]+)/);
  return match ? sessions.get(match[1]) : undefined;
}

// ---------------------------------------------------------------------
// 3. Helpers
// ---------------------------------------------------------------------

// Read everything the PL/SQL printed with DBMS_OUTPUT.PUT_LINE
async function readOutput(conn) {
  const lines = [];
  for (;;) {
    const r = await conn.execute(
      'BEGIN DBMS_OUTPUT.GET_LINE(:line, :status); END;',
      { line:   { dir: oracledb.BIND_OUT, type: oracledb.STRING, maxSize: 32767 },
        status: { dir: oracledb.BIND_OUT, type: oracledb.NUMBER } });
    if (r.outBinds.status !== 0) break;          // 1 = nothing more to read
    lines.push(r.outBinds.line || '');
  }
  return lines;
}

// Turn "ORA-20001: Rule 2: ...\nORA-06512: at ..." into "ORA-20001: Rule 2: ..."
function cleanError(err) {
  const first = String(err.message || err).split('\n')[0];
  return first.replace(/^Error:\s*/, '');
}

// Run one action AS the logged-in application user:
//   1. log in inside the database (rule 1 is checked there)
//   2. call the procedure (rule 2 and the other rules are checked there)
//   3. return what it printed, or the database error
async function runAction(username, plsql, binds = {}) {
  let conn;
  try {
    conn = await oracledb.getConnection(APP_DB);
    await conn.execute('BEGIN DBMS_OUTPUT.ENABLE(NULL); END;');
    await conn.execute(`BEGIN pkg_security.login(:who); ${plsql} END;`,
                       { who: username, ...binds });
    const lines = await readOutput(conn);
    return { ok: true, lines: lines.filter(l => !l.startsWith('Logged in as ')) };
  } catch (err) {
    const lines = conn ? await readOutput(conn).catch(() => []) : [];
    return { ok: false, error: cleanError(err),
             lines: lines.filter(l => !l.startsWith('Logged in as ')) };
  } finally {
    if (conn) await conn.close();   // closing without COMMIT undoes anything half-done
  }
}

// Dates are shown as the database has them (local time), e.g. 2022-04-01
function showDate(v) {
  if (!(v instanceof Date)) return v;
  const p = n => String(n).padStart(2, '0');
  const day  = `${v.getFullYear()}-${p(v.getMonth() + 1)}-${p(v.getDate())}`;
  const time = `${p(v.getHours())}:${p(v.getMinutes())}:${p(v.getSeconds())}`;
  return time === '00:00:00' ? day : `${day} ${time}`;
}

// Empty box -> NULL (the PL/SQL then gives its own "missing value" error)
function text(v)   { return (v === undefined || String(v).trim() === '') ? null : String(v).trim(); }
function number(v) {
  const t = text(v);
  if (t === null) return null;
  if (!/^-?\d+(\.\d+)?$/.test(t)) throw new Error(`"${t}" is not a number.`);
  return Number(t);
}

// ---------------------------------------------------------------------
// 4. The actions - one per button. Each one calls ONE PL/SQL procedure.
//    Only these can be run: the browser cannot send its own SQL.
// ---------------------------------------------------------------------
const ACTIONS = {
  help:        { plsql: 'pkg_app.help;',
                 binds: () => ({}) },
  search:      { plsql: 'pkg_app.search_restaurants(:name);',
                 binds: p => ({ name: text(p.name) }) },
  view:        { plsql: 'pkg_app.view_restaurant(:id);',
                 binds: p => ({ id: number(p.id) }) },
  record:      { plsql: "pkg_app.record_inspection(:rid, TO_DATE(:dt, 'YYYY-MM-DD'), :score);",
                 binds: p => ({ rid: number(p.rid), dt: text(p.dt), score: number(p.score) }) },
  violation:   { plsql: 'pkg_app.add_violation(:iid, :code);',
                 binds: p => ({ iid: number(p.iid), code: text(p.code) }) },
  alerts:      { plsql: 'pkg_app.list_open_alerts(:maxrows);',
                 binds: p => ({ maxrows: number(p.maxrows) || 15 }) },
  confirm:     { plsql: 'pkg_app.confirm_alert(:aid);',
                 binds: p => ({ aid: number(p.aid) }) },
  close:       { plsql: 'pkg_app.close_alert(:aid, :note);',
                 binds: p => ({ aid: number(p.aid), note: text(p.note) }) },
  addUser:     { plsql: 'pkg_app.add_user(:uname, :fullname, :role);',
                 binds: p => ({ uname: text(p.uname), fullname: text(p.fullname), role: text(p.role) }) },
  setActive:   { plsql: 'pkg_app.set_user_active(:uname, :active);',
                 binds: p => ({ uname: text(p.uname), active: text(p.active) }) },
  changeLimit: { plsql: 'pkg_app.change_limit(:lname, :lvalue);',
                 binds: p => ({ lname: text(p.lname), lvalue: number(p.lvalue) }) },
  predict:     { plsql: 'pkg_predict.run_predictions(:runner);',     // ADMIN only (checked inside)
                 binds: (p, user) => ({ runner: user }) }
};

// ---------------------------------------------------------------------
// 5. The answers to the 5 questions - read from the VIEWS (step 7, 8).
//    Before reading, the database checks the user is active and allowed
//    (pkg_security.require_role), exactly like the actions do.
// ---------------------------------------------------------------------
const ALL = 'PUBLIC,INSPECTOR,ADMIN';
const VIEWS = {
  q1:         { roles: ALL, sql: 'SELECT * FROM v_q1_grade_c_by_borough ORDER BY grade_c DESC' },
  q2:         { roles: ALL, sql: `SELECT rank_no, violation_code, times_cited, critical_flag, category, short_description
                                  FROM v_q2_top_violations ORDER BY rank_no FETCH FIRST 10 ROWS ONLY` },
  q3:         { roles: ALL, sql: 'SELECT * FROM v_q3_cuisine_scores ORDER BY avg_score DESC FETCH FIRST 10 ROWS ONLY' },
  q4alerts:   { roles: ALL, sql: 'SELECT * FROM v_q4_open_alerts ORDER BY alert_type, status' },
  q4reinsp:   { roles: ALL, sql: 'SELECT * FROM v_q4_open_reinspections ORDER BY status' },
  q5:         { roles: ALL, sql: 'SELECT * FROM v_q5_prediction ORDER BY borough_name' },
  categories: { roles: ALL, sql: 'SELECT * FROM v_violation_categories ORDER BY times_cited DESC' },
  limits:     { roles: ALL, sql: 'SELECT limit_name, limit_value FROM score_limits ORDER BY limit_name' },
  history:    { roles: 'ADMIN',                                   // rule 9: who / what / when
                sql: `SELECT changed_at, changed_by, table_name, record_id, action, old_values, new_values
                      FROM audit_history ORDER BY audit_id DESC FETCH FIRST 15 ROWS ONLY` }
};

// ---------------------------------------------------------------------
// 6. The web server
// ---------------------------------------------------------------------
const app = express();
app.use(express.json());
app.use(express.static(path.join(__dirname, 'public')));

// Log in: the database decides (unknown user / inactive user = rule 1)
app.post('/api/login', async (req, res) => {
  const username = text(req.body.username);
  let conn;
  try {
    conn = await oracledb.getConnection(APP_DB);
    const r = await conn.execute(
      'BEGIN pkg_security.login(:who); :role := pkg_security.current_role; END;',
      { who: username, role: { dir: oracledb.BIND_OUT, type: oracledb.STRING, maxSize: 40 } });
    const token = crypto.randomBytes(16).toString('hex');
    sessions.set(token, username.toLowerCase());
    res.setHeader('Set-Cookie', `fsw_token=${token}; HttpOnly; SameSite=Strict; Path=/`);
    res.json({ ok: true, username: username.toLowerCase(), role: r.outBinds.role });
  } catch (err) {
    res.json({ ok: false, error: cleanError(err) });
  } finally {
    if (conn) await conn.close();
  }
});

app.post('/api/logout', (req, res) => {
  const cookie = req.headers.cookie || '';
  const match  = cookie.match(/(?:^|;\s*)fsw_token=([a-f0-9]+)/);
  if (match) sessions.delete(match[1]);
  res.setHeader('Set-Cookie', 'fsw_token=; Max-Age=0; Path=/');
  res.json({ ok: true });
});

// One button = one action
app.post('/api/action/:name', async (req, res) => {
  const user   = currentUser(req);
  const action = ACTIONS[req.params.name];
  if (!user)   return res.json({ ok: false, error: 'Please log in first.' });
  if (!action) return res.json({ ok: false, error: 'Unknown action.' });
  let binds;
  try { binds = action.binds(req.body || {}, user); }
  catch (err) { return res.json({ ok: false, error: err.message }); }
  res.json(await runAction(user, action.plsql, binds));
});

// One question = one view
app.get('/api/view/:name', async (req, res) => {
  const user = currentUser(req);
  const view = VIEWS[req.params.name];
  if (!user) return res.json({ ok: false, error: 'Please log in first.' });
  if (!view) return res.json({ ok: false, error: 'Unknown view.' });
  let conn;
  try {
    conn = await oracledb.getConnection(APP_DB);
    await conn.execute('BEGIN pkg_security.login(:who); pkg_security.require_role(:roles, :what); END;',
                       { who: user, roles: view.roles, what: 'see this page' });
    const r = await conn.execute(view.sql);
    const rows = r.rows.map(row =>
      Object.fromEntries(Object.entries(row).map(([k, v]) => [k, showDate(v)])));
    res.json({ ok: true, columns: r.metaData.map(c => c.name), rows });
  } catch (err) {
    res.json({ ok: false, error: cleanError(err) });
  } finally {
    if (conn) await conn.close();
  }
});

// Ask the AI: connects as AI_READER (read-only), calls pkg_ask.ask
app.post('/api/ask', async (req, res) => {
  if (!currentUser(req)) return res.json({ ok: false, error: 'Please log in first.' });
  let conn;
  try {
    conn = await oracledb.getConnection(AI_DB);
    const r = await conn.execute('SELECT pkg_ask.ask(:q) AS answer FROM dual',
                                 { q: text(req.body.question) });
    res.json({ ok: true, answer: r.rows[0].ANSWER });
  } catch (err) {
    res.json({ ok: false, error: cleanError(err) });
  } finally {
    if (conn) await conn.close();
  }
});

const PORT = process.env.PORT || 3000;
app.listen(PORT, () => {
  console.log(`Food Safe Watch is running:  http://localhost:${PORT}`);
  console.log(`Database: ${CONNECT_STRING}   (press Ctrl+C to stop)`);
});
