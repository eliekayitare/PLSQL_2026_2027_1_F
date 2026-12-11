let DATA = null;

async function loadData() {
  const res = await fetch('data.json');
  if (!res.ok) throw new Error('Could not load data.json');
  DATA = await res.json();
}

function fmt(n, d=2) { return n === null || n === undefined ? '-' : Number(n).toFixed(d); }

function renderKPIs() {
  const m = DATA.meta;
  const avgScore = (DATA.q4.reduce((s,r)=>s+r.avg_score,0) / DATA.q4.length).toFixed(2);
  const kpis = [
    {value: m.total_rows.toLocaleString(), label: 'Raw household records'},
    {value: m.scored_rows.toLocaleString(), label: 'Scored households'},
    {value: avgScore + '%', label: 'Average access score'},
    {value: m.rejected_rows.toLocaleString(), label: 'Rejected during cleaning'}
  ];
  document.getElementById('kpi-grid').innerHTML = kpis.map(k => `
    <div class="kpi"><div class="value">${k.value}</div><div class="label">${k.label}</div></div>
  `).join('');
  document.getElementById('snap-total').textContent = m.total_rows.toLocaleString();
  document.getElementById('snap-clean').textContent = m.clean_rows.toLocaleString();
  document.getElementById('snap-scored').textContent = m.scored_rows.toLocaleString();
  document.getElementById('snap-rejected').textContent = m.rejected_rows.toLocaleString();
}

function renderQuality() {
  const m = DATA.meta;
  const rows = [
    ['Dataset', m.dataset],
    ['Total raw rows', m.total_rows.toLocaleString()],
    ['Clean rows', m.clean_rows.toLocaleString()],
    ['Scored rows', m.scored_rows.toLocaleString()],
    ['Rejected rows', m.rejected_rows.toLocaleString()],
    ['Rejection rate', ((m.rejected_rows/m.total_rows)*100).toFixed(2) + '%']
  ];
  document.querySelector('#quality-table tbody').innerHTML = rows.map(r => `<tr><td>${r[0]}</td><td><strong>${r[1]}</strong></td></tr>`).join('');
  const rej = DATA.rejection_reasons || [];
  document.getElementById('rejection-list').innerHTML = rej.length
    ? '<div style="margin-top:10px;font-weight:600;color:#334155">Top rejection reasons</div>' + rej.map(r => `<div>${r.count} × ${r.reason}</div>`).join('')
    : '<div>No rejection reasons recorded in demo summary.</div>';
}

function renderRankTable() {
  const tbody = document.querySelector('#ranking-table tbody');
  tbody.innerHTML = DATA.q4.map(r => `
    <tr>
      <td>${r.rank}</td><td>${r.state}</td><td>${r.households.toLocaleString()}</td>
      <td><strong>${fmt(r.avg_score)}</strong></td><td>${fmt(r.pct_water)}</td><td>${fmt(r.pct_san)}</td>
      <td>${fmt(r.pct_elec)}</td><td>${fmt(r.pct_cook)}</td>
    </tr>`).join('');
}

