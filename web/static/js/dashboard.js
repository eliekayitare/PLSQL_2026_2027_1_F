(function () {
  if (!window.Chart) return;
  var D = JSON.parse(document.getElementById('dash-data').textContent);
  Chart.defaults.maintainAspectRatio = false;
  var P = ['#2e6fd8', '#13305a', '#f79009', '#12b76a', '#d92d20', '#7a5af8', '#06aed4', '#98a2b3', '#d9a400', '#475467', '#84caff'];
  function ready(id, c) { return c && c.labels && c.labels.length && document.getElementById(id); }
  function bar(id, c, horiz) {
    if (!ready(id, c)) return;
    new Chart(document.getElementById(id), {type: 'bar',
      data: {labels: c.labels, datasets: [{data: c.data, backgroundColor: '#2e6fd8', borderRadius: 4}]},
      options: {indexAxis: horiz ? 'y' : 'x', plugins: {legend: {display: false}}}});
  }
  function pie(id, c, colors) {
    if (!ready(id, c)) return;
    new Chart(document.getElementById(id), {type: 'doughnut',
      data: {labels: c.labels, datasets: [{data: c.data, backgroundColor: colors || P, borderWidth: 0}]},
      options: {plugins: {legend: {position: 'right', labels: {boxWidth: 12}}}}});
  }
  pie('c-province', D.province);
  bar('c-district', D.district);
  bar('c-size', D.size);
  bar('c-activity', D.activity, true);
  pie('c-status', D.status, ['#98a2b3', '#2e6fd8', '#12b76a', '#d92d20']);
  pie('c-risk', D.risk, ['#12b76a', '#d9a400', '#f79009', '#d92d20']);
})();
