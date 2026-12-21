/* HEADKNOCKA-HOUSING (c) 2026 HEADKNOCKA Scripts (Gutta). Licensed under the HEADKNOCKA Scripts License: see LICENSE. Not to be shared or re-released. */
// HEADKNOCKA-HOUSING: Manage property page (home, furniture shop, storage, lights, maid, cleaner)
// and the Decorate overlay. manage_client.luau sends mg_* messages; this posts mg_* back.
(() => {
  const $m = (s) => document.querySelector(s);
  const post = (name, body) => fetch(`/${name}`, { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify(body || {}) }).then((r) => r.json()).catch(() => null);
  const esc = (s) => String(s ?? '').replace(/[&<>"']/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));
  const arr = (v) => (Array.isArray(v) ? v : v && typeof v === 'object' ? Object.values(v) : []);
  const money = (n) => '$' + Math.round(n || 0).toLocaleString('en-US');
  const I = {
    sofa: 'M4 11V8a2 2 0 0 1 2-2h12a2 2 0 0 1 2 2v3M2 13a2 2 0 0 1 4 0v2h12v-2a2 2 0 0 1 4 0v5H2zM4 18v2M20 18v2',
    bag: 'M5 8h14l-1 13H6zM9 8V6a3 3 0 0 1 6 0v2',
    box: 'M3 7l9-4 9 4v10l-9 4-9-4zM3 7l9 4 9-4M12 11v10',
    broom: 'M14 4l6 6M4 20l9.5-9.5M15 3l2 2M19 7l2 2M6 14l4 4',
    maid: 'M12 3a3 3 0 1 1 0 6 3 3 0 0 1 0-6zM6 21v-4a6 6 0 0 1 12 0v4M9 14l3 3 3-3',
    bulb: 'M9 18h6M10 21h4M12 3a6 6 0 0 0-4 10.5c.7.7 1 1.5 1 2.5h6c0-1 .3-1.8 1-2.5A6 6 0 0 0 12 3z',
    shirt: 'M8 3l4 2 4-2 5 4-3 3-2-1v12H8V9l-2 1-3-3z',
    key: 'M8 15a4 4 0 1 1 3.5-6h9.5v3h-2v2h-3v-2h-4.5A4 4 0 0 1 8 15z',
    pen: 'M4 20h4L19 9l-4-4L4 16zM14 6l4 4',
    door: 'M6 21V3h12v18M3 21h18M14 12h.01',
    out: 'M3 12h13M12 7l5 5-5 5M20 4v20',
    x: 'M6 6l12 12M18 6L6 18',
    back: 'M15 6l-6 6 6 6',
    search: 'M11 4a7 7 0 1 0 0 14 7 7 0 0 0 0-14zM20 20l-4-4',
    bed: 'M3 18V7M3 14h18v4M21 14v-2a3 3 0 0 0-3-3h-7v5M7 11a1.5 1.5 0 1 0 0-.1',
    chair: 'M7 3v10h10V3M5 13h14M7 13v8M17 13v8',
    plant: 'M12 21v-8M12 13c0-4 3-6 7-6 0 4-3 6-7 6zM12 15c0-3-2-5-6-5 0 3 2 5 6 5M8 21h8',
    tv: 'M3 5h18v11H3zM8 20h8',
    gym: 'M4 10v4M7 8v8M17 8v8M20 10v4M7 12h10',
    tree: 'M12 3l6 8h-4l4 6H6l4-6H6zM12 17v4',
    table: 'M3 9h18M5 9v10M19 9v10M3 9l2-4h14l2 4',
    rug: 'M4 6h16v12H4zM4 9h16M4 15h16',
    pic: 'M4 5h16v14H4zM4 15l5-5 4 4 3-3 4 4',
    copy: 'M9 9h11v11H9zM5 15H4V4h11v1',
    coin: 'M12 3a9 9 0 1 0 0 18 9 9 0 0 0 0-18zM14.5 9.5c-.5-1-1.5-1.5-2.5-1.5-1.5 0-2.5.8-2.5 2s1 1.6 2.5 2 2.5.8 2.5 2-1 2-2.5 2c-1 0-2-.5-2.5-1.5M12 6.5v1.5M12 16v1.5',
    check: 'M5 12l5 5 9-10',
    clock: 'M12 3a9 9 0 1 0 0 18 9 9 0 0 0 0-18zM12 7v5l3 2',
  };
  // an icon for a piece by its name, else its room's
  const iconFor = (name, room) => {
    const n = String(name || '').toLowerCase();
    const rules = [[/lamp|light|lantern|candle|chandelier/, 'bulb'], [/bed|mattress|crib/, 'bed'], [/sofa|couch|armchair|loveseat|recliner/, 'sofa'],
      [/table|desk|counter|bar /, 'table'], [/chair|stool|seat|bench/, 'chair'], [/tv|screen|monitor|speaker|console|pc|computer/, 'tv'],
      [/plant|tree|flower|bush|cactus|vase/, 'plant'], [/rug|carpet|mat/, 'rug'], [/picture|painting|frame|poster|art/, 'pic'],
      [/weight|treadmill|bike|gym|bag/, 'gym'], [/shelf|cabinet|wardrobe|drawer|dresser|box|crate|safe|fridge/, 'box']];
    for (const [re, k] of rules) if (re.test(n)) return k;
    return ROOM_ICON[room] || 'box';
  };
  const svg = (k, cls = 'ic') => `<svg class="${cls}" viewBox="0 0 24 24" aria-hidden="true"><path d="${I[k] || I.box}"/></svg>`;
  const ROOM_ICON = { living: 'sofa', bedroom: 'bed', kitchen: 'chair', office: 'tv', lighting: 'bulb', decor: 'plant', storage: 'box', outdoor: 'tree', gym: 'gym' };

  const M = { house: null, view: 'home', cat: 'living', q: '', pick: null, qty: 1, cat_: null, scan: null, scanSel: {}, decor: false, panel: false, hud: null, hour: 9, rename: false };

  // the catalog ships with the page (furniture.json); the cleaner's part names too (partnames.json)
  let CAT = { rooms: [], items: [] }; let NAMES = {};
  fetch('furniture.json').then((r) => r.json()).then((d) => { CAT = d; CAT.byId = {}; CAT.items.forEach((x) => (CAT.byId[x.id] = x)); if (M.view === 'shop') render(); }).catch(() => {});
  fetch('partnames.json').then((r) => r.json()).then((d) => (NAMES = d || {})).catch(() => {});

  // ---------- markup ----------
  document.body.insertAdjacentHTML('beforeend', `
<section id="mg" class="hidden" aria-label="Manage property">
  <header class="head">
    <div class="titles"><span class="lbl" id="mgTag"></span><span class="chrome big" id="mgName"></span><span class="sub" id="mgSub"></span></div>
    <div class="crumbs" id="mgCrumbs"></div>
    <button class="btn" id="mgClose">${svg('x')} Close</button>
  </header>
  <div class="view" id="mgView"></div>
</section>
<section id="mgDecor" class="hidden" aria-label="Decorate">
  <svg id="mgGizmo"></svg>
  <div class="pill"><span class="dot"></span><span id="mgDecName">DECORATING</span><small id="mgDecCount"></small></div>
  <div class="keys">
    <span class="lbl">CONTROLS</span>
    <span><span class="key cy">G</span> pick up / put down</span>
    <span><span class="key">Z</span> <span class="key">X</span> turn 15° (<span class="key">Shift</span> 1°)</span>
    <span><span class="key">PgUp</span> <span class="key">PgDn</span> higher / lower</span>
    <span><span class="key">⌫</span> back to storage</span>
    <span><span class="key">H</span> panel: storage, fine tune, done</span>
  </div>
  <div class="now" id="mgNow"></div>
</section>
<section id="mgSide" class="hidden" aria-label="Decorate panel"></section>
<section id="mgPick" class="hidden" aria-label="Point and remove">
  <div class="pill"><span class="dot"></span><span>CLEAN UP · POINT AND REMOVE</span><small id="mgPickN"></small></div>
  <div class="keys">
    <span class="lbl">CONTROLS</span>
    <span><span class="key cy">G</span> remove what you look at</span>
    <span><span class="key">Q</span> next thing near the aim</span>
    <span><span class="key">F</span> remove everything small here</span>
    <span><span class="key">R</span> remove every one like it</span>
    <span><span class="key">Z</span> put the last back</span>
    <span><span class="key">Tab</span> cursor on / off (then click things)</span>
    <span><span class="key">⌫</span> done</span>
  </div>
  <div class="now" id="mgPickNow"></div>
  <div class="aim" id="mgPickAim"></div>
</section>
<section id="mgLook" class="hidden" aria-label="Preview">
  <div class="drag" id="mgDrag"></div>
  <div class="bar2">
    <button class="btn sq" data-look="back" aria-label="Back to the shop">${svg('back')}</button>
    <div class="nm2"><span class="lbl">PREVIEW</span><b id="mgLookName"></b></div>
    <span class="chrome pr2" id="mgLookPrice"></span>
    <div class="ctl">
      <button class="btn sq" data-look="l" aria-label="Turn left">↺</button>
      <button class="btn sq" data-look="r" aria-label="Turn right">↻</button>
      <button class="btn sq" data-look="in" aria-label="Closer">+</button>
      <button class="btn sq" data-look="out" aria-label="Further">−</button>
      <button class="btn sq" data-look="up" aria-label="Higher">▲</button>
      <button class="btn sq" data-look="dn" aria-label="Lower">▼</button>
    </div>
    <button class="btn" data-look="try">Try in room</button>
    <button class="grad big-btn" data-look="buy">Buy</button>
  </div>
  <span class="hint">Drag to look around it · scroll to zoom</span>
</section>`);

  // ---------- helpers ----------
  const H = () => M.house || {};
  const ask = (what, a) => post('mg_do', { what, a });
  const crumbs = () => {
    const v = [['home', 'Overview'], ['shop', 'Shop'], ['storage', 'Furniture'], ['lights', 'Lights'], ['maid', 'Maid'], ['clean', 'Clean up']];
    $m('#mgCrumbs').innerHTML = v.map(([k, n]) => `<button class="chip ${M.view === k ? 'on' : ''}" data-v="${k}">${n}</button>`).join('');
  };
  const goto = (v) => { M.view = v; if (v === 'clean' && !M.scan) scan(); render(); };

  // ---------- views ----------
  function home() {
    const h = H(); const lamps = arr(h.placed).filter((f) => f.l); const on = lamps.filter((f) => f.on).length;
    const stockN = arr(h.stock).reduce((a, s) => a + s.c, 0);
    const maid = h.maid || {};
    const maidLine = maid.busy ? `${esc(maid.name || 'Maid')} is cleaning now` : maid.plan === 'daily' ? `Daily · next ${esc(maid.next || '')}` : maid.plan === 'live' ? 'Live-in maid' : 'Not hired';
    return `<div class="mg-col" style="flex:1.6">
      <div class="tiles">
        <button class="tile grad" data-go="decorate">${svg('sofa')}<b>Decorate</b><span>Place, move and turn furniture</span></button>
        <button class="tile" data-v="shop"><span style="color:var(--cy)">${svg('bag')}</span><b>Furniture shop</b><span>Bought pieces go to storage</span></button>
        <button class="tile" data-v="storage"><span style="color:var(--pu)">${svg('box')}</span><b>Furniture</b><span>${arr(h.placed).length} placed · ${stockN} in storage</span></button>
        <button class="tile" data-v="clean"><span style="color:var(--pk)">${svg('broom')}</span><b>Clean up room</b><span>${h.hides ? h.hides + ' game pieces cleared' : "Clear the game's own clutter"}</span></button>
        <button class="tile" data-v="maid"><span style="color:var(--ok)">${svg('maid')}</span><b>Maid service</b><span>${maidLine}</span></button>
        <button class="tile" data-v="lights"><span style="color:#ffd166">${svg('bulb')}</span><b>Lights</b><span>${lamps.length ? `${lamps.length} lamps · ${on} on` : 'Buy lamps in the shop'}</span></button>
      </div>
      <span class="lbl">SPOTS AND SETTINGS</span>
      <div class="rows2">
        ${h.owner ? `<button class="rowbtn" data-a="spot:storage">${svg('box')}Move storage here<em>${h.storageSpot ? 'set' : 'not set'}</em></button>
        <button class="rowbtn" data-a="spot:wardrobe">${svg('shirt')}Put the wardrobe here<em>${h.wardrobeSpot ? 'set' : 'not set'}</em></button>
        <button class="rowbtn" data-a="spot:spawn">${svg('bed')}Wake up here (spawn screen)<em>${h.spawnSpot ? 'set' : 'not set'}</em></button>
        <button class="rowbtn" data-a="keys">${svg('key')}Keys<em>${h.keys} given</em></button>
        <button class="rowbtn" data-a="rename">${svg('pen')}Rename<em>${esc(h.name)}</em></button>
        <button class="rowbtn" data-a="lockall">${svg('door')}${h.locked > 0 ? 'Unlock every door' : 'Lock every door'}<em>${h.locked} of ${h.doors} locked</em></button>
        <button class="rowbtn" data-a="keydecor">${svg('key')}Key holders may decorate<em>${h.keyDecor ? 'yes' : 'no'}</em></button>
        <button class="rowbtn danger" data-a="sellhouse">${svg('out')}${h.mode === 'rent' ? 'Move out' : 'Sell'}<em>${h.mode === 'rent' ? 'rent stops' : money(h.sellBack) + ' back'}</em></button>` : `<span class="note">You hold a key here: you can decorate. The rest is the owner's.</span>`}
      </div>
      ${M.rename ? `<div class="card" style="display:flex;gap:10px"><input id="mgRename" class="field" maxlength="32" value="${esc(h.name)}"><button class="grad big-btn" style="padding:0 20px" data-a="renameok">Save</button></div>` : ''}
    </div>
    <div class="mg-col" style="flex:1">
      <div class="card mg-col"><span class="lbl">AT A GLANCE</span>
        <div class="stats">
          <div class="stat"><span class="lbl">FURNITURE</span><span class="chrome">${arr(h.placed).length} / ${h.max}</span><small>placed in this house</small></div>
          <div class="stat"><span class="lbl">VALUE</span><span class="chrome">${money(h.value)}</span><small>furniture you own here</small></div>
          <div class="stat"><span class="lbl">STORAGE</span><span class="chrome">${h.storage || 0} kg</span><small>the stash in this house</small></div>
          <div class="stat"><span class="lbl">CLEAN</span><span class="chrome">${h.clean}%</span><small>${h.cleanAt ? 'cleaned ' + esc(h.cleanAt) : 'not cleaned yet'}</small></div>
        </div>
      </div>
      <div class="card note"><b>Bank:</b> ${esc(h.bank)}<br>Open this with <b>Alt</b> at your front door, or <b>/decorate</b> inside. Selling the house sells placed furniture back for half.</div>
    </div>`;
  }

  function shop() {
    const rooms = CAT.rooms || []; const all = CAT.items || [];
    const q = M.q.trim().toLowerCase();
    const sorts = { name: (a, b) => a.name.localeCompare(b.name, 'en', { numeric: true }), low: (a, b) => a.price - b.price || a.name.localeCompare(b.name), high: (a, b) => b.price - a.price || a.name.localeCompare(b.name) };
    const list = all.filter((x) => (q ? x.name.toLowerCase().includes(q) : x.room === M.cat)).sort(sorts[M.sort || 'name']);
    const sel = M.pick && CAT.byId && CAT.byId[M.pick];
    const have = (id) => ({ stock: (arr(H().stock).find((s) => s.i === id) || {}).c || 0, placed: arr(H().placed).filter((f) => f.i === id).length });
    return `<nav class="cats">${rooms.map((r) => `<button class="cat ${!q && M.cat === r.id ? 'on' : ''}" data-cat="${r.id}">${esc(r.name)}<small>${all.filter((x) => x.room === r.id).length}</small></button>`).join('')}</nav>
    <div class="mg-col" style="flex:1">
      <div class="shopbar"><input id="mgQ" class="field" placeholder="Search sofas, beds, lamps…" value="${esc(M.q)}" autocomplete="off">
        <span class="lbl" style="white-space:nowrap">${list.length} PIECES</span>
        ${[['name', 'A–Z'], ['low', 'Price ↑'], ['high', 'Price ↓']].map(([k, n]) => `<button class="chip ${(M.sort || 'name') === k ? 'on' : ''}" data-sort="${k}">${n}</button>`).join('')}</div>
      <div class="grid">${list.slice(0, 240).map((x) => { const h = have(x.id); return `<button class="item ${M.pick === x.id ? 'on' : ''}" data-pick="${x.id}"><div class="art">${svg(iconFor(x.name, x.room))}${x.light ? '<i class="tag lit">LIGHT</i>' : ''}${h.stock + h.placed ? `<i class="tag own">${h.stock + h.placed} OWNED</i>` : ''}</div><span class="nm">${esc(x.name)}</span><span class="pr">${money(x.price)}</span></button>`; }).join('') || '<span class="empty">Nothing by that name.</span>'}</div>
      <div class="foot"><span>Up to <b>${H().max} pieces</b> placed per house</span><span>Sells back for <b>half</b></span><span>Paid from your bank</span><span style="margin-left:auto">Bank ${esc(H().bank)}</span></div>
    </div>
    <aside class="buybox card">${sel ? `
      <button class="art" data-a="look" aria-label="Preview ${esc(sel.name)}">${svg(iconFor(sel.name, sel.room))}<small>Click to preview</small></button>
      <span class="chrome" style="font-size:30px;line-height:1">${esc(sel.name.toUpperCase())}</span>
      <div class="owned"><span><b>${have(sel.id).stock}</b> in storage</span><span><b>${have(sel.id).placed}</b> placed</span><span class="mono-sm" style="margin-left:auto">${esc(sel.src || '')}</span></div>
      <span class="note">${sel.light ? '<b>Lights up</b> (switch it in Lights). ' : ''}Goes to this house's furniture storage, then place it with Decorate.</span>
      <div class="qty" style="margin-top:auto"><span class="lbl">QTY</span><button class="btn" data-qty="-1" aria-label="One less">−</button><b style="font-size:18px">${M.qty}</b><button class="btn" data-qty="1" aria-label="One more">+</button><span class="chrome" style="margin-left:auto;font-size:32px">${money(sel.price * M.qty)}</span></div>
      <div style="display:flex;gap:10px"><button class="btn" style="flex:1;height:48px" data-a="look">${svg('search')} Preview</button><button class="btn" style="flex:1;height:48px" data-a="try">Try in room</button></div>
      <div style="display:flex;gap:10px"><button class="btn" style="flex:1;height:48px" data-a="buy">Buy</button><button class="grad big-btn" style="flex:1;height:48px" data-a="buyplace">Buy &amp; place now</button></div>` : '<span class="empty">Pick a piece, then Preview to see it in front of you, or Try in room to place it where you look before buying.</span>'}
    </aside>`;
  }

  function storage() {
    const h = H();
    const q = (M.fq || '').trim().toLowerCase();
    const hit = (n) => !q || String(n).toLowerCase().includes(q);
    const placed = arr(h.placed).filter((f) => hit(f.n)); const stock = arr(h.stock).filter((s) => hit(s.n));
    const stockN = arr(h.stock).reduce((a, s) => a + s.c, 0);
    return `<div class="mg-col" style="flex:1.15">
      <div class="shopbar"><input id="mgFQ" class="field" placeholder="Find a piece you own…" value="${esc(M.fq || '')}" autocomplete="off">
        <span class="pill2"><b>${arr(h.placed).length}</b> / ${h.max} placed</span><span class="pill2"><b>${stockN}</b> in storage</span><span class="pill2"><b>${money(h.value)}</b> value</span></div>
      <span class="lbl">IN STORAGE · NOT PLACED</span>
      <div class="tgrid">${stock.map((s) => `<div class="titem"><div class="art">${svg(iconFor(s.n))}<i class="tag own">× ${s.c}</i></div>
        <span class="nm">${esc(s.n)}</span><span class="sub">${money(s.p)} each</span>
        <div class="acts"><button class="grad big-btn sm" data-hold="${s.i}" data-n="${esc(s.n)}">Place</button>${h.owner ? `<button class="btn sm ico danger" title="Sell one for ${money(s.p / 2)}" data-sellstock="${s.i}">${svg('coin')}</button>` : ''}</div></div>`).join('') || `<span class="empty">${q ? 'Nothing in storage by that name.' : 'Nothing in storage. Buy furniture in the shop.'}</span>`}</div>
    </div>
    <div class="mg-col" style="flex:1">
      <span class="lbl">PLACED IN THE HOUSE · ${arr(h.placed).length} / ${h.max}</span>
      <div class="list2 tight">${placed.map((f) => `<div class="li"><span class="lico">${svg(iconFor(f.n))}</span><div class="grow"><b>${esc(f.n)}</b><span class="sub">${f.l ? (f.on ? 'light on · ' : 'light off · ') : ''}turned ${Math.round(f.h || 0)}°</span></div>
        <button class="btn sm ico" title="Copy it" data-dup="${f.id}">${svg('copy')}</button><button class="btn sm ico" title="To storage" data-store="${f.id}">${svg('box')}</button>${h.owner ? `<button class="btn sm ico danger" title="Sell it" data-sell="${f.id}">${svg('coin')}</button>` : ''}</div>`).join('') || `<span class="empty">${q ? 'Nothing placed by that name.' : 'Nothing placed yet. Decorate to put pieces in.'}</span>`}
      </div>
    </div>`;
  }

  const LCOL = [['warm', '#ffce96'], ['white', '#fffff5'], ['cool', '#aacdff'], ['red', '#ff3232'], ['pink', '#ff50b4'], ['purple', '#a05aff'], ['blue', '#326eff'], ['cyan', '#36d6ff'], ['green', '#46ff8c'], ['orange', '#ff8c28']];
  function lights() {
    const lamps = arr(H().placed).filter((f) => f.l);
    return `<div class="mg-col" style="flex:1"><div style="display:flex;gap:10px;align-items:center"><span class="lbl" style="margin-right:auto">LIGHTS IN THIS HOUSE · ${lamps.length}</span>
      <button class="btn" data-light="all:1">All on</button><button class="btn" data-light="all:0">All off</button><button class="grad big-btn" style="height:42px;padding:0 16px" data-a="addsw">+ Light switch</button></div>
      <div class="list2">${lamps.map((f) => `<div class="li lamp"><span style="color:${(LCOL.find((c) => c[0] === f.col) || LCOL[0])[1]}">${svg('bulb')}</span>
        <div class="grow"><b>${esc(f.n)}</b><span class="sub">${f.on ? 'on' : 'off'} · ${['', 'dim', 'normal', 'bright'][f.bri || 2]}</span></div>
        <div class="sw">${LCOL.map(([k, c]) => `<button class="dotc ${(f.col || 'warm') === k ? 'on' : ''}" style="background:${c}" aria-label="${k}" data-lcol="${f.id}:${k}"></button>`).join('')}</div>
        <div class="bri">${[1, 2, 3].map((b) => `<button class="chip ${(f.bri || 2) === b ? 'on' : ''}" data-lbri="${f.id}:${b}">${['', 'Dim', 'Normal', 'Bright'][b]}</button>`).join('')}</div>
        ${f.sw ? `<button class="btn sm danger" data-store="${f.id}">Remove</button>` : ''}
        <button class="toggle ${f.on ? 'on' : ''}" aria-label="Switch ${esc(f.n)}" data-light="${f.id}:${f.on ? 0 : 1}"></button></div>`).join('') || '<span class="empty">No lights yet. Lamps from the shop light up, or add a light switch to one of the house\'s own fixtures.</span>'}</div></div>
      <div class="card note" style="width:380px;align-self:flex-start"><b>Hold Alt</b> and look at a lamp or a light switch to turn it on or off, or change its colour and brightness.<br><br><b>+ Light switch</b> puts a light where you look (a ceiling fan, a wall light) that you can switch and colour. The game's own fixtures keep their own glow: it can't be turned off yet.</div>`;
  }

  function maid() {
    const h = H(); const m = h.maid || {}; const p = h.prices || {};
    const pick = M.plan || m.plan || 'daily';
    const plan = (k, name, meta, price) => `<button class="plan ${pick === k ? 'on' : ''}" data-plan="${k}"><span class="dot"></span><span><b>${name}</b><small>${meta}</small></span><span class="pr">${price}</span></button>`;
    const hours = [7, 9, 13, 18];
    return `<div class="mg-col" style="flex:1">
      <span class="lbl">PICK A PLAN</span>
      ${plan('once', 'One-time clean', 'She comes in a moment', money(p.once))}
      ${plan('daily', 'Daily maid', 'Every day at the time you pick · paid each visit', money(p.daily) + '/day')}
      ${plan('live', 'Live-in maid', 'Cleans three times a day · paid by the week', money(p.live) + '/wk')}
      <span class="lbl">COMES AT</span>
      <div style="display:flex;gap:8px">${hours.map((x) => `<button class="chip ${M.hour === x ? 'on' : ''}" data-hour="${x}">${x % 12 || 12}:00 ${x < 12 ? 'AM' : 'PM'}</button>`).join('')}</div>
      <div style="display:flex;gap:10px;margin-top:auto">
        <button class="btn" style="flex:1;height:52px" data-maid="once">Clean now · ${money(p.once)}</button>
        ${pick === 'live' ? `<button class="grad big-btn" style="flex:1;height:52px" data-maid="live">Hire live-in · ${money(p.live)} a week</button>` : `<button class="grad big-btn" style="flex:1;height:52px" data-maid="daily">Hire daily · ${money(p.daily)} a day</button>`}
        ${m.plan && m.plan !== 'once' ? '<button class="btn danger" style="height:52px" data-maid="cancel">Stop visits</button>' : ''}
      </div></div>
    <div class="mg-col" style="flex:1">
      <div class="card mg-col maidcard">
        <div style="display:flex;align-items:center;gap:14px">
          <span class="avatar grad">${esc((m.name || 'M').slice(0, 1))}</span>
          <div style="flex:1;min-width:0"><span class="lbl">${m.busy ? 'CLEANING NOW' : m.coming != null ? 'ON HER WAY' : m.plan === 'daily' ? 'DAILY MAID' : m.plan === 'live' ? 'LIVE-IN MAID' : 'NO MAID HIRED'}</span>
            <b style="font-size:20px;display:block">${m.busy ? esc(m.name || 'The maid') + ' is cleaning' : m.coming != null ? esc(m.name || 'Your maid') + ' arrives in ' + Math.max(1, Math.ceil(m.coming)) + ' s' : m.plan ? 'Next visit ' + esc(m.next || 'soon') : 'Hire one, or call one for a single clean'}</b></div></div>
        <div><div style="display:flex;justify-content:space-between"><span class="sub">How clean the house is</span><b>${h.clean}%</b></div>
          <div class="bar" style="margin-top:8px"><i style="width:${h.clean}%"></i></div>
          <span class="sub" style="font-size:12px">${h.cleanAt ? 'Last cleaned ' + esc(h.cleanAt) : 'Not cleaned yet'} · it gets dirtier every day</span></div>
        ${m.busy ? '<div style="display:flex;gap:8px"><button class="btn" data-a="tip">Tip $50</button><button class="btn" data-maid="home">Send her home</button></div>' : ''}
      </div>
      <div class="card mg-col"><span class="lbl">WHAT SHE DOES</span>
        <div class="checks">${['Comes in the front door, about 20 s after you call her', 'Goes from piece to piece through the house', 'Puts back anything the game knocked out of place', 'Brings the house back to 100% clean', 'Texts you when she leaves'].map((t) => `<span>${svg('check')}${t}</span>`).join('')}</div>
        <span class="sub" style="font-size:12px">A daily maid is paid each visit; if you're away, when you're back.</span></div>
    </div>`;
  }

  function clean() {
    const s = M.scan;
    if (!s) return '<span class="empty">Looking at what the game put in this house…</span>';
    if (!s.ok && !s.missing) return `<div class="card note" style="flex:1"><b>Couldn't read the room just now.</b><br>Stand inside the house and look again.<br><span class="mono-sm">${esc(s.why || '')}</span><br><button class="grad big-btn" style="height:40px;margin-top:10px;padding:0 18px" data-clean="rescan">Look again</button></div>`;
    if (!s.ok) return `<div class="card note" style="flex:1"><b>Clean up room needs a newer FasterMP.</b><br>It hides the game's own furniture and clutter in this house for everyone, so you start from an empty room. This server or your game doesn't have the two engine calls it uses yet (world.parts and world.hide). Buying and placing furniture works without them.<br><span class="mono-sm">${esc(s.why || '')}</span></div>`;
    const all = M.cleanAll;
    const list = arr(s.list).filter((g) => all || g.kind === 15).sort((a, b) => arr(b.at).length - arr(a.at).length);
    const n = list.filter((g) => M.scanSel[g.m]).reduce((a, g) => a + (g.n || arr(g.at).length), 0);
    const hidden = arr(H().hidden);
    const nm = (m) => esc(NAMES[m] || 'Piece ' + m.slice(2, 10));
    return `<div class="mg-col" style="flex:1.4">
      <div style="display:flex;gap:8px;align-items:center;flex-wrap:wrap">
        <button class="grad big-btn" style="height:44px;padding:0 18px" data-clean="pick">Point and remove</button>
        <span class="lbl" style="margin-left:8px;margin-right:auto">OR TICK FROM THE LIST · ${list.length} KINDS</span>
        <button class="chip ${all ? '' : 'on'}" data-clean="objects">Furniture &amp; clutter</button><button class="chip ${all ? 'on' : ''}" data-clean="everything">Everything</button>
        <button class="btn sm" data-clean="all">Tick all</button><button class="btn sm" data-clean="none">Untick</button><button class="btn sm" data-clean="rescan">Look again</button></div>
      <div class="list2">${list.map((g) => `<label class="li"><input type="checkbox" ${M.scanSel[g.m] ? 'checked' : ''} data-tick="${g.m}" style="width:20px;height:20px;accent-color:#36d6ff"><div class="grow"><b>${nm(g.m)}</b><span class="sub">${g.n || arr(g.at).length} here</span></div><button class="btn sm" data-peek="${g.m}">Peek</button></label>`).join('') || '<span class="empty">Nothing of the game\'s was found in the footprint.</span>'}</div>
      <button class="grad big-btn" style="height:48px" data-clean="save" ${n ? '' : 'disabled'}>Remove ${n} ticked pieces</button></div>
    <div class="mg-col" style="flex:1">
      <div class="card note"><b>Point and remove</b> is the easy way: look at the thing, press <b>G</b>. <b>R</b> takes every one like it, <b>Z</b> puts the last back. Removed pieces are gone for everyone near the house; keep what you like.</div>
      <span class="lbl">REMOVED · ${H().hides || 0} PIECES</span>
      <div class="list2">${hidden.map((h) => `<div class="li"><div class="grow"><b>${nm(h.m)}</b><span class="sub">${h.n} removed</span></div><button class="btn sm" data-unhide="${h.m}">Bring back</button></div>`).join('') || '<span class="empty">Nothing removed yet.</span>'}</div>
      <button class="btn" style="height:48px" data-clean="restore">Restore original (bring everything back)</button></div>`;
  }

  function render() {
    const h = H(); if (!M.house) return;
    $m('#mgTag').textContent = `MANAGE PROPERTY · ${h.owner ? 'OWNER' : 'KEY HOLDER'}`;
    $m('#mgName').textContent = (h.name || '').toUpperCase();
    $m('#mgSub').textContent = [h.area, h.kind, h.doors + ' doors', h.since ? 'yours since ' + h.since : null].filter(Boolean).join(' · ');
    crumbs();
    const v = { home, shop, storage, lights, maid, clean }[M.view] || home;
    // keep each list where it was scrolled to (a click re-draws the view)
    const keep = [...$m('#mgView').querySelectorAll('.grid,.list2,.cats')].map((el) => el.scrollTop);
    const same = M.lastView === M.view + '|' + M.cat + '|' + M.q;
    $m('#mgView').innerHTML = v();
    if (same) [...$m('#mgView').querySelectorAll('.grid,.list2,.cats')].forEach((el, i) => { if (keep[i] != null) el.scrollTop = keep[i]; });
    M.lastView = M.view + '|' + M.cat + '|' + M.q;
    if (M.view === 'shop') { const q = $m('#mgQ'); if (q && M.focusQ) { q.focus(); q.setSelectionRange(q.value.length, q.value.length); } }
    if (M.view === 'storage') { const q = $m('#mgFQ'); if (q && M.focusFQ) { q.focus(); q.setSelectionRange(q.value.length, q.value.length); } }
  }

  async function scan() {
    M.scan = null; render();
    const r = await post('mg_scan');
    M.scan = r || { ok: false, why: 'no answer' };
    M.scanSel = {};
    render();
  }

  // ---------- clicks ----------
  document.addEventListener('click', (e) => {
    if ($m('#mg').classList.contains('hidden') && $m('#mgSide').classList.contains('hidden') && $m('#mgLook').classList.contains('hidden')) return;
    const b = e.target.closest('button, input[type=checkbox]'); if (!b) return;
    const d = b.dataset;
    if (b.id === 'mgClose') return post('mg_close');
    if (d.v) return goto(d.v);
    if (d.go === 'decorate') { $m('#mg').classList.add('hidden'); return post('mg_decorate'); }
    if (d.cat) { M.cat = d.cat; M.q = ''; M.pick = null; return render(); }
    if (d.pick) { const again = M.pick === d.pick; M.pick = d.pick; M.qty = 1; if (again) return lookStart(); return render(); }
    if (d.look) return lookCmd(d.look);
    if (d.qty) { M.qty = Math.max(1, Math.min(10, M.qty + +d.qty)); return render(); }
    if (d.hold) { $m('#mg').classList.add('hidden'); return post('mg_hold', { i: d.hold, n: d.n }); }
    if (d.store) return ask('store', d.store);
    if (d.sell) return ask('sell', d.sell);
    if (d.sellstock) return ask('sellstock', d.sellstock);
    if (d.dup) return ask('dup', d.dup);
    if (d.lcol) { const [f, c] = d.lcol.split(':'); return ask('lampset', { f, col: c }); }
    if (d.lbri) { const [f, b] = d.lbri.split(':'); return ask('lampset', { f, bri: +b }); }
    if (d.light) { const [f, on] = d.light.split(':'); return ask('light', { f: f === 'all' ? null : f, on: on === '1' }); }
    if (d.plan) { M.plan = d.plan; return render(); }
    if (d.sort) { M.sort = d.sort; return render(); }
    if (d.hour) { M.hour = +d.hour; return render(); }
    if (d.maid) {
      if (d.maid === 'home') return ask('maidhome');
      return ask('maid', { plan: d.maid, hour: M.hour });
    }
    if (d.peek) { const g = arr(M.scan && M.scan.list).find((x) => x.m === d.peek); post('mg_peek', g ? { m: g.m } : null); setTimeout(() => post('mg_peek', null), 3000); return; }
    if (d.unhide) return ask('unhide', { m: d.unhide });
    if (d.tick) { M.scanSel[d.tick] = b.checked; return render(); }
    if (d.clean) {
      const list = arr(M.scan && M.scan.list);
      if (d.clean === 'all') list.filter((g) => (M.cleanAll || g.kind === 15) && !/lamp|light|candle|fan/i.test(String(NAMES[g.m] || ''))).forEach((g) => (M.scanSel[g.m] = true)); // the room's own lamps stay: tick them by hand
      else if (d.clean === 'none') M.scanSel = {};
      else if (d.clean === 'rescan') return scan();
      else if (d.clean === 'restore') return ask('hide', []);
      else if (d.clean === 'pick') { $m('#mg').classList.add('hidden'); return post('mg_pick'); }
      else if (d.clean === 'objects') M.cleanAll = false;
      else if (d.clean === 'everything') M.cleanAll = true;
      else if (d.clean === 'save') {
        const models = list.filter((g) => M.scanSel[g.m]).map((g) => g.m);
        M.scanSel = {};
        post('mg_hidemodels', { models });
        setTimeout(scan, 1500); // the room again, without what just went
        return render();
      }
      return render();
    }
    if (d.side) return side(d.side);
    if (d.a) {
      const a = d.a;
      if (a.startsWith('spot:')) return ask('spot', a.slice(5));
      if (a === 'keys') return ask('keys');
      if (a === 'lockall') return ask('lockall', !(H().locked > 0));
      if (a === 'keydecor') return ask('keydecor', !H().keyDecor);
      if (a === 'sellhouse') return ask('sellhouse');
      if (a === 'tip') return ask('maidtip');
      if (a === 'rename') { M.rename = !M.rename; render(); const i = $m('#mgRename'); if (i) i.focus(); return; }
      if (a === 'renameok') { const v = ($m('#mgRename') || {}).value || ''; M.rename = false; return ask('rename', v); }
      if (a === 'look') return lookStart();
      if (a === 'addsw') { $m('#mg').classList.add('hidden'); return post('mg_hold', { i: '_light', n: 'Light switch', sw: true }); }
      if (a === 'try') { const it = CAT.byId && CAT.byId[M.pick]; if (!it) return; $m('#mg').classList.add('hidden'); return post('mg_hold', { i: it.id, n: it.name, buy: it.price }); }
      if (a === 'buy' || a === 'buyplace') {
        const it = CAT.byId && CAT.byId[M.pick]; if (!it) return;
        ask('buy', { i: it.id, q: a === 'buyplace' ? 1 : M.qty });
        if (a === 'buyplace') { $m('#mg').classList.add('hidden'); setTimeout(() => post('mg_hold', { i: it.id, n: it.name }), 400); }
      }
    }
  });
  document.addEventListener('input', (e) => {
    if (e.target.id === 'mgQ') { M.q = e.target.value; M.focusQ = true; render(); }
    if (e.target.id === 'mgFQ') { M.fq = e.target.value; M.focusFQ = true; render(); }
  });
  document.addEventListener('keydown', (e) => {
    if (e.key !== 'Escape') return;
    if (!$m('#mgLook').classList.contains('hidden')) { e.preventDefault(); return lookEnd(true); }
    if (!$m('#mgSide').classList.contains('hidden')) { e.preventDefault(); post('mg_close'); }
    else if (!$m('#mg').classList.contains('hidden')) { e.preventDefault(); if (M.view !== 'home') goto('home'); else post('mg_close'); }
  });

  // ---------- Preview: the piece in front of you, the camera round it ----------
  function lookStart() {
    const it = CAT.byId && CAT.byId[M.pick]; if (!it) return;
    M.look = it;
    $m('#mgLookName').textContent = it.name;
    $m('#mgLookPrice').textContent = money(it.price);
    $m('#mg').classList.add('hidden'); $m('#mgLook').classList.remove('hidden');
    post('mg_look', { i: it.id });
  }
  function lookEnd(back) {
    M.look = null; $m('#mgLook').classList.add('hidden'); post('mg_lookend');
    if (back) { $m('#mg').classList.remove('hidden'); render(); }
  }
  function lookCmd(c) {
    const o = { l: { a: -30 }, r: { a: 30 }, in: { z: -0.4 }, out: { z: 0.4 }, up: { u: 0.3 }, dn: { u: -0.3 } }[c];
    if (o) return post('mg_orbit', o);
    const it = M.look;
    if (c === 'back') return lookEnd(true);
    if (c === 'buy' && it) { ask('buy', { i: it.id, q: 1 }); return lookEnd(true); }
    if (c === 'try' && it) { lookEnd(false); return post('mg_hold', { i: it.id, n: it.name, buy: it.price }); }
  }
  let drag = null, dragSent = 0;
  document.addEventListener('mousedown', (e) => { if (e.target.id === 'mgDrag') drag = { x: e.clientX, y: e.clientY, a: 0, u: 0 }; });
  document.addEventListener('mouseup', () => (drag = null));
  document.addEventListener('mousemove', (e) => {
    if (!drag) return;
    drag.a += (e.clientX - drag.x) * 0.4; drag.u += (e.clientY - drag.y) * 0.01; drag.x = e.clientX; drag.y = e.clientY;
    const t = performance.now(); if (t - dragSent < 50) return; dragSent = t;
    post('mg_orbit', { a: drag.a, u: drag.u }); drag.a = 0; drag.u = 0;
  });
  document.addEventListener('wheel', (e) => { if (!$m('#mgLook').classList.contains('hidden')) post('mg_orbit', { z: e.deltaY > 0 ? 0.3 : -0.3 }); }, { passive: true });

  // ---------- Point and remove with the cursor up: hover aims, click removes ----------
  const pickOn = () => { const el = $m('#mgPick'); return !el.classList.contains('hidden') && el.classList.contains('cursor'); };
  let aimSent = 0;
  document.addEventListener('mousemove', (e) => {
    if (!pickOn()) return;
    const t = performance.now(); if (t - aimSent < 80) return; aimSent = t;
    post('mg_pickaim', { x: (e.clientX / innerWidth) * 2 - 1, y: 1 - (e.clientY / innerHeight) * 2, a: innerWidth / innerHeight });
  });
  document.addEventListener('mousedown', (e) => { if (pickOn() && e.button === 0) post('mg_pickkey', { k: 'click' }); });
  document.addEventListener('wheel', (e) => { if (pickOn()) post('mg_pickkey', { k: 'next' }); }, { passive: true });
  document.addEventListener('keydown', (e) => {
    if (!pickOn()) return;
    const k = { g: 'g', r: 'r', z: 'z', q: 'q', f: 'f', tab: 'tab', backspace: 'backspace', h: 'h', escape: 'backspace' }[e.key.toLowerCase()];
    if (k) { e.preventDefault(); post('mg_pickkey', { k }); }
  });

  // ---------- Decorate: overlay and the H panel ----------
  function decorHud() {
    const h = H(); const d = M.hud || {};
    $m('#mgDecName').textContent = `DECORATING · ${(h.name || '').toUpperCase()}`;
    $m('#mgDecCount').textContent = `${arr(h.placed).length} / ${h.max} placed`;
    const now = $m('#mgNow');
    now.innerHTML = d.mode === 'sw' ? `Light switch<small>Look at the fixture · G to put the light there · PgUp/PgDn · ⌫ cancel</small>` : d.mode === 'buy' ? `${esc(d.name)} · ${money(d.price)}<small>G to buy and put it here · Z/X turn · ⌫ cancel</small>` : d.mode === 'hold' ? `${esc(d.name)}<small>G to put it down · Z/X turn · ⌫ put it back · Del to storage</small>` : d.mode === 'hover' ? `${esc(d.name)}<small>G to pick it up · ⌫ to storage</small>` : `Look at a piece<small>H for your storage</small>`;
    // arrows: x red, y blue, up green, from where the piece stands
    const g = d.g; const svgEl = $m('#mgGizmo');
    if (!g || !g.o) { svgEl.innerHTML = ''; return; }
    const W = innerWidth, Hh = innerHeight, asp = W / Hh;
    const pt = (p) => (p ? [W / 2 + (p[0] / asp) * (W / 2), Hh / 2 - p[1] * (Hh / 2)] : null);
    const o = pt(g.o);
    const ln = (p, c) => { const q = pt(p); return q ? `<line x1="${o[0]}" y1="${o[1]}" x2="${q[0]}" y2="${q[1]}" stroke="${c}"/><circle cx="${q[0]}" cy="${q[1]}" r="7" fill="${c}"/>` : ''; };
    svgEl.innerHTML = ln(g.x, '#ff4d6d') + ln(g.y, '#3d8bff') + ln(g.z, '#5cf2a1') + `<circle cx="${o[0]}" cy="${o[1]}" r="8" fill="#fff"/>`;
  }

  function side(cmd) {
    const step = { f: [0.1, 0, 0, 0], b: [-0.1, 0, 0, 0], l: [0, -0.1, 0, 0], r: [0, 0.1, 0, 0], u: [0, 0, 0.05, 0], dn: [0, 0, -0.05, 0], tl: [0, 0, 0, -15], tr: [0, 0, 0, 15], tl1: [0, 0, 0, -1], tr1: [0, 0, 0, 1] }[cmd];
    if (step) return post('mg_nudge', { f: step[0], r: step[1], u: step[2], t: step[3] });
    const sel = M.sideSel;
    if (cmd === 'done') { $m('#mgSide').classList.add('hidden'); return post('mg_done'); }
    if (cmd === 'back') return post('mg_close');
    if (cmd === 'dup' && sel) return ask('dup', sel);
    if (cmd === 'store' && sel) return ask('store', sel);
    if (cmd === 'sell' && sel) return ask('sell', sel);
  }

  function sidePanel() {
    const h = H(); const sel = arr(h.placed).find((f) => f.id === M.sideSel);
    const stock = arr(h.stock);
    $m('#mgSide').innerHTML = `
      <div style="display:flex;align-items:center"><span class="lbl" style="margin-right:auto">DECORATING</span><button class="btn sm" data-side="back">Back to it (Esc)</button></div>
      <span class="chrome" style="font-size:28px;line-height:1">${esc((sel ? sel.n : M.hud && M.hud.name) || 'Nothing picked').toUpperCase()}</span>
      <span class="lbl">FINE TUNE</span>
      <div class="nudge">
        <button class="btn" data-side="tl">↺ 15°</button><button class="btn" data-side="f">Forward</button><button class="btn" data-side="tr">↻ 15°</button>
        <button class="btn" data-side="l">Left</button><button class="btn" data-side="b">Back</button><button class="btn" data-side="r">Right</button>
        <button class="btn" data-side="tl1">↺ 1°</button><button class="btn" data-side="u">Up</button><button class="btn" data-side="tr1">↻ 1°</button>
        <span></span><button class="btn" data-side="dn">Down</button><span></span>
      </div>
      ${sel ? `<div class="rows2"><button class="btn" data-side="dup">Copy</button><button class="btn" data-side="store">To storage</button>${h.owner ? '<button class="btn danger" data-side="sell">Sell</button>' : ''}</div>` : ''}
      <span class="lbl">YOUR STORAGE · ${stock.reduce((a, s) => a + s.c, 0)} NOT PLACED</span>
      <div class="tray">${stock.map((s) => `<button data-hold="${s.i}" data-n="${esc(s.n)}">${svg('box')}${esc(s.n)}<em>×${s.c}</em></button>`).join('') || '<span class="empty">Empty. Buy furniture in the shop.</span>'}</div>
      <button class="grad big-btn" style="height:48px" data-side="done">Done decorating</button>`;
  }

  // ---------- from the game ----------
  addEventListener('message', (ev) => {
    const m = ev.data || {}; const d = m.data;
    if (typeof m.action !== 'string' || !m.action.startsWith('mg_')) return;
    if (m.action === 'mg_open') { M.house = d; M.view = M.view || 'home'; M.scan = null; $m('#mg').classList.remove('hidden'); $m('#mgDecor').classList.add('hidden'); $m('#mgSide').classList.add('hidden'); render(); }
    else if (m.action === 'mg_data') { M.house = d; if (!$m('#mg').classList.contains('hidden')) render(); if (!$m('#mgSide').classList.contains('hidden')) sidePanel(); decorHud(); }
    else if (m.action === 'mg_close') { $m('#mg').classList.add('hidden'); }
    else if (m.action === 'mg_decor') { $m('#mgDecor').classList.toggle('hidden', !d); $m('#mgSide').classList.add('hidden'); if (d) $m('#mg').classList.add('hidden'); decorHud(); }
    else if (m.action === 'mg_hud') {
      if (d && d.mode === 'pick') {
        $m('#mgPickN').textContent = `${d.n || 0} removed`;
        const more = d.of > 1 ? ` · ${d.alt}/${d.of}, Q${d.cursor ? ' or the wheel' : ''} for the next` : '';
        $m('#mgPickNow').innerHTML = d.model ? `${esc(NAMES[d.model] || 'Piece ' + d.model.slice(2, 10))}<small>${d.cursor ? 'Click to remove' : 'G remove'}${more} · F everything small here</small>` : 'Look at something of the house\'s<small>the red dot shows what G takes</small>';
        return;
      }
      M.hud = d; decorHud();
    }
    else if (m.action === 'mg_pick') { $m('#mgPick').classList.toggle('hidden', !d); $m('#mgPick').classList.remove('cursor'); if (d) $m('#mg').classList.add('hidden'); }
    else if (m.action === 'mg_pickcursor') { $m('#mgPick').classList.toggle('cursor', !!d); }
    else if (m.action === 'mg_panel') { if (d) { M.sideSel = d.sel; sidePanel(); $m('#mgSide').classList.remove('hidden'); } else $m('#mgSide').classList.add('hidden'); }
  });
})();
