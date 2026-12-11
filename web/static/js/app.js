document.getElementById('burger')?.addEventListener('click', function () {
  document.getElementById('side').classList.toggle('open');
});
// Loading feedback: spinner on submit buttons, thin progress bar on navigation, optional confirm prompts.
(function () {
  var bar = document.createElement('div'); bar.id = 'loadbar'; document.body.appendChild(bar);
  document.addEventListener('submit', function (e) {
    var f = e.target;
    var msg = f.getAttribute('data-confirm');
    if (msg && !window.confirm(msg)) { e.preventDefault(); return; }
    if (f.hasAttribute('data-loading') || f.querySelector('.spin')) {
      f.classList.add('is-loading');
      f.querySelectorAll('button[type=submit],button:not([type])').forEach(function (b) { setTimeout(function () { b.disabled = true; }, 0); });
    }
    document.body.classList.add('loading');
  });
  document.addEventListener('click', function (e) {
    var a = e.target.closest('a[href]');
    if (a && a.origin === location.origin && !a.target && !e.ctrlKey && !e.metaKey && a.getAttribute('href')[0] !== '#') document.body.classList.add('loading');
  });
  window.addEventListener('pageshow', function () { document.body.classList.remove('loading'); });
})();
