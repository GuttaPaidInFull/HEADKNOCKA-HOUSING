/* HEADKNOCKA-HOUSING (c) 2026 HEADKNOCKA Scripts (Gutta). Licensed under the HEADKNOCKA Scripts License: see LICENSE. Not to be shared or re-released. */
// HEADKNOCKA-HOUSING: the garage panel (E at a house's blue garage ring, or Alt at the garage).
// manage_client.luau sends gar_open (data) / gar_close; this posts gar_do {what, id} / gar_close.
(() => {
  const $g = (s) => document.querySelector(s);
  const post = (name, body) => fetch(`/${name}`, { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify(body || {}) }).catch(() => null);
  const esc = (s) => String(s ?? '').replace(/[&<>"']/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));
  const arr = (v) => (Array.isArray(v) ? v : v && typeof v === 'object' ? Object.values(v) : []);
  const money = (n) => '$' + Math.round(n || 0).toLocaleString('en-US');
  const P = {
    car: 'M5 17h14M3 13l2-5a2 2 0 0 1 2-1.3h10A2 2 0 0 1 19 8l2 5v4h-2M3 13v4h2M3 13h18M7.5 15.5h.01M16.5 15.5h.01',
    park: 'M6 21V3h7a5 5 0 0 1 0 10H6',
    truck: 'M3 7h11v8H3zM14 10h4l3 3v2h-7M6.5 18a1.5 1.5 0 1 0 0-.1M17.5 18a1.5 1.5 0 1 0 0-.1',
    road: 'M8 3l-4 18M16 3l4 18M12 5v2M12 11v2M12 17v2',
    lock: 'M6 11h12v10H6zM8 11V8a4 4 0 0 1 8 0v3',
    x: 'M6 6l12 12M18 6L6 18',
    warn: 'M12 4l9 16H3zM12 10v4M12 17h.01',
    key: 'M15 3a6 6 0 1 1-5.6 8.2L3 17.6V21h3.4v-2h2v-2h2l1.4-1.4A6 6 0 0 1 15 3zM16.5 7.5h.01',
  };
  const svg = (k) => `<svg class="ic" viewBox="0 0 24 24" aria-hidden="true"><path d="${P[k]}"/></svg>`;

  document.body.insertAdjacentHTML('beforeend', `
<section id="gar" class="hidden" aria-label="Garage">
  <header class="ghead">
    <div class="titles"><span class="lbl" id="garTag">GARAGE</span><span class="chrome big">GARAGE</span><span class="sub" id="garSub"></span></div>
    <div class="slots" id="garSlots"></div>
    <button class="btn" id="garClose">${svg('x')} Close</button>
  </header>
  <div class="gwarn hidden" id="garWarn">${svg('warn')} You're standing where cars come out: step aside before you take one out.</div>
  <div class="gbody">
    <div class="gcol" style="flex:1.35">
      <button class="grad gpark" data-gar="park">${svg('park')}<span><b>Park the car I'm in</b><small>Drive onto the ring, or stand next to your car</small></span></button>
      <span class="lbl" id="garHereLbl">PARKED HERE</span>
      <div class="gcars" id="garHere"></div>
    </div>
    <div class="gcol" style="flex:1">
      <div id="garShWrap"><span class="lbl">SHARED WITH YOU</span><div class="glist" id="garSh"></div></div>
      <span class="lbl">IN YOUR OTHER GARAGES</span>
      <div class="glist" id="garElse"></div>
      <span class="lbl">OUT ON THE ROAD</span>
      <div class="glist" id="garOut"></div>
      <div id="garImpWrap"><span class="lbl">IMPOUNDED</span><div class="glist" id="garImp"></div></div>
    </div>
  </div>
  <footer class="gfoot"><span id="garBank"></span><span>Esc to close</span></footer>
</section>`);

  let G = null;
  let keysFor = null; // the car whose keys sheet is open
  const plate = (p) => `<span class="plate">${esc(p || '—')}</span>`;
  // who has a key to this car, and who's next to you to give one to
  function keySheet(c) {
    const d = G || {}; const ks = arr(c.keys); const have = new Set(ks.map((k) => k.cid));
    const near = arr(d.nearby).filter((n) => !have.has(n.cid));
    return `<div class="ksheet"><span class="lbl">KEYS · ${ks.length} / ${d.maxKeys || 4}</span>
      ${ks.map((k) => `<div class="krow"><span>${svg('key')}${esc(k.name)}</span><button class="btn sm" data-takekey="${esc(k.cid)}" data-id="${c.id}">Take back</button></div>`).join('') || '<span class="sub">Nobody else has a key.</span>'}
      <span class="lbl" style="margin-top:4px">GIVE A KEY TO</span>
      ${near.map((n) => `<div class="krow"><span>${esc(n.name)}</span><button class="btn sm" data-givekey="${esc(n.cid)}" data-id="${c.id}" ${ks.length >= (d.maxKeys || 4) ? 'disabled' : ''}>Give key</button></div>`).join('') || '<span class="sub">Stand next to someone to give them a key.</span>'}
      <span class="sub">With a key they open this garage and take this car out when it's parked.</span></div>`;
  }
  function render() {
    const d = G || {};
    const here = arr(d.here), els = arr(d.elsewhere), out = arr(d.out), imp = arr(d.impound);
    $g('#garTag').textContent = `GARAGE · ${String(d.name || '').toUpperCase()}`;
    $g('#garSub').textContent = `${d.name || ''} · holds ${d.slots} cars`;
    $g('#garSlots').innerHTML = `<span class="lbl">SPACES</span><div class="dots">${Array.from({ length: d.slots || 0 }, (_, i) => `<i class="${i < here.length ? 'on' : ''}"></i>`).join('')}</div><b>${here.length} / ${d.slots}</b>`;
    $g('#garHereLbl').textContent = `PARKED HERE · ${here.length}`;
    $g('#garWarn').classList.toggle('hidden', !d.onSpot);
    $g('[data-gar="park"]').disabled = here.length >= (d.slots || 0);
    $g('#garHere').innerHTML = here.map((c) => `<div class="gcar">
        <div class="art">${svg('car')}</div>
        <div class="meta"><b>${esc(c.label)}</b><div class="row">${plate(c.plate)}<span class="sub">${c.km ? c.km.toLocaleString('en-US') + ' km' : 'new'}</span></div></div>
        <div class="gbtns"><button class="grad big-btn" data-gar="take" data-id="${c.id}">Take out</button>
          <button class="btn keyb ${keysFor === c.id ? 'on' : ''}" data-keys="${c.id}" title="Car keys">${svg('key')}<span>${arr(c.keys).length}</span></button></div>
        ${keysFor === c.id ? keySheet(c) : ''}</div>`).join('')
      || `<div class="gempty">${svg('car')}<b>No cars parked here</b><span>Drive one onto the blue ring and press Park.</span></div>`;
    $g('#garElse').innerHTML = els.map((c) => `<div class="gli"><span class="gi">${svg('truck')}</span><div class="grow"><b>${esc(c.label)}</b><span class="sub">${plate(c.plate)} at ${esc(c.where)}</span></div>
        <button class="btn sm" data-gar="bring" data-id="${c.id}">Bring here · ${money(d.delivery)}</button></div>`).join('') || '<span class="empty">None.</span>';
    $g('#garOut').innerHTML = out.map((c) => `<div class="gli"><span class="gi">${svg('road')}</span><div class="grow"><b>${esc(c.label)}</b><span class="sub">${plate(c.plate)} somewhere in the city</span></div>
        <button class="btn sm" data-gar="recall" data-id="${c.id}">Park it here · ${money(d.recall)}</button></div>`).join('') || '<span class="empty">None.</span>';
    $g('#garImp').innerHTML = imp.map((c) => `<div class="gli"><span class="gi warn">${svg('lock')}</span><div class="grow"><b>${esc(c.label)}</b><span class="sub">${plate(c.plate)} at the impound${c.fee ? ' · ' + money(c.fee) + ' to release' : ''}</span></div></div>`).join('');
    $g('#garImpWrap').classList.toggle('hidden', imp.length === 0);
    const sh = arr(d.shared);
    $g('#garSh').innerHTML = sh.map((c) => `<div class="gli"><span class="gi key">${svg('key')}</span><div class="grow"><b>${esc(c.label)}</b><span class="sub">${plate(c.plate)} ${c.here ? 'parked here' : c.state === 'out' ? 'out on the road' : c.state === 'impound' ? 'at the impound' : 'at ' + esc(c.where)}</span></div>
        ${c.here ? `<button class="grad sm big-btn" data-gar="take" data-id="${c.id}">Take out</button>` : ''}</div>`).join('');
    $g('#garShWrap').classList.toggle('hidden', sh.length === 0);
    const hk = d.houseKey !== false;
    $g('[data-gar="park"]').classList.toggle('hidden', !hk);
    $g('#garBank').textContent = d.bank ? `Bank ${d.bank}` : '';
  }
  const close = () => { if (!G) return; G = null; $g('#gar').classList.add('hidden'); post('gar_close'); };

  document.addEventListener('click', (e) => {
    if (!G) return;
    const b = e.target.closest('button'); if (!b) return;
    if (b.id === 'garClose') return close();
    if (b.dataset.keys) { keysFor = keysFor === +b.dataset.keys ? null : +b.dataset.keys; return render(); }
    if (b.dataset.givekey) { b.disabled = true; return post('gar_do', { what: 'givekey', id: { id: +b.dataset.id, cid: b.dataset.givekey } }); }
    if (b.dataset.takekey) { b.disabled = true; return post('gar_do', { what: 'takekey', id: { id: +b.dataset.id, cid: b.dataset.takekey } }); }
    const what = b.dataset.gar; if (!what) return;
    b.disabled = true;
    post('gar_do', { what, id: b.dataset.id ? +b.dataset.id : null });
  });
  document.addEventListener('keydown', (e) => { if (G && e.key === 'Escape') { e.preventDefault(); close(); } });
  addEventListener('message', (ev) => {
    const m = ev.data || {};
    if (m.action === 'gar_open') { if (!G) keysFor = null; G = m.data || {}; render(); $g('#gar').classList.remove('hidden'); }
    else if (m.action === 'gar_close') { G = null; $g('#gar').classList.add('hidden'); }
  });
})();
