/* HEADKNOCKA-HOUSING (c) 2026 HEADKNOCKA Scripts (Gutta). Licensed under the HEADKNOCKA Scripts License: see LICENSE. Not to be shared or re-released. */
// HEADKNOCKA-HOUSING · /housingcreator panel. The server does the work and reads where you stand.
const $ = (s, el = document) => el.querySelector(s);
const esc = (v) => String(v ?? '').replace(/[&<>"']/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));
const arr = (v) => Array.isArray(v) ? v : (v && typeof v === 'object' ? Object.values(v) : []);
const post = (name, body) => fetch(`/${name}`, { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify(body || {}) }).then((r) => r.json()).catch(() => null);
const ask = (what, a) => post('ask', { what, id: S.cur ? S.cur.id : null, a });
const money = (n) => '$' + Math.floor(+n || 0).toLocaleString('en-US');
const STEPS = ['Details', 'Doors', 'Footprint', 'Storage', 'Garage', 'Publish'];
const KINDS = ['House', 'Apartment', 'Business', 'Garage'];

const S = { list: [], pieces: [], cur: null, creating: false, step: 1, q: '', paste: '', ids: [], pick: null, picks: [], label: '', walking: false, walkInfo: null };

function fit() { document.documentElement.style.setProperty('--s', Math.min(1, innerHeight / 960, innerWidth / 1360).toFixed(3)); }
addEventListener('resize', fit); fit();

// ---------- list ----------
function statusOf(p) {
  if (p.owner) return { t: (p.mode === 'rent' ? 'Rented · ' : 'Owned · ') + p.owner, c: '#7ce9ff' };
  if (p.draft) return { t: `Draft · ${p.steps} of 4 steps`, c: '#ffb547' };
  return { t: 'On the market', c: '#5cf2a1' };
}
function renderList() {
  const q = S.q.toLowerCase();
  const list = S.list.filter((p) => !q || `${p.name} ${p.area} ${p.id}`.toLowerCase().includes(q));
  $('#listLbl').textContent = `PROPERTIES · ${S.list.length}`;
  $('#props').innerHTML = list.length ? list.map((p) => {
    const st = statusOf(p);
    return `<button class="prop${S.cur && S.cur.id === p.id ? ' on' : ''}" data-id="${esc(p.id)}"><span class="n">${esc(p.name)}<i style="background:${st.c}"></i></span><span class="st" style="color:${st.c}">${esc(st.t)}</span></button>`;
  }).join('') : `<div class="empty">${S.q ? 'Nothing matches.' : 'No properties yet. Make the first one.'}</div>`;
}

// ---------- steps ----------
function check() { return S.cur ? S.cur.check || {} : {}; }
function stepState(i) {
  const c = check();
  const z = S.cur && S.cur.zone;
  const done = [c.details, c.doors, !!z, c.storage, c.garage, S.cur && !S.cur.draft][i - 1];
  const words = [
    c.details ? 'Done' : 'Name and price',
    S.cur && S.cur.doors.length ? `${S.cur.doors.length} added` : 'None yet',
    z ? `${arr(z.points).length} corners` : 'Recommended',
    c.storage ? 'Set' : 'Not set',
    c.garage ? 'Set' : 'Optional',
    S.cur && !S.cur.draft ? 'On the market' : 'Checklist',
  ][i - 1];
  return { done: !!done, words };
}
function missing() {
  const c = check(); const m = [];
  if (!c.details) m.push('a price or rent');
  if (!c.doors) m.push('a door');
  if (!c.storage) m.push('the storage spot');
  return m;
}
const spotText = (s) => s ? `x ${s.x.toFixed(1)}  y ${s.y.toFixed(1)}  z ${s.z.toFixed(1)}${s.heading != null ? `  · facing ${Math.round(s.heading)}°` : ''}` : '';

function renderWiz() {
  const w = $('#wiz');
  if (!S.cur && !S.creating) {
    w.innerHTML = `<div class="welcome"><b>Pick a property, or make a new one</b><span>Six steps: details, doors, footprint, storage, garage, publish.<br>Doors: stand at one and press <b style="font-size:inherit;color:#7ce9ff">Find doors near me</b>.<br>Walk mode lets you move; press <b style="font-size:inherit;color:#7ce9ff">G</b> to set a spot, <b style="font-size:inherit;color:#7ce9ff">H</b> for the panel.</span></div>`;
    return;
  }
  if (S.creating) S.step = 1;
  const steps = STEPS.map((n, k) => {
    const i = k + 1; const st = S.creating ? { done: false, words: i === 1 ? 'Name and price' : '—' } : stepState(i);
    return `<button class="step${S.step === i ? ' on' : ''}${st.done ? ' done' : ''}" data-step="${i}" ${S.creating && i > 1 ? 'disabled' : ''}><span class="num">${st.done ? '✓' : i}</span><span><b>${n}</b><small>${esc(st.words)}</small></span></button>`;
  }).join('');
  const m = S.creating ? [] : missing();
  w.innerHTML = `<div class="steps">${steps}</div><div class="card">${[details, doors, footprint, storage, garage, publish][S.step - 1]()}</div>
  <div class="foot"><span class="miss">${S.creating ? 'A new draft: players can\'t see it until you publish.' : m.length ? `Missing: <b class="warnc">${m.join(', ')}</b>` : '<span class="okc">Ready to publish</span>'}</span>
  ${S.step > 1 ? '<button class="btn" data-go="back">Back</button>' : ''}${S.step < STEPS.length && !S.creating ? `<button class="btn" data-go="next">Next: ${STEPS[S.step]}</button>` : ''}</div>`;
  if (S.step === 2) bindPaste();
}

function details() {
  const p = S.cur || { name: '', area: '', kind: 'House', price: 0, rent: 0, storage: 100 };
  return `<h2>Step 1 · Details</h2>
  <div class="grid3">
    <label class="fld"><span class="lbl">NAME</span><input class="field" id="f_name" maxlength="40" value="${esc(p.name)}" placeholder="Ocean Drive Villa"></label>
    <label class="fld"><span class="lbl">AREA</span><input class="field" id="f_area" maxlength="30" value="${esc(p.area)}" placeholder="Ocean Beach"></label>
    <label class="fld"><span class="lbl">TYPE</span><select class="field" id="f_kind">${KINDS.map((k) => `<option${k === p.kind ? ' selected' : ''}>${k}</option>`).join('')}</select></label>
    <label class="fld"><span class="lbl">PRICE TO BUY (0 = rent only)</span><input class="field" id="f_price" type="number" min="0" value="${+p.price || 0}"></label>
    <label class="fld"><span class="lbl">RENT PER WEEK (0 = buy only)</span><input class="field" id="f_rent" type="number" min="0" value="${+p.rent || 0}"></label>
    <label class="fld"><span class="lbl">STORAGE (KG)</span><input class="field" id="f_storage" type="number" min="10" max="2000" value="${+p.storage || 100}"></label>
  </div>
  <div class="row"><button class="grad big-btn" style="padding:0 24px" data-do="${S.creating ? 'create' : 'details'}">${S.creating ? 'Create draft' : 'Save details'}</button>${S.creating ? '<button class="btn" data-do="cancelNew">Cancel</button>' : ''}</div>
  <span class="hint">Sell back gives owners 70% of the price. Rent is taken every 7 days from the bank while they play.</span>`;
}

function doors() {
  const list = S.cur.doors.map((d) => `<div class="door" data-door="${esc(d.id)}"><span class="mono">${esc(d.id)}${arr(d.ids).length > 1 ? ` <small style="color:#b9bcc8">+${arr(d.ids).length - 1} more</small>` : ''}</span>
    <input class="field" data-label="${esc(d.id)}" maxlength="24" value="${esc(d.label)}">
    <span class="sp"></span><button class="btn sm" data-test="${esc(d.id)}">Test (swings open)</button><button class="btn sm" data-move="${esc(d.id)}">Move E spot</button><button class="btn sm danger" data-remove="${esc(d.id)}">Remove</button></div>`).join('');
  const far = S.near || {};
  const chips = S.ids.map((id) => `<button class="chip${S.picks.includes(id) ? ' on' : ''}" data-pick="${id}"><span class="mono">${id}</span>${far[id] != null ? `<small style="opacity:.75">${far[id].toFixed(1)} m</small>` : ''}</button>`).join('');
  return `<h2>Step 2 · Doors</h2>
  <span class="hint">1. Press <b>Walk mode</b>, walk up to the door and press <b>H</b>. 2. <b>Find doors near me</b> lists the doors within 6 m, nearest first: pick the door (double doors: pick both leaves, they share one E spot). 3. <b>Add here</b> puts its E spot where you stand, or walk mode and <b>G</b>. No list? This FasterMP build can't read doors yet: run <b>doorprobe 5</b> in the console (<b>F9</b>) and paste its line below. Rules on the server: ${S.cur.rules || 0} / 256.</span>
  <div class="row"><button class="grad big-btn" style="padding:0 20px" data-do="doorNear">Find doors near me</button>${S.nearWhy ? `<span class="hint" style="align-self:center">${esc(S.nearWhy)}</span>` : ''}</div>
  <div class="row"><input class="field mono" id="paste" placeholder="Paste doorprobe's line or a door ID" value="${esc(S.paste)}"><input class="field" id="dlabel" style="width:220px" maxlength="24" placeholder="Label: Front door" value="${esc(S.label)}"></div>
  ${S.ids.length ? `<div class="found">${chips}</div>` : ''}
  <div class="row"><button class="grad big-btn" style="padding:0 20px" data-do="doorAdd" ${S.pick ? '' : 'disabled'}>Add here</button><button class="btn" data-do="doorWalk" ${S.pick ? '' : 'disabled'}>Walk to it (G adds)</button></div>
  <span class="lbl">DOORS OF ${esc(S.cur.name.toUpperCase())} · ${S.cur.doors.length}</span>
  <div class="doors">${list || '<div class="empty">No doors yet.</div>'}</div>`;
}

function footprint() {
  const z = S.cur.zone; const n = z ? arr(z.points).length : 0;
  return `<h2>Step 3 · Footprint <small style="color:var(--dim);font-size:13px">optional, recommended</small></h2>
  <span class="hint">The outline of the house. Once someone owns it, the game's own residents inside it leave, and people outside it are left alone. Without one, residents within 10 m of the storage spot are cleared instead.</span>
  <div class="spot">${z ? `<span class="okc">Set</span><span class="mono">${n} corners · floor ${(+z.zmin).toFixed(1)} · ceiling ${(+z.zmax).toFixed(1)}</span>` : '<span class="warnc">Not set</span>'}</div>
  <div class="row"><button class="grad big-btn" style="padding:0 20px" data-do="fcStart">${z ? 'Draw it again' : 'Draw footprint'}</button>${z ? '<button class="btn danger" data-do="zoneClear">Clear</button>' : ''}</div>
  <span class="hint">The view lifts into a freecam over the house: <b>WASD</b> fly, <b>Q/E</b> down / up, <b>Shift</b> faster, <b>right-drag</b> look around. <b>Click</b> each outside corner in order around the house; <b>Backspace</b> takes the last one back, <b>PgUp/PgDn</b> sets the ceiling, <b>Enter</b> saves, <b>Esc</b> leaves without saving. Stand near the house: the freecam stays within 80 m of you.</span>`;
}

function storage() {
  const s = S.cur.storage_at;
  return `<h2>Step 4 · Storage</h2>
  <span class="hint">Stand where the stash should be (a closet, under the bed) and set it. Owners and key holders press E there. Size: ${S.cur.storage} kg (change it in Details).</span>
  <div class="spot">${s ? `<span class="okc">Set</span><span class="mono">${spotText(s)}</span>` : '<span class="warnc">Not set</span>'}</div>
  <div class="row"><button class="grad big-btn" style="padding:0 20px" data-do="storage">Set where I stand</button><button class="btn" data-do="walkStorage">Walk mode (G sets)</button></div>
  <span class="hint">A yellow ring shows the spot while this panel is up.</span>`;
}

function garage() {
  const g = S.cur.garage;
  return `<h2>Step 5 · Garage <small style="color:var(--dim);font-size:13px">optional</small></h2>
  <span class="hint">Stand where cars should come out, <b>facing the way they should face</b>, and set it. Owners park and take out cars there (4 per place).</span>
  <div class="spot">${g ? `<span class="okc">Set</span><span class="mono">${spotText(g)}</span>` : '<span class="warnc">Not set</span>'}</div>
  <div class="row"><button class="grad big-btn" style="padding:0 20px" data-do="garage">Set where I stand</button><button class="btn" data-do="walkGarage">Walk mode (G sets)</button>${g ? '<button class="btn danger" data-do="garageClear">Remove garage</button>' : ''}</div>
  <span class="hint">A green arrow shows the spot and the way cars face.</span>`;
}

function publish() {
  const c = check(); const p = S.cur;
  const ck = (ok, t, n) => `<div class="ck${ok ? ' ok' : ''}"><i>${ok ? '✓' : '·'}</i><span>${t}</span><small>${n || ''}</small></div>`;
  const doorN = p.doors.length;
  return `<h2>Step 6 · Publish</h2>
  <div class="check">
    ${ck(c.details, 'Name and a price or rent', p.price ? money(p.price) : (p.rent ? money(p.rent) + ' / week' : ''))}
    ${ck(c.doors, 'At least one door', doorN ? `${doorN} door${doorN === 1 ? '' : 's'}` : '')}
    ${ck(c.storage, 'Storage spot', `${p.storage} kg`)}
    ${ck(c.garage, 'Garage spot', 'optional')}
  </div>
  <div class="spot"><span>${p.owner ? `${p.mode === 'rent' ? 'Rented by' : 'Owned by'} <b>${esc(p.owner)}</b>${p.paidUntil ? ` · paid to ${esc(p.paidUntil)}` : ''}` : p.draft ? '<span class="warnc">Draft</span> · players can\'t see it' : '<span class="okc">On the market</span> · in the phone\'s Properties app'}</span></div>
  <div class="row">
    ${p.draft ? `<button class="grad big-btn" style="padding:0 24px" data-do="publish" ${missing().length ? 'disabled' : ''}>Publish</button>` : (!p.owner ? '<button class="btn" data-do="unpublish">Take off the market</button>' : '')}
    ${p.owner ? '<button class="btn danger" data-do="evict">Evict</button>' : ''}
    <button class="btn" data-do="tp">Teleport there</button>
    <button class="btn danger" data-do="delete" style="margin-left:auto">Delete property</button>
  </div>`;
}

function render() { renderList(); renderWiz(); }

// ---------- doors paste ----------
function parseIds(text) { return [...new Set((String(text).match(/\b(?:0x)?[0-9a-fA-F]{16}\b/g) || []).map((x) => x.replace(/^0x/i, '').toLowerCase()))]; }
function bindPaste() {
  const box = $('#paste'); if (!box) return;
  box.addEventListener('input', () => {
    S.paste = box.value; S.ids = parseIds(box.value);
    S.picks = S.picks.filter((x) => S.ids.includes(x)); if (!S.picks.length && S.ids.length === 1) S.picks = [S.ids[0]]; S.pick = S.picks[0] || null;
    const pos = box.selectionStart; renderWiz(); const b = $('#paste'); b.focus(); b.setSelectionRange(pos, pos);
  });
  const lab = $('#dlabel'); lab.addEventListener('input', () => { S.label = lab.value; });
  for (const inp of document.querySelectorAll('[data-label]')) {
    inp.addEventListener('change', () => ask('door_label', { id: inp.dataset.label, label: inp.value }));
  }
}

// ---------- walk mode ----------
function walk(what, a, title, gWord, tip) {
  S.walkInfo = { title, gWord: gWord || 'Set here', tip: tip || '' };
  post('walk', what ? { what, a } : {});
}
function showWalk(on) {
  S.walking = on;
  $('#panel').classList.toggle('hidden', on || !S.open);
  $('#walk').classList.toggle('hidden', !on || !S.open);
  if (on) {
    const info = S.walkInfo || { title: 'Walk around', gWord: '—', tip: '' };
    $('#walkName').textContent = S.cur ? S.cur.name : 'Housing creator';
    $('#walkStep').textContent = `${S.step} / ${STEPS.length}`;
    $('#walkWhat').textContent = info.title;
    $('#walkG').textContent = info.gWord;
    $('#walkTip').textContent = info.tip;
  }
}

// ---------- modal ----------
let modalYes = null;
function confirmBox(title, text, yes) { $('#modalTitle').textContent = title; $('#modalText').textContent = text; modalYes = yes; $('#modal').classList.remove('hidden'); }
$('#modalNo').onclick = () => $('#modal').classList.add('hidden');
$('#modalYes').onclick = () => { $('#modal').classList.add('hidden'); if (modalYes) modalYes(); };

// ---------- clicks ----------
function readFields() {
  return { name: $('#f_name').value, area: $('#f_area').value, kind: $('#f_kind').value, price: +$('#f_price').value || 0, rent: +$('#f_rent').value || 0, storage: +$('#f_storage').value || 100 };
}
document.addEventListener('click', (ev) => {
  const t = ev.target.closest('button'); if (!t || t.disabled) return;
  if (t.dataset.id) { S.creating = false; S.cur = { id: t.dataset.id, doors: [], check: {} }; S.step = 1; S.paste = ''; S.ids = []; S.pick = null; post('ask', { what: 'get', id: t.dataset.id }); render(); return; }
  if (t.dataset.step) { S.step = +t.dataset.step; renderWiz(); return; }
  if (t.dataset.go) { S.step = Math.max(1, Math.min(STEPS.length, S.step + (t.dataset.go === 'next' ? 1 : -1))); renderWiz(); return; }
  if (t.dataset.pick) { const id = t.dataset.pick; S.picks = S.picks.includes(id) ? S.picks.filter((x) => x !== id) : S.picks.concat(id).slice(0, 4); S.pick = S.picks[0] || null; renderWiz(); return; }
  if (t.dataset.test) { ask('door_test', { id: t.dataset.test }); return; }
  if (t.dataset.move) { const d = S.cur.doors.find((x) => x.id === t.dataset.move); walk('door_move', { id: t.dataset.move }, `Stand where people press E for ${d ? d.label : 'this door'}`, 'Move E spot here'); return; }
  if (t.dataset.remove) { const d = S.cur.doors.find((x) => x.id === t.dataset.remove); confirmBox(`Remove ${d ? d.label : 'this door'}?`, 'The door goes back to the game (unlocked) and its E spot is removed.', () => ask('door_remove', { id: t.dataset.remove })); return; }
  const act = t.dataset.do;
  if (!act) return;
  if (act === 'create') { post('ask', { what: 'create', a: readFields() }); S.creating = false; return; }
  if (act === 'cancelNew') { S.creating = false; render(); return; }
  if (act === 'details') return ask('details', readFields());
  if (act === 'doorAdd') return ask('door_add', { ids: S.picks, label: S.label });
  if (act === 'doorNear') {
    post('door_near', {}).then((r) => {
      if (!r || !r.ok) { S.nearWhy = (r && r.why) || 'Could not read the doors.'; renderWiz(); return; }
      const list = Array.isArray(r.doors) ? r.doors : Object.values(r.doors || {});
      S.near = {}; for (const d of list) S.near[d.id] = d.distance;
      S.ids = list.map((d) => d.id); S.picks = S.ids.length ? [S.ids[0]] : []; S.pick = S.picks[0] || null;
      S.nearWhy = S.ids.length ? '' : 'No doors within 6 m. Walk up to the door and try again.';
      renderWiz();
    });
    return;
  }
  if (act === 'doorWalk') return walk('door_add', { ids: S.picks, label: S.label }, `Stand where people press E for ${S.label || 'this door'}`, 'Add the door here', `Door ${S.pick}`);
  if (act === 'storage' || act === 'garage' || act === 'publish' || act === 'unpublish' || act === 'tp' || act === 'garageClear') return ask(act === 'garageClear' ? 'garage_clear' : act);
  if (act === 'fcStart') return fcStart();
  if (act === 'zoneClear') return confirmBox('Clear the footprint?', 'The 10 m circle around the storage spot is used again.', () => ask('zone', null));
  if (act === 'walkStorage') return walk('storage', null, 'Stand where the stash goes', 'Set storage here');
  if (act === 'walkGarage') return walk('garage', null, 'Stand where cars come out, facing their way', 'Set garage here');
  if (act === 'evict') return confirmBox(`Evict ${S.cur.owner}?`, 'They lose the place and its keys. What\'s in storage stays.', () => ask('evict'));
  if (act === 'delete') return confirmBox(`Delete ${S.cur.name}?`, 'Its doors go back to the game, its E spots are removed and its storage is lost. This can\'t be undone.', () => ask('delete'));
});
$('#search').addEventListener('input', (e) => { S.q = e.target.value; renderList(); });
$('#newBtn').onclick = () => { S.creating = true; S.cur = null; S.step = 1; render(); setTimeout(() => $('#f_name') && $('#f_name').focus(), 30); };
$('#closeBtn').onclick = () => post('close');
$('#walkBtn').onclick = () => {
  if (S.step === 2 && S.pick) return walk('door_add', { ids: S.picks, label: S.label }, `Stand where people press E for ${S.label || 'this door'}`, 'Add the door here', `Door ${S.pick}`);
  if (S.step === 3 && S.cur) return fcStart();
  if (S.step === 4 && S.cur) return walk('storage', null, 'Stand where the stash goes', 'Set storage here');
  if (S.step === 5 && S.cur) return walk('garage', null, 'Stand where cars come out, facing their way', 'Set garage here');
  walk(null, null, 'Walk around', 'Nothing to set', 'At a door, press H, then Find doors near me.');
};
document.addEventListener('keydown', (ev) => {
  if (ev.key === 'Escape' && S.open && !S.walking && !S.fc) { ev.preventDefault(); if (!$('#modal').classList.contains('hidden')) $('#modal').classList.add('hidden'); else post('close'); }
});

// ---------- from the game ----------
addEventListener('message', (ev) => {
  const m = ev.data || {}; const d = m.data;
  if (m.action === 'typed') { handedKeys(d, () => { if (!S.walking) post('close'); }); return; }
  if (m.action === 'open') { S.open = true; showWalk(false); render(); }
  else if (m.action === 'close') { S.open = false; $('#panel').classList.add('hidden'); $('#walk').classList.add('hidden'); $('#modal').classList.add('hidden'); }
  else if (m.action === 'walk') { showWalk(!!d); if (!d) renderWiz(); }
  else if (m.action === 'fc') { fcShow(d); if (!d) fcLines([]); }
  else if (m.action === 'fcpts') { fcLines(d); }
  else if (m.action === 'list') {
    if (!d) return;
    if (d.i === 1) S.pieces = [];
    S.pieces[d.i - 1] = arr(d.list);
    if (S.pieces.filter(Boolean).length < d.n) return;
    S.list = [].concat(...S.pieces); S.pieces = [];
    renderList();
  } else if (m.action === 'prop') {
    const was = S.cur && S.cur.id;
    if (!d) { S.cur = null; render(); return; }
    d.doors = arr(d.doors); d.check = d.check || {};
    S.cur = d; S.creating = false;
    if (was !== d.id) { S.paste = ''; S.ids = []; S.pick = null; S.picks = []; S.label = ''; if (S.step === 1 && d.check.details && !d.doors.length) S.step = 2; }
    // a door just added: clear the paste box
    if (S.pick && d.doors.some((x) => arr(x.ids).includes(S.pick) || x.id === S.pick)) { S.paste = ''; S.ids = []; S.pick = null; S.picks = []; S.label = ''; }
    if (S.walking) showWalk(true);
    const focused = document.activeElement && document.activeElement.id;
    render();
    if (focused && $('#' + focused)) $('#' + focused).focus();
  }
});

// ---------- keys handed over by the game ----------
// A page can hold the screen and still lose the keyboard. The game side then reads the keys
// and sends them here as "typed"; they are used only when the browser itself got no key
// press in the last moment (so nothing is typed twice).
let lastNativeKey = -1e9;
document.addEventListener('keydown', (e) => { if (e.isTrusted) lastNativeKey = performance.now(); }, true);
function typeInto(el, put, back) {
  const isNum = el.type === 'number';
  if (isNum) { el.value = back ? el.value.slice(0, -1) : el.value + put; }
  else {
    let from = el.selectionStart ?? el.value.length, to = el.selectionEnd ?? el.value.length;
    if (back && from === to) from = Math.max(0, from - 1);
    if (put && el.maxLength > 0 && el.value.length - (to - from) + put.length > el.maxLength) return;
    el.setRangeText(put, from, to, 'end');
  }
  el.dispatchEvent(new Event('input', { bubbles: true }));
}
function handedKeys(d, onEscape) {
  const at = performance.now();
  setTimeout(() => {
    if (lastNativeKey >= at - 150) return; // the browser had these keys itself
    const el = document.activeElement;
    const field = el && (el.tagName === 'INPUT' || el.tagName === 'TEXTAREA') ? el : null;
    for (const c of String((d && d.text) || '')) {
      if (c === '\x1b') { onEscape && onEscape(); return; }
      if (!field) continue;
      if (c === '\b') typeInto(field, '', true);
      else if (c === '\r' || c === '\n') field.dispatchEvent(new KeyboardEvent('keydown', { key: 'Enter', bubbles: true }));
      else if (c >= ' ') typeInto(field, c, false);
    }
    if (field && field.type !== 'number') for (const k of (d && Array.isArray(d.keys) ? d.keys : [])) {
      const p = { left: field.selectionStart - 1, right: field.selectionEnd + 1, home: 0, end: field.value.length }[k];
      if (p !== undefined) { const q = Math.max(0, Math.min(field.value.length, p)); field.setSelectionRange(q, q); }
      else if (k === 'delete') { const s = field.selectionStart, e2 = field.selectionEnd; field.setRangeText('', s, e2 > s ? e2 : Math.min(field.value.length, s + 1), 'end'); field.dispatchEvent(new Event('input', { bubbles: true })); }
    }
  }, 60);
}

// ---------- footprint freecam ----------
const FCK = { w: 'w', a: 'a', s: 's', d: 'd', q: 'q', e: 'e', shift: 'shift' };
let fcKeys = {}, fcDrag = null, fcLook = { dx: 0, dy: 0 }, fcLookT = null;
function fcStart() { post('fc_start'); }
function fcShow(d) {
  S.fc = !!d;
  $('#fc').classList.toggle('hidden', !d);
  if (d) {
    $('#panel').classList.add('hidden'); $('#walk').classList.add('hidden');
    $('#fcName').textContent = S.cur ? S.cur.name : 'Footprint';
    $('#fcCount').textContent = `${d.n || 0} corner${d.n === 1 ? '' : 's'}`;
    $('#fcFloor').textContent = d.floor != null ? `Floor at ${d.floor.toFixed(1)} m · ceiling ${d.ceil.toFixed(1)} m (${d.high} m high)` : 'Click the first corner';
    $('#fcArea').textContent = d.area != null ? `Area ${d.area} m²` : '';
  } else { fcKeys = {}; fcDrag = null; }
}
function fcSendKeys() { post('fc_keys', fcKeys); }
function fcKeyName(ev) { const k = ev.key.length === 1 ? ev.key.toLowerCase() : ev.key.toLowerCase(); return FCK[k] || null; }
document.addEventListener('keydown', (ev) => {
  if (!S.fc) return;
  ev.preventDefault(); ev.stopPropagation();
  const k = fcKeyName(ev);
  if (k) { if (!fcKeys[k]) { fcKeys[k] = true; fcSendKeys(); } return; }
  if (ev.repeat) return;
  const map = { backspace: 'back', delete: 'back', pageup: 'up', pagedown: 'down', enter: 'save', escape: 'leave', home: 'floorup', end: 'floordown', ']': 'floorup', '[': 'floordown' };
  let a = map[ev.key.toLowerCase()];
  if (ev.shiftKey && a === 'floorup') a = 'storeyup';
  if (ev.shiftKey && a === 'floordown') a = 'storeydown';
  if (a) post('fc_key', { k: a });
}, true);
document.addEventListener('keyup', (ev) => {
  if (!S.fc) return;
  const k = fcKeyName(ev);
  if (k && fcKeys[k]) { fcKeys[k] = false; fcSendKeys(); }
}, true);
const fcEl = document.getElementById('fc');
fcEl.addEventListener('contextmenu', (ev) => ev.preventDefault());
fcEl.addEventListener('mousedown', (ev) => {
  if (ev.target.closest('.fc-card')) return;
  if (ev.button === 2) { fcDrag = { x: ev.clientX, y: ev.clientY }; return; }
  if (ev.button === 0) post('fc_click', { u: ev.clientX / innerWidth, v: ev.clientY / innerHeight, aspect: innerWidth / innerHeight });
});
addEventListener('mouseup', (ev) => { if (ev.button === 2) fcDrag = null; });
addEventListener('mousemove', (ev) => {
  if (!S.fc || !fcDrag) return;
  fcLook.dx += ev.clientX - fcDrag.x; fcLook.dy += ev.clientY - fcDrag.y;
  fcDrag = { x: ev.clientX, y: ev.clientY };
  if (!fcLookT) fcLookT = setTimeout(() => { fcLookT = null; const d = fcLook; fcLook = { dx: 0, dy: 0 }; if (d.dx || d.dy) post('fc_look', d); }, 33);
});
document.querySelectorAll('[data-fc]').forEach((b) => b.addEventListener('click', () => post('fc_key', { k: b.dataset.fc })));

// The footprint's outline: corners projected by the game (x and y in camera-height units).
function fcLines(pts) {
  const poly = document.getElementById('fcPoly'), open = document.getElementById('fcOpen');
  if (!poly || !open) return;
  const list = Array.isArray(pts) ? pts : [];
  const asp = innerWidth / innerHeight;
  const xy = list.filter(Boolean).map(([x, y]) => `${((x / asp + 1) / 2 * innerWidth).toFixed(1)},${((1 - y) / 2 * innerHeight).toFixed(1)}`);
  const whole = xy.length === list.length; // a corner behind the camera breaks the shape: lines only
  if (xy.length >= 3 && whole) { poly.setAttribute('points', xy.join(' ')); open.setAttribute('points', ''); }
  else { poly.setAttribute('points', ''); open.setAttribute('points', xy.join(' ')); }
}