function makeCharts() {
  const top10 = DATA.q4.slice(0,10);
  const bottom10 = [...DATA.q4].slice(-10).reverse();
  const rankLabels = [...bottom10.map(r=>r.state), ...top10.map(r=>r.state)];
  const rankValues = [...bottom10.map(r=>r.avg_score), ...top10.map(r=>r.avg_score)];
  const rankColors = [...bottom10.map(()=> '#ef8a62'), ...top10.map(()=> '#0b6e69')];
  new Chart(document.getElementById('rankChart'), {
    type:'bar',
    data:{labels:rankLabels, datasets:[{label:'Avg access score (%)', data:rankValues, backgroundColor:rankColors, borderRadius:6}]},
    options:{indexAxis:'y', responsive:true, plugins:{legend:{display:false}}, scales:{x:{beginAtZero:true,max:100}}}
  });

  const areas = ['URBAN','RURAL'];
  const colors = {URBAN:'#0b6e69', RURAL:'#e67e22'};
  const gapDatasets = areas.map(area => ({
    label: area,
    data: [1,2,3,4,5].map(q => {
      const row = DATA.gaps.find(g=>g.area===area && g.quintile===q);
      return row ? row.avg_score : null;
    }),
    borderColor: colors[area], backgroundColor: colors[area], tension:.3
  }));
  new Chart(document.getElementById('gapChart'), {
    type:'line',
    data:{labels:['Q1 Poorest','Q2','Q3','Q4','Q5 Richest'], datasets:gapDatasets},
    options:{responsive:true, scales:{y:{beginAtZero:true,max:100,title:{display:true,text:'Avg score (%)'}}}}
  });

  const svc = top10;
  new Chart(document.getElementById('serviceChart'), {
    type:'bar',
    data:{
      labels: svc.map(r=>r.state),
      datasets:[
        {label:'Water %', data:svc.map(r=>r.pct_water), backgroundColor:'#1aa39a'},
        {label:'Sanitation %', data:svc.map(r=>r.pct_san), backgroundColor:'#f0a35e'},
        {label:'Electricity %', data:svc.map(r=>r.pct_elec), backgroundColor:'#2d7dd2'},
        {label:'Clean cooking %', data:svc.map(r=>r.pct_cook), backgroundColor:'#8e6ccf'}
      ]
    },
    options:{responsive:true, scales:{y:{beginAtZero:true,max:100}}}
  });

  new Chart(document.getElementById('predChart'), {
    type:'line',
    data:{
      labels: DATA.pred.map(p=>p.state),
      datasets:[
        {label:'Baseline 2021', data:DATA.pred.map(p=>p.baseline), borderColor:'#334155', backgroundColor:'#334155', tension:.2},
        {label:'Linear Regression 2024', data:DATA.pred.map(p=>p.linear_regression_2024), borderColor:'#0b6e69', backgroundColor:'#0b6e69', tension:.2},
        {label:'Weighted Trend 2024', data:DATA.pred.map(p=>p.weighted_trend_2024), borderColor:'#e67e22', backgroundColor:'#e67e22', tension:.2}
      ]
    },
    options:{responsive:true, interaction:{mode:'index',intersect:false}, scales:{y:{beginAtZero:true,max:100,title:{display:true,text:'Avg access score (%)'}}}}
  });
}

function renderFindings() {
  const el = document.getElementById('findings-grid');
  el.innerHTML = DATA.findings.map((f,i)=>`
    <div class="finding"><div class="finding-num">${i+1}</div><p>${f}</p></div>
  `).join('');
}

function renderMetrics() {
  document.querySelector('#metrics-table tbody').innerHTML = DATA.metrics.map(m=>`
    <tr><td>${m.method}</td><td>${fmt(m.mae,3)}</td><td>${fmt(m.rmse,3)}</td></tr>
  `).join('');
}

function addMsg(text, who='bot') {
  const log = document.getElementById('chat-log');
  const div = document.createElement('div');
  div.className = `msg ${who}`;
  div.textContent = text;
  log.appendChild(div);
  log.scrollTop = log.scrollHeight;
}

function buildContext(question) {
  const top = DATA.q4.slice(0,5).map(r=>`${r.state}: score=${r.avg_score}, water=${r.pct_water}, san=${r.pct_san}, elec=${r.pct_elec}, cook=${r.pct_cook}`).join('\n');
  const bottom = DATA.q4.slice(-5).map(r=>`${r.state}: score=${r.avg_score}, water=${r.pct_water}, san=${r.pct_san}, elec=${r.pct_elec}, cook=${r.pct_cook}`).join('\n');
  const predLow = DATA.pred.filter(p=>p.linear_regression_2024 < 40 || p.weighted_trend_2024 < 40).map(p=>p.state).join(', ') || 'None';
  return `You are an assistant for the Household Service-Access Equity Monitor. Answer ONLY using the data below. Do not invent values. Do not modify data.\nQuestion: ${question}\n--- Approved data ---\nTotal rows: ${DATA.meta.total_rows}\nClean rows: ${DATA.meta.clean_rows}\nRejected rows: ${DATA.meta.rejected_rows}\nScored rows: ${DATA.meta.scored_rows}\nTop states:\n${top}\nBottom states:\n${bottom}\nUrban-rural gap: see findings.\nPredicted below 40% (2024): ${predLow}\nFindings:\n- ${DATA.findings.join('\n- ')}`;
}

