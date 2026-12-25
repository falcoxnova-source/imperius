(function () {
  'use strict';
  var K = '@@ANON@@', S = 'sb-imperiums-auth-token', busy = false, $ = function (i) { return document.getElementById(i); };
  function el(t, c, x) { var e = document.createElement(t); if (c) e.className = c; if (x !== undefined) e.textContent = x; return e; }
  function fmt(n) { return Number(n || 0).toLocaleString('es-ES', { maximumFractionDigits: 6 }); }
  function say(ok, t) { var m = $('msg'); m.hidden = !t; m.textContent = t || ''; m.style.borderColor = ok ? '#4ade80' : '#f87171'; if (t) m.scrollIntoView({ block: 'nearest' }); }
  async function tok() {
    var s = JSON.parse(localStorage.getItem(S) || 'null'); if (!s || !s.access_token) return null;
    if (s.expires_at * 1000 > Date.now() + 60000) return s.access_token;
    var r = await fetch('/auth/v1/token?grant_type=refresh_token', { method: 'POST', headers: { apikey: K, 'Content-Type': 'application/json' }, body: JSON.stringify({ refresh_token: s.refresh_token }) });
    if (!r.ok) return null; var n = await r.json(); localStorage.setItem(S, JSON.stringify(n)); return n.access_token;
  }
  async function call(path, body) {
    var t = await tok(); if (!t) { location.href = '/login'; throw new Error('Inicia sesión'); }
    var r = await fetch(path, { method: 'POST', headers: { apikey: K, Authorization: 'Bearer ' + t, 'Content-Type': 'application/json' }, body: JSON.stringify(body || {}) });
    var d = await r.json().catch(function () { return {}; }); if (d && d.success) return d;
    throw new Error(d.error || (d.message === 'LOGIN_2FA_REQUIRED' ? 'Inicia sesión de nuevo con tu código.' : d.message) || 'No se pudo completar');
  }
  var rpc = function (f, b) { return call('/rest/v1/rpc/' + f, b); };
  async function act(fn) { if (busy) return; busy = true; document.querySelectorAll('button').forEach(function (b) { b.disabled = true; }); say(true, ''); try { await fn(); } catch (e) { say(false, e.message); } busy = false; document.querySelectorAll('button').forEach(function (b) { b.disabled = false; }); load(true); }
  function item(it) {
    var w = [], h = (Date.now() - Date.parse(it.account_created)) / 36e5;
    if (it.is_banned) w.push('Cuenta baneada'); if (it.wallet_other_accounts > 0) w.push('Wallet usada por otras cuentas'); if (h < 72) w.push('Cuenta muy nueva');
    if (Number(it.withdrawn_total) + Number(it.net_amount) > Number(it.deposited_total)) w.push('Retira más de lo que depositó');
    var c = el('div', 'c' + (w.length ? ' w' : '')); c.appendChild(el('div', 'q', fmt(it.net_amount) + ' ' + it.symbol)); c.appendChild(el('div', '', 'Para ' + it.username));
    var a = el('a', 'x', it.wallet_address); a.href = 'https://bscscan.com/address/' + encodeURIComponent(it.wallet_address); a.target = '_blank'; a.rel = 'noopener noreferrer'; c.appendChild(a);
    c.appendChild(el('div', 'm', 'Pedido ' + new Date(it.created_at).toLocaleString('es-ES') + ' · cuenta de ' + (h < 48 ? Math.floor(h) + ' h' : Math.floor(h / 24) + ' días') + (it.email ? ' · ' + it.email : '')));
    var g = el('div', 'g'); [['Depositó', it.deposited_total], ['Ya retiró', it.withdrawn_total], ['Saldo actual', it.balance_now]].forEach(function (p) { var d = el('div'); d.appendChild(el('div', 'm', p[0])); d.appendChild(el('b', '', fmt(p[1]) + ' ' + it.symbol)); g.appendChild(d); }); c.appendChild(g);
    if (w.length) c.appendChild(el('p', 'a', '⚠ ' + w.join(' · ')));
    var r = el('div', 'r two'), ok = el('button', 'ok', 'Aprobar y enviar'), no = el('button', 'no', 'Rechazar'); r.appendChild(ok); r.appendChild(no); c.appendChild(r);
    ok.onclick = function () { if (confirm('¿Aprobar y ENVIAR ' + fmt(it.net_amount) + ' ' + it.symbol + ' a ' + it.wallet_address + ' (' + it.username + ')?\n\nSe envía de verdad y no se puede deshacer.')) act(async function () { say(true, 'Enviando… puede tardar hasta 2 minutos. No cierres la página.'); var d = await call('/functions/v1/admin-approve-withdrawal', { id: it.id }); say(true, (d.pending ? 'Enviado, falta la confirmación de la red.' : 'Enviado a ' + it.username + '.') + ' Tx: ' + (d.txHash || '—')); }); };
    no.onclick = function () { var m = prompt('Rechazar el retiro de ' + it.username + '. Se le devuelven ' + fmt(it.gross_amount) + ' ' + it.symbol + '.\n\nMotivo (lo verá el jugador, opcional):', ''); if (m !== null) act(async function () { await rpc('admin_reject_any_withdrawal', { p_id: it.id, p_reason: m }); say(true, 'Rechazado. Saldo devuelto a ' + it.username + '.'); }); };
    return c;
  }
  async function admin(coins) {
    $('adm').hidden = false; var C = $('coins'); C.textContent = '';
    coins.forEach(function (c) { var r = el('div', 'r'); r.style.margin = '8px 0'; r.appendChild(el('b', '', c.symbol)); var z = el('div', 'r');
      [[false, 'Automático', 'Desde ahora los retiros de ' + c.symbol + ' se enviarán SOLOS, sin revisarlos. ¿Seguro?'], [true, 'Con aprobación', 'Desde ahora cada retiro de ' + c.symbol + ' esperará aprobación. ¿Activar?']].forEach(function (o) { var b = el('button', c.requires_approval === o[0] ? 'on' : '', o[1] + (c.requires_approval === o[0] ? ' · ACTIVO' : '')); b.onclick = function () { if (c.requires_approval !== o[0] && confirm(o[2])) act(async function () { await rpc('admin_set_withdraw_approval', { p_symbol: c.symbol, p_enabled: o[0] }); say(true, 'Guardado.'); }); }; z.appendChild(b); }); r.appendChild(z); C.appendChild(r); });
    var d = await rpc('admin_list_withdraw_approvers'), W = $('who'); W.textContent = ''; if (!d.items.length) W.appendChild(el('p', 'm', 'Ahora solo apruebas tú.'));
    d.items.forEach(function (a) { var r = el('div', 'r'); r.style.margin = '8px 0'; var n = el('div'); n.appendChild(el('b', '', a.username + (a.is_banned ? ' (baneado)' : ''))); if (!a.has_2fa) n.appendChild(el('div', 'a', 'Sin verificación en 2 pasos: pídele que la active.')); r.appendChild(n); var b = el('button', 'no', 'Quitar'); b.onclick = function () { if (confirm('¿Quitar a ' + a.username + ' el permiso?')) act(function () { return rpc('admin_set_withdraw_approver', { p_username: a.username, p_enabled: false }); }); }; r.appendChild(b); W.appendChild(r); });
  }
  async function load(q) {
    try { var d = await rpc('admin_list_withdraw_approvals'); $('t').textContent = 'Esperando aprobación (' + d.items.length + ')'; var L = $('list'); L.textContent = ''; if (!d.items.length) L.appendChild(el('p', 'm', 'No hay retiros esperando.')); d.items.forEach(function (i) { L.appendChild(item(i)); }); if (d.role === 'admin') await admin(d.coins); }
    catch (e) { $('t').textContent = ''; if (!q) say(false, e.message); }
  }
  $('re').onclick = function () { load(); }; $('f').onsubmit = function (e) { e.preventDefault(); var n = $('n').value.trim(); if (n && confirm('¿Permitir que ' + n + ' apruebe y rechace retiros?\n\nLos que apruebe se envían de verdad.')) act(async function () { var d = await rpc('admin_set_withdraw_approver', { p_username: n, p_enabled: true }); $('n').value = ''; say(true, d.username + ' ya puede aprobar retiros.'); }); };
  load(); setInterval(function () { if (!busy) load(true); }, 30000);
})();
