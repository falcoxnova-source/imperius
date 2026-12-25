/* [IMPSEC4] Aviso de retiros con aprobacion y boton para quien puede aprobar. Los permisos los decide el servidor. */
(function () {
  var K = '@@ANON@@', S = 'sb-imperiums-auth-token', done = '', at = 0, role = null;
  var M = { es: 'Los retiros tienen que ser aprobados por la administración y demoran aproximadamente 24 horas.', en: 'Withdrawals must be approved by the administration and take approximately 24 hours.', pt: 'Os saques precisam ser aprovados pela administração e demoram aproximadamente 24 horas.', it: "I prelievi devono essere approvati dall'amministrazione e richiedono circa 24 ore.", de: 'Auszahlungen müssen von der Administration genehmigt werden und dauern etwa 24 Stunden.', zh: '提现需经管理员审核批准,大约需要 24 小时。', ja: '出金には運営の承認が必要で、約24時間かかります。', hi: 'निकासी को प्रशासन की स्वीकृति चाहिए और इसमें लगभग 24 घंटे लगते हैं।' };
  window.__impAviso = function (t) { var l = 'es'; try { l = (localStorage.getItem('falcox-language') || 'es').replace(/"/g, '').slice(0, 2); } catch (e) {} return window.__impAppr && window.__impAppr[t] ? (M[l] || M.es) : null; };
  function btn() {
    var b = document.getElementById('imp-aprobar'), on = role && location.pathname.indexOf('/game') === 0;
    if (!on) { if (b) b.remove(); return; }
    if (b) return;
    b = document.createElement('a'); b.id = 'imp-aprobar'; b.href = '/aprobar-retiros/'; b.textContent = '✔ Aprobar retiros';
    b.style.cssText = 'position:fixed;left:10px;bottom:84px;z-index:55;padding:9px 14px;border-radius:10px;background:#1c5b34;border:1px solid #4ade80;color:#eafff1;font:600 13px system-ui;text-decoration:none;box-shadow:0 4px 14px rgba(0,0,0,.45)';
    document.body.appendChild(b);
  }
  function tick() {
    try {
      var s = JSON.parse(localStorage.getItem(S) || 'null'), u = s && s.user && s.user.id;
      if (!u) { role = null; done = ''; window.__impAppr = null; btn(); return; }
      if (location.pathname.indexOf('/game') === 0 && (done !== u || Date.now() - at > 300000) && s.expires_at * 1000 > Date.now()) {
        done = u; at = Date.now();
        fetch('/rest/v1/rpc/get_withdraw_approval_info', { method: 'POST', headers: { apikey: K, Authorization: 'Bearer ' + s.access_token, 'Content-Type': 'application/json' }, body: '{}' })
          .then(function (r) { return r.ok ? r.json() : null; }).then(function (d) { if (d && d.success) { role = d.role; window.__impAppr = d.coins; btn(); } else done = ''; }).catch(function () { done = ''; });
      }
      btn();
    } catch (e) {}
  }
  setInterval(tick, 3000); setTimeout(tick, 800);
})();