function localAnswer(question) {
  const q = question.toLowerCase();
  if (q.includes('lowest') || q.includes('worst')) { const r = DATA.q4[DATA.q4.length-1]; return `Based on the approved data, ${r.state} has the lowest average service-access score (${r.avg_score}%).`; }
  if (q.includes('highest') || q.includes('best')) { const r = DATA.q4[0]; return `Based on the approved data, ${r.state} has the highest average service-access score (${r.avg_score}%).`; }
  if (q.includes('loaded') || q.includes('rejected') || q.includes('rows')) { return `From the load summary: ${DATA.meta.total_rows.toLocaleString()} raw rows, ${DATA.meta.clean_rows.toLocaleString()} clean rows, ${DATA.meta.rejected_rows.toLocaleString()} rejected rows, ${DATA.meta.scored_rows.toLocaleString()} scored households.`; }
  if (q.includes('urban') || q.includes('rural') || q.includes('gap')) { return DATA.findings[0]; }
  if (q.includes('wealth') || q.includes('poor') || q.includes('rich')) { return DATA.findings[1]; }
  if (q.includes('predict') || q.includes('2024') || q.includes('40')) { const low = DATA.pred.filter(p=>p.linear_regression_2024<40 || p.weighted_trend_2024<40).map(p=>p.state); return low.length ? `States projected below 40% by at least one method: ${low.join(', ')}.` : 'No state is projected below 40% by either method in the current projection.'; }
  return 'I can answer from approved project data only. Try asking about lowest/highest state, urban-rural gap, wealth gap, load/rejection rows, or 2024 predictions.';
}

async function askAI(question) {
  const useOllama = document.getElementById('use-ollama').checked;
  const model = document.getElementById('ollama-model').value || 'llama3.2';
  if (useOllama) {
    const prompt = buildContext(question);
    const res = await fetch('http://localhost:11434/api/generate', {
      method:'POST', headers:{'Content-Type':'application/json'},
      body: JSON.stringify({model, prompt, stream:false})
    });
    if (!res.ok) throw new Error('Ollama request failed');
    const json = await res.json();
    return (json.response || '').trim() || 'No response from Ollama.';
  }
  return localAnswer(question);
}

function setupChat() {
  const input = document.getElementById('chat-input');
  const send = document.getElementById('send-btn');
  async function handleSend() {
    const q = input.value.trim();
    if (!q) return;
    addMsg(q, 'user');
    input.value = '';
    send.disabled = true;
    try {
      const a = await askAI(q);
      addMsg(a, 'bot');
    } catch (e) {
      addMsg('Error: ' + e.message + '. If using Ollama, make sure it is running at localhost:11434.', 'bot');
    } finally {
      send.disabled = false;
    }
  }
  send.addEventListener('click', handleSend);
  input.addEventListener('keydown', e => { if (e.key === 'Enter') handleSend(); });
  document.querySelectorAll('.suggestion').forEach(btn => btn.addEventListener('click', () => { input.value = btn.textContent; handleSend(); }));
}

async function init() {
  try {
    await loadData();
    renderKPIs(); renderQuality(); renderRankTable(); makeCharts(); renderFindings(); renderMetrics(); setupChat();
  } catch (e) {
    document.body.innerHTML = `<div style="padding:40px;font-family:sans-serif"><h2>Could not load website data</h2><p>${e.message}</p><p>Run a local server in the website folder, e.g. <code>py -m http.server 8080</code>, then open <a href="http://localhost:8080">http://localhost:8080</a>.</p></div>`;
  }
}
init();
