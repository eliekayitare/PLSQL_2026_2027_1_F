// =====================================================================
// Food Safe Watch - app.js  (runs in the browser)
// Sends each button to the server, and shows what the DATABASE answered.
// =====================================================================

// Value of an input box
function v(id) { return document.getElementById(id).value; }

// Make text safe to put in the page
function esc(s) {
  return String(s ?? '').replace(/[&<>"]/g, c => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;' }[c]));
}

// Talk to the server
async function post(url, body) {
  const r = await fetch(url, { method: 'POST', headers: { 'Content-Type': 'application/json' },
                               body: JSON.stringify(body || {}) });
  return r.json();
}

// Show the database answer in a black "console" box
function showResult(boxId, result) {
  const box = document.getElementById(boxId);
  let html = '';
  for (const line of result.lines || []) {
    const cls = line.startsWith('OK') ? 'ok' : line.trim().startsWith('ALERT') ? 'alert' : '';
    html += `<span class="${cls}">${esc(line)}</span>\n`;
  }
  if (!result.ok) html += `<span class="err">${esc(result.error)}</span>`;
  if (!html) html = '<span class="muted">(nothing printed)</span>';
  box.innerHTML = html;
  box.classList.remove('hidden');
}

// ---------------- Log in / log out ----------------
async function login(name) {
  const username = name || v('username');
  const r = await post('/api/login', { username });
  if (!r.ok) { showResult('loginOut', r); return; }
  document.getElementById('login').classList.add('hidden');
  document.getElementById('appArea').classList.remove('hidden');
  document.getElementById('whoBox').classList.remove('hidden');
  document.getElementById('whoText').textContent = `${r.username} · ${r.role}`;
  document.getElementById('loginOut').classList.add('hidden');
}

async function logout() {
  await post('/api/logout');
  location.reload();
}

// ---------------- One button = one PL/SQL action ----------------
async function act(name, params, boxId) {
  const box = document.getElementById(boxId);
  box.innerHTML = '<span class="muted">Asking the database...</span>';
  showResult(boxId, await post('/api/action/' + name, params));
}

// ---------------- One question = one view, shown as a table ----------------
async function showView(name, tableId, title) {
  const titleBox = document.getElementById(tableId + '_title');
  if (titleBox) titleBox.textContent = title || '';
  const holder = document.getElementById(tableId);
  holder.innerHTML = '<p class="hint">Loading...</p>';
  const r = await (await fetch('/api/view/' + name)).json();
  if (!r.ok) {
    holder.innerHTML = `<div class="console"><span class="err">${esc(r.error)}</span></div>`;
    return;
  }
  if (r.rows.length === 0) { holder.innerHTML = '<p class="hint">No rows.</p>'; return; }
  let html = '<table><tr>' + r.columns.map(c => `<th>${esc(c.replace(/_/g, ' '))}</th>`).join('') + '</tr>';
  for (const row of r.rows) {
    html += '<tr>' + r.columns.map(c => {
      const val = row[c];
      const cls = typeof val === 'number' ? 'num' : (c === 'WARNING' && val === 'Y') ? 'warnY' : '';
      return `<td class="${cls}">${esc(val)}</td>`;
    }).join('') + '</tr>';
  }
  holder.innerHTML = html + '</table>';
}

// ---------------- Ask the AI ----------------
function preset(btn) { document.getElementById('q_text').value = btn.textContent; ask(); }

async function ask() {
  const btn = document.getElementById('askBtn');
  const out = document.getElementById('q_answer');
  btn.disabled = true;
  out.className = 'answer';
  out.textContent = 'Thinking... (the local model can take up to a minute)';
  const r = await post('/api/ask', { question: v('q_text') });
  btn.disabled = false;
  if (r.ok) out.textContent = r.answer;
  else { out.className = 'answer err'; out.textContent = r.error; }
}

// ---------------- Tabs ----------------
document.querySelectorAll('#tabs button').forEach(b => b.addEventListener('click', () => {
  document.querySelectorAll('#tabs button').forEach(x => x.classList.toggle('on', x === b));
  document.querySelectorAll('.tab').forEach(t => t.classList.toggle('on', t.id === 'tab-' + b.dataset.tab));
}));

// Today's date as the default inspection date
const today = new Date();
document.getElementById('i_dt').value = [today.getFullYear(),
  String(today.getMonth() + 1).padStart(2, '0'), String(today.getDate()).padStart(2, '0')].join('-');
