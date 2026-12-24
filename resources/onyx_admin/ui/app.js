/* Onyx admin menu: the page. It shows what the server sent and passes the clicks
 * on. The server checks every one of them again. Created by BlckPhantom */
(() => {
  'use strict';
  const $ = (s) => document.querySelector(s);
  // The game sends an empty list as {}.
  const arr = (v) => (Array.isArray(v) ? v : []);

  let open = false, page = 'overview';
  let data = {}, lists = {};
  let chosen = null, last = {};          // the player, and how they were last seen
  // What is being typed or picked. It outlives the block it is shown in.
  const form = { find: '', amount: '', account: '', job: '', jobGrade: 0, gang: '', gangGrade: 0, model: '', say: '', script: '', words: '', radar: '', kind: '', keep: false };

  function post(name, body = {}) {
    fetch('/' + name, { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify(body) }).catch(() => { /* the game is gone */ });
  }
  const act = (name, d = {}) => post('act', { name, data: d });

  /* ------------------------------------------------------- small parts */
  function el(tag, cls, ...inside) {
    const e = document.createElement(tag);
    if (cls) e.className = cls;
    e.append(...inside.filter((x) => x != null && x !== false));
    return e;
  }
  function icon(id, cls) {
    const s = document.createElementNS('http://www.w3.org/2000/svg', 'svg'), u = document.createElementNS('http://www.w3.org/2000/svg', 'use');
    s.setAttribute('viewBox', '0 0 24 24'); u.setAttribute('href', '#' + id); s.append(u);
    if (cls) s.setAttribute('class', cls);
    return s;
  }
  function button(cls, press, ...inside) {
    const b = el('button', cls, ...inside);
    b.type = 'button'; b.onclick = press;
    return b;
  }
  const sec = (title, ...inside) => el('section', 'sec', el('small', '', '// ' + title), ...inside);
  const none = (text) => el('div', 'none', text);
  function row(n, ...inside) { const r = el('div', 'row', ...inside); r.style.gridTemplateColumns = `repeat(${n}, minmax(0, 1fr))`; return r; }
  function scroll(e, name) { e.dataset.scroll = name; return e; }
  function input(key, hint, { max = 160, enter, change } = {}) {
    const i = el('input'); i.type = 'text'; i.id = 'f-' + key; i.maxLength = max; i.placeholder = hint; i.autocomplete = 'off'; i.spellcheck = false; i.value = form[key];
    i.setAttribute('aria-label', hint);
    i.oninput = () => { form[key] = i.value; if (change) change(); };
    i.onkeydown = (e) => { if (e.key === 'Enter' && enter) { e.preventDefault(); enter(); } };
    return el('label', 'field', i);
  }
  const upper = (s) => String(s).charAt(0).toUpperCase() + String(s).slice(1);
  const dollars = (n) => (n < 0 ? '-$' : '$') + Math.abs(n).toLocaleString('en-US');
  const two = (n) => String(n).padStart(2, '0');
  const hhmm = (n) => two(Math.floor(n / 60)) + ':' + two(Math.floor(n % 60));

  function toast(ok, text) {
    const t = el('div', 'toast' + (ok ? ' ok' : ''), text);
    $('#toasts').append(t);
    while ($('#toasts').children.length > 4) $('#toasts').firstChild.remove();
    setTimeout(() => t.classList.add('out'), 4500); setTimeout(() => t.remove(), 4900);
  }

  /* A page is made of blocks: [name, what it shows, how to make it]. New data comes
   * every few seconds, and only a block that shows something else is made again. So
   * nobody loses their place, or the word they are typing. */
  function put(host, blocks) {
    const old = [...host.children], by = new Map(old.map((e) => [e.dataset.block, e]));
    const now = blocks.filter(Boolean).map(([name, shows, make]) => {
      const sig = JSON.stringify(shows), was = by.get(name);
      if (was && was.sig === sig) return was;
      const e = make(); e.dataset.block = name; e.sig = sig;
      return e;
    });
    if (now.length === old.length && now.every((e, i) => e === old[i])) return;
    const at = document.activeElement, id = host.contains(at) && at.id, mark = id && at.type === 'text' ? [at.selectionStart, at.selectionEnd] : null;
    const places = [...document.querySelectorAll('[data-scroll]')].map((e) => [e.dataset.scroll, e.scrollTop]);
    if (now.length === old.length && now.every((e, i) => e.dataset.block === old[i].dataset.block)) now.forEach((e, i) => e !== old[i] && old[i].replaceWith(e));
    else host.replaceChildren(...now);
    for (const [name, top] of places) { const e = document.querySelector(`[data-scroll="${name}"]`); if (e && e.scrollTop !== top) e.scrollTop = top; }
    const back = id && document.getElementById(id);
    if (back && back !== document.activeElement) { back.focus(); if (mark && back.type === 'text') back.setSelectionRange(...mark); }
  }

  /* ----------------------------------------------- who may do what here */
  const can = (name) => (data.can || {})[name] === true;
  const off = () => data.duty === false;
  const target = () => arr(data.players).find((p) => p.id === chosen);
  // Only for a player of a lower rank. The server says no as well.
  const ABOVE = new Set(['spectate', 'bring', 'freeze', 'unfreeze', 'godmode', 'disarm', 'skin', 'wanted', 'money', 'job', 'gang', 'kick', 'ban', 'car_delete', 'car_home', 'car_keep', 'car_take']);
  const blocked = (name) => {
    const p = target();
    return off() ? 'You are off duty' : !p ? 'They left' : p.above && ABOVE.has(name) ? 'They have your rank or a higher one' : '';
  };
  function guard(b, why) { if (why) { b.disabled = true; b.title = why; } return b; }

  // Do it, or ask why first when the config wants a reason.
  function go(name, d, q) {
    if (q || (lists.reason || {})[name]) ask({ name, data: d, ...q });
    else act(name, d);
  }
  function tile(name, label, press, { on, art } = {}) {
    if (!can(name)) return null;
    return guard(button('tile' + (on ? ' on' : ''), press, icon('i-' + (art || name)), el('span', '', label)), blocked(name));
  }

  /* -------------------------------------------------- the window on top */
  const TITLES = {
    bring: 'Bring %s to you', message: 'A message for %s', freeze: 'Hold %s still', godmode: 'God mode for %s', disarm: "Take %s's weapon",
    skin: 'How %s looks', wanted: 'Stars for %s', kick: 'Kick %s', ban: 'Ban %s', money: 'Change the money of %s', job: 'Change the job of %s',
    gang: 'Change the gang of %s',
    car_delete: 'Remove the car of %s', unban: 'Let %s back in', restart: 'Restart %s',
  };
  const HURTS = new Set(['kick', 'ban', 'disarm', 'car_delete', 'car_take', 'restart', 'garage_remove', 'radar_remove', 'radar_clear', 'radar_street']);
  const HOURS = [[1, '1 hour'], [6, '6 hours'], [24, '1 day'], [72, '3 days'], [168, '1 week'], [720, '30 days'], [8760, '1 year'], [0, 'For good']];
  let asking = null;

  // own = { small, title, yes, plate, place }: a window with its own words and a label above
  // each field. `place` is the name a garage has now, '' for a new one.
  function ask({ name, data: d, who, text, field, extra, own }) {
    const box = $('#ask'), f = el('form', 'in ' + (HURTS.has(name) ? 'rose' : 'teal'));
    const wants = name !== 'unban' && (field || (lists.reason || {})[name]);
    asking = { was: document.activeElement && document.activeElement.id };
    let hours = null, i = null, plate = null, place = null;
    const yes = button('btn main', null, { message: 'Send', unban: 'Let them in', kick: 'Kick', ban: 'Ban', restart: 'Restart', car_delete: 'Remove', car_keep: 'Give the car', car_take: 'Take it away' }[name] || (own && own.yes) || 'Do it');
    yes.type = 'submit';
    const check = () => { yes.disabled = (name === 'ban' && hours === null) || (!!wants && !i.value.trim()) || (!!place && !place.value.trim()); };
    f.append(el('small', '', '// ' + (own ? own.small : HURTS.has(name) ? 'Are you sure' : 'Staff')), el('h2', '', own ? own.title : (TITLES[name] || upper(name)).replace('%s', () => who || last.name || 'them')));
    if (text) f.append(el('p', '', text));
    if (name === 'ban') {
      const c = el('div', 'chips');
      for (const [h, label] of HOURS) {
        if (data.maxBan !== 'forever' && (h === 0 || h > Number(data.maxBan))) continue;
        const b = button('chip', () => { hours = h; for (const o of c.children) o.classList.toggle('on', o === b); check(); }, label);
        c.append(b);
      }
      f.append(c);
    }
    if (extra) f.append(extra);
    const labeled = (label, id, max, hint) => {
      const box = el('input'); box.type = 'text'; box.maxLength = max; box.autocomplete = 'off'; box.spellcheck = false; box.placeholder = hint; box.id = id;
      const holds = el('span', 'field', box);
      f.append(label ? el('label', 'named', label, holds) : el('label', '', holds));
      return box;
    };
    if (own && own.plate) plate = labeled('Plate, or leave it empty for the next free one', 'plate', 8, own.plate);
    if (own && own.place != null) { place = labeled('Name on the map', 'place', 32, 'Harbor Garage'); place.value = own.place; place.oninput = check; }
    if (wants && own) {
      i = labeled('Why (goes in the log)', 'why', 160, 'Reason'); i.oninput = check;
    } else if (wants) {
      const quick = name === 'message' || name === 'skin' ? [] : arr(lists.quick);
      if (quick.length) f.append(el('div', 'chips', ...quick.map((q) => button('chip', () => { i.value = q; i.focus(); check(); }, q))));
      i = el('input'); i.type = 'text'; i.maxLength = 160; i.autocomplete = 'off'; i.spellcheck = false; i.placeholder = field || 'Why? It goes in the log'; i.id = 'why'; i.oninput = check;
      f.append(el('label', 'field', i));
    }
    f.append(el('div', 'btns', button('btn', shutAsk, 'Cancel'), yes));
    f.onsubmit = (e) => {
      e.preventDefault(); check();
      if (yes.disabled) return;
      const out = { ...d };
      if (i) out[name === 'skin' ? 'model' : 'reason'] = i.value.trim();
      if (hours !== null) out.hours = hours;
      if (plate && plate.value.trim()) out.plate = plate.value.trim();
      if (place) out.label = place.value.trim();
      shutAsk(); act(name, out);
    };
    box.replaceChildren(f); box.hidden = false;
    check(); (plate || place || i || yes).focus(); if (place) place.select();
  }
  function shutAsk() {
    $('#ask').hidden = true; $('#ask').replaceChildren();
    const back = asking && asking.was && document.getElementById(asking.was);
    asking = null;
    if (back) back.focus();
  }
  $('#ask').onpointerdown = (e) => { if (e.target.id === 'ask') shutAsk(); };

  /* ------------------------------------------------------- the players */
  function roster() {
    const all = arr(data.players), words = form.find.trim().toLowerCase().replace(/^#/, '');
    const seen = all.filter((p) => !words || `${p.name} / ${p.character || ''}`.toLowerCase().includes(words) || String(p.id) === words);
    $('#count').textContent = all.length === 1 ? '1 player' : all.length + ' players';
    const rows = seen.map((p) => ['p' + p.id, [p, p.id === chosen, data.me], () => {
      const under = [p.rank && (p.rank + (p.duty ? ', on duty' : '')), p.choosing ? 'Picking a character' : p.character, p.job && p.job.label].filter(Boolean).join(' · ');
      const b = button('p' + (p.id === chosen ? ' on' : ''), () => { pick(p.id); },
        el('span', 'no', '#' + p.id),
        el('span', 'who', el('b', '', p.name + (p.id === data.me ? ' (you)' : '')), el('em', p.rank ? 'staff' : '', under || 'Player')),
        p.frozen && icon('i-freeze', 'hot'), p.godmode && icon('i-godmode', 'hot'), p.invisible && icon('i-invisible', 'hot'), p.car && icon('i-car'));
      b.id = 'p' + p.id;
      return b;
    }]);
    if (!rows.length) rows.push(['none', 0, () => none('Nobody fits that.')]);
    put($('#roster'), rows);
  }
  function pick(id) {
    if (id !== chosen) { form.job = ''; form.jobGrade = 0; form.gang = ''; form.gangGrade = 0; form.amount = ''; }
    chosen = id;
    if (page === 'overview') page = 'players';
    draw();
  }

  /* --------------------------------------------------------- the radar */
  // kind: [the chip, what one is called, its picture]
  const KINDS = { player: ['Players', 'Player', 'ped'], vehicle: ['Cars', 'Car', 'car'], ped: ['People', 'Person', 'ped'], door: ['Doors', 'Door', 'door'], object: ['Objects', 'Map object', 'box'], atm: ['ATMs', 'Cash machine', 'box'], pump: ['Pumps', 'Fuel pump', 'box'] };
  const ALL = 1e5;      // metres: the whole map
  const radar = { found: [], picked: null, off: new Set(['object']), range: 50, on: false };
  const nice = (m) => (m >= 1000 ? (m / 1000).toFixed(1) + ' km' : (m < 10 ? m.toFixed(1) : Math.round(m)) + ' m');
  const keyOf = (t) => `${t.setup ? 'lock' : t.kind}:${t.id}`;
  // How far away it is, and at what angle from where the player looks.
  function place(t, me) {
    const x = t.x - me.x, y = t.y - me.y, h = (me.heading || 0) * Math.PI / 180;
    const ahead = -x * Math.sin(h) + y * Math.cos(h), right = x * Math.cos(h) + y * Math.sin(h);
    return { ...t, key: keyOf(t), d: Math.hypot(x, y, t.z - me.z), a: Math.atan2(right, ahead) };
  }
  const wordsOf = (t) => [t.name, t.sub, t.id, t.model, ...arr(t.facts).map((f) => f[1])].join(' ').toLowerCase();
  const inRange = () => radar.found.filter((t) => t.d <= radar.range);
  const dot = (kind) => el('i', 'dot k-' + kind);
  function select(key) { radar.picked = key; draw(); }

  function scope(list) {
    const face = el('div', 'face', !off() && el('i', 'sweep'), ...[25, 50, 75].map((n) => { const r = el('i', 'ring'); r.style.inset = (50 - n / 2) + '%'; return r; }), el('i', 'cross'));
    // The whole map is as wide as the farthest thing on it.
    const wide = radar.range < ALL ? radar.range : Math.max(500, ...list.map((t) => t.d));
    for (const t of list) {
      const out = Math.min(1, t.d / wide) * 47, on = t.key === radar.picked;
      const b = button(`blip k-${t.kind}${on ? ' on' : ''}`, () => select(t.key));
      b.setAttribute('aria-label', t.name);
      b.style.left = 50 + Math.sin(t.a) * out + '%'; b.style.top = 50 - Math.cos(t.a) * out + '%';
      if (on) b.append(el('em', '', t.name));
      face.append(b);
    }
    face.append(el('i', 'me'), el('u', 'n', nice(wide)), el('u', 'h', nice(wide / 2)));
    return el('div', 'scope', face);
  }

  function copy(text) {
    const old = () => {
      const i = el('textarea'); i.value = text; document.body.append(i); i.select();
      const ok = document.execCommand('copy'); i.remove();
      toast(ok, ok ? 'Copied: ' + text : 'This PC would not copy it.');
    };
    if (navigator.clipboard && navigator.clipboard.writeText) navigator.clipboard.writeText(text).then(() => toast(true, 'Copied: ' + text), old); else old();
  }
  const spot = (t) => [t.x, t.y, t.z].map((n) => n.toFixed(2)).join(', ');

  // One button. `name` is what the server calls it, and decides who sees it.
  function power(name, label, art, press, { why, on } = {}) {
    return can(name) && guard(button('tile low' + (HURTS.has(name) ? ' rose' : '') + (on ? ' on' : ''), press, icon('i-' + art), el('span', '', label)), off() ? 'You are off duty' : why || '');
  }
  function powers(t) {
    const boxes = [], add = (title, list, cls) => { const l = list.filter(Boolean); if (l.length) { const s = sec(title, row(2, ...l)); if (cls) s.classList.add(cls); boxes.push(s); } };
    const sure = (name, d, title, yes, text) => ask({ name, data: d, text, own: { small: 'Are you sure', title, yes } });
    const mark = guard(button('tile low', () => post('mark', { x: t.x, y: t.y, z: t.z }), icon('i-mark'), el('span', '', 'Mark it')), off() && 'You are off duty');
    if (t.kind === 'player') {
      const p = arr(data.players).find((o) => o.id === t.id) || {}, above = t.above && 'They have your rank or a higher one';
      const to = (name, q) => () => { const d = { target: t.id }; if (q || (lists.reason || {})[name]) ask({ name, data: d, who: t.name, ...q }); else act(name, d); };
      add('Find them', [power('goto', 'Go there', 'goto', to('goto')), mark]);
      add('On them', [
        power('bring', 'Bring', 'bring', to('bring'), { why: above }), power('spectate', 'Watch', 'spectate', to('spectate'), { why: above }),
        power('message', 'Message', 'message', to('message', { field: 'What do you want to say?' })), power('heal', 'Heal', 'heal', to('heal')),
        power(p.frozen ? 'unfreeze' : 'freeze', p.frozen ? 'Let go' : 'Hold still', 'freeze', to(p.frozen ? 'unfreeze' : 'freeze'), { why: above, on: p.frozen }),
        power('disarm', 'Take weapon', 'disarm', to('disarm'), { why: above }), power('godmode', 'God mode', 'godmode', to('godmode'), { why: above, on: p.godmode }),
        button('tile low', () => { page = 'players'; pick(t.id); }, icon('i-ped'), el('span', '', 'All powers')),
      ]);
      return boxes;
    }
    const shared = t.kind === 'vehicle' || t.kind === 'ped', id = { id: t.id };
    add('Find it', [power('radar_goto', 'Go there', 'goto', () => act('radar_goto', shared ? id : { x: t.x, y: t.y, z: t.z })), mark]);
    if (t.kind === 'vehicle' && !t.game) {
      const busy = t.driver && 'Somebody is driving it', full = t.inside && 'Somebody is in it';
      add('On this car', [
        power('radar_repair', 'Repair', 'car_repair', () => act('radar_repair', id), { why: busy }), power('radar_flip', 'Flip', 'car_flip', () => act('radar_flip', id), { why: full }),
        power('radar_sit', 'Sit in it', 'car', () => act('radar_sit', id)),
        t.driver && t.driver !== data.me && button('tile low', () => select('player:' + t.driver), icon('i-ped'), el('span', '', 'See the driver')),
      ]);
      add('Take it away', [t.owned && power('radar_home', 'Send home', 'garage', () => act('radar_home', id)), power('radar_remove', 'Remove', 'car_delete', () => sureRemove(t), { why: t.owned && 'Somebody owns it. Send it home instead' })], 'rose');
    }
    if (t.game) {
      add("The game's own", [power('radar_clear', 'Remove', 'car_delete', () => act('radar_clear', id)), power('radar_street', 'Clear the street', 'broom', () => sure('radar_street', {}, 'Clear the street here?', 'Clear it',
        `Takes away the game's own cars within ${data.radar.street} m of here, for everybody near. Players' cars stay.`))], 'rose');
    }
    if (t.kind === 'door') {
      add('On this door', t.setup ? [power('radar_lock', t.locked ? 'Unlock' : 'Lock', t.locked ? 'unlock' : 'freeze', () => act('radar_lock', { id: t.id, locked: !t.locked })), power('doors_open', 'Change it', 'door', () => act('doors_open'))]
        : [power('doors_open', 'Add this door', 'door', () => act('doors_open'))]);
    }
    if (['object', 'atm', 'pump'].includes(t.kind)) boxes.push(none("Part of the game's map. It can be found and copied, not moved or removed."));
    return boxes;
  }
  function sureRemove(t) {
    ask({ name: 'radar_remove', data: { id: t.id }, text: 'It goes for everybody. It is not a car that somebody owns.', own: { small: 'Are you sure', title: `Remove this ${t.name}?`, yes: 'Remove' } });
  }

  function radarPage() {
    const far = data.radar.max || ALL, words = form.radar.trim().toLowerCase();
    if (radar.range > far) radar.range = far;
    const near = off() ? [] : inRange(), list = near.filter((t) => !radar.off.has(t.kind) && (!words || wordsOf(t).includes(words)));
    const t = off() ? null : radar.found.find((x) => x.key === radar.picked);
    const shows = (x) => [x.key, x.name, x.sub, x.tag, x.staff, nice(x.d), Math.round(x.a * 30)];
    const who = t && t.kind === 'player' && arr(data.players).find((p) => p.id === t.id);
    const counts = Object.keys(KINDS).map((k) => near.filter((x) => x.kind === k).length);
    return [['radar', [radar.picked, radar.range, [...radar.off], far, list.map(shows), counts, off(), data.can, t && [t.locked, t.owned, t.driver, t.inside, t.above, t.facts, spot(t)], who && [who.frozen, who.godmode]], () => {
      const steps = [...new Set([25, 50, 150, 500, ALL].filter((m) => m <= far).concat(far))].sort((a, b) => a - b);
      const ranges = el('div', 'chips', ...steps.map((m) => button('chip' + (m === radar.range ? ' on' : ''), () => { radar.range = m; draw(); }, m === ALL ? 'Whole map' : m + ' m')));
      const left = el('div', 'stack', sec('Around you', scope(list)), ranges, row(data.radar.all ? 2 : 1, guard(button('btn', () => post('radar', { on: true, again: true }), 'Look again'), off() && 'You are off duty'),
        data.radar.all && guard(button('btn main', () => post('aim'), 'Aim at it'), off() && 'You are off duty')));
      const kinds = el('div', 'chips', ...Object.entries(KINDS).map(([k, [label]], i) => counts[i] > 0 && button(`chip kind k-${k}${radar.off.has(k) ? ' no' : ''}`, () => { if (!radar.off.delete(k)) radar.off.add(k); draw(); }, dot(k), label, el('em', '', String(counts[i])))));
      const lines = scroll(el('div', 'lines found', ...list.map((x) => button(`p k-${x.kind}${x.key === radar.picked ? ' on' : ''}`, () => select(x.key),
        dot(x.kind), el('span', 'who', el('b', '', x.name), el('em', x.staff ? 'staff' : '', x.sub)), x.tag && el('span', 'mini', x.tag), el('span', 'no', nice(x.d))))), 'found');
      if (!list.length && !off()) lines.append(none(near.length ? 'Nothing fits that.' : 'Nothing around you.'));
      const mid = el('div', 'stack mid', sec(`Found (${list.length})`, kinds), input('radar', 'Name, plate, owner or id', { change: draw }), lines);
      const right = el('div', 'stack', ...(t ? [
        el('div', 'card k-' + t.kind, el('div', 'hex', icon('i-' + KINDS[t.kind][2])), el('div', 't', el('small', '', `// ${KINDS[t.kind][1]}, ${nice(t.d)}`), el('h2', '', t.name), el('p', '', t.sub))),
        el('div', 'box facts2', ...[...arr(t.facts), ['Place', spot(t)]].map(([k, v]) => el('div', 'f', el('span', '', k), el('b', '', v)))),
        row(3, button('btn', () => copy(String(t.id)), 'Copy id'), button('btn', () => copy(spot(t)), 'Copy place'), t.model && button('btn', () => copy(t.model), 'Copy model')),
        ...powers(t)] : [none(off() ? 'The radar only works on duty, so nobody can use it to play.' : 'Press something on the radar or in the list.')]));
      return el('div', 'fill radar', left, mid, right);
    }]];
  }
  // The game only looks around while somebody sees it.
  function watching() {
    const on = open && page === 'radar' && !off();
    if (on !== radar.on) { radar.on = on; if (open) post('radar', { on }); }
  }
  // What is in the crosshair, while the menu is away.
  function sight(m) {
    const box = $('#aim'); box.hidden = m.on !== true;
    if (box.hidden) return;
    const t = m.thing, k = (key, label, cls) => el('span', cls || '', el('kbd', '', key), label), car = t && t.kind === 'vehicle' && !t.game;
    box.className = t ? 'k-' + t.kind : '';
    box.replaceChildren(el('div', 'in2', el('i', 'hair'),
      t && el('div', 'lab k-' + t.kind, el('small', '', `// ${KINDS[t.kind][1]}, ${nice(m.d || 0)}`), el('b', '', t.name), el('p', '', t.sub)),
      el('div', 'keys', t && k('E', 'Pick it'), t && k('G', 'Go there'), car && can('radar_repair') && k('R', 'Repair'), car && can('radar_remove') && k('X', 'Remove', 'rose'), k('ESC', 'Back to the menu'))));
  }

  /* --------------------------------------------------------- the pages */
  const PAGES = {
    overview: { label: 'Overview', has: () => true, make: overview },
    players: { label: 'Players', has: () => true, make: person },
    radar: { label: 'Radar', has: () => !!data.radar, make: radarPage, wide: true },
    cars: { label: 'Cars', has: () => can('car_spawn'), make: cars },
    world: { label: 'World', has: () => can('world') && data.world, make: world, wide: true },
    server: { label: 'Server', has: () => can('announce') || can('restart') || can('ban'), make: server, wide: true },
    log: { label: 'Log', has: () => can('log'), make: log, wide: true },
  };
  const pages = () => Object.keys(PAGES).filter((k) => PAGES[k].has());

  function overview() {
    const me = arr(data.players).find((p) => p.id === data.me) || { name: '' }, on = data.on || {}, w = data.world;
    const staff = arr(data.players).filter((p) => p.duty).length;
    const mine = [['noclip', 'Noclip'], ['invisible', 'Invisible']].filter(([k]) => can(k));
    const stat = (cls, title, value) => el('div', 'stat ' + cls, el('small', '', title), el('b', '', value));
    return [
      ['me', [me.name, data.rank], () => el('div', 'card', el('div', 'hex', icon('i-onyx')),
        el('div', 't', el('small', '', '// ' + (data.rank || 'Staff')), el('h2', '', me.name), el('p', '', 'Pick a player on the left to help, move or stop them.')))],
      ['stats', [arr(data.players).length, staff, arr(data.bans).length, w && [w.hour, w.minute, w.weather], can('ban')], () => {
        const s = el('div', 'row stats', stat('teal', 'Players', String(arr(data.players).length)), stat('teal', 'Staff on duty', String(staff)));
        if (can('ban')) s.append(stat('rose', 'Banned', String(arr(data.bans).length)));
        if (w) s.append(stat('amber', upper(w.weather), hhmm(w.hour * 60 + w.minute)));
        return s;
      }],
      mine.length && ['mine', [on, off(), mine], () => sec('Your powers', row(4,
        ...mine.map(([k, label]) => guard(button('tile' + (on[k] ? ' on' : ''), () => act(k), icon('i-' + k), el('span', '', label)), off() && 'You are off duty')),
        on.spectate && button('tile on', () => act('unspectate'), icon('i-unspectate'), el('span', '', 'Stop watching'))))],
      can('log') && ['log', arr(data.log).slice(0, 7), () => sec('Just now', el('div', 'lines', ...(arr(data.log).length ? arr(data.log).slice(0, 7).map((l) => line(l, true)) : [none('Nothing happened yet.')])))],
    ];
  }

  function face(p) {
    const tags = [p.frozen && 'held still', p.godmode && 'god mode', p.invisible && 'invisible'].filter(Boolean);
    const where = ['#' + p.id, p.choosing ? 'picking a character' : p.character && 'plays ' + p.character, p.choosing ? null : p.car === 'driver' ? 'driving' : p.car ? 'in a car' : 'on foot', p.zone && !p.choosing ? 'zone ' + p.zone : null].filter(Boolean).join(' · ');
    const facts = el('div', 'facts');
    if (p.job) facts.append(el('div', '', el('b', '', p.job.label), el('small', '', p.job.gradeLabel)));
    if (p.gang && p.gang.name !== 'none') facts.append(el('div', '', el('b', '', p.gang.label), el('small', '', p.gang.gradeLabel)));
    if (p.money) facts.append(el('div', '', el('b', '', dollars(Object.values(p.money).reduce((a, b) => a + b, 0))), el('small', '', 'In all')));
    return ['face', [p, !!target()], () => el('div', 'card ' + (target() ? '' : 'rose'), el('div', 'hex', (p.name.match(/[\p{L}\p{N}]/u) || ['?'])[0].toUpperCase()),
      el('div', 't', el('small', '', '// ' + (target() ? p.rank || 'Player' : 'Left the server')), el('h2', '', p.name),
        el('p', '', target() ? where : can('ban') ? 'They can still be banned: Server, Left lately.' : 'Pick somebody else on the left.', ...tags.map((t) => el('span', 'tag', t)))), facts)];
  }

  function person() {
    const p = target() || last, id = p.id, my = [blocked('goto'), blocked('kick'), data.can];
    const gangs = can('gang') && arr(lists.gangs).some((g) => g.name !== 'none');
    const to = (name, d, q) => () => go(name, { target: id, ...d }, q);
    const pair = (name, a, b) => a.some(Boolean) || b.some(Boolean) ? [name, [...my, id, p.frozen, p.godmode], () => el('div', 'cols two', ...[a, b].map((side, i) => side.some(Boolean) && sec(name.split('|')[i], row(4, ...side))).filter(Boolean))] : null;
    return [
      face(p),
      pair('Reach|Body',
        [tile('goto', 'Go to', to('goto')), tile('bring', 'Bring', to('bring')), tile('spectate', 'Watch', to('spectate')),
          tile('message', 'Message', to('message', {}, { field: 'What do you want to say?' }))],
        [tile('heal', 'Heal', to('heal')), tile('freeze', p.frozen ? 'Let go' : 'Hold still', to(p.frozen ? 'unfreeze' : 'freeze'), { on: p.frozen }),
          tile('godmode', 'God mode', to('godmode'), { on: p.godmode }), tile('skin', 'Look', () => {
            const own = button('chip', () => { shutAsk(); act('skin', { target: id, model: 'reset' }); }, 'Back to their own look');
            go('skin', { target: id }, { field: 'Model number, such as 397adc12ac14eee3', extra: el('div', 'chips', own) });
          })]),
      ['law', [...my, id], () => {
        const c = el('div', 'cols two');
        if (can('wanted')) {
          const s = el('div', 'stars');
          for (let n = 1; n <= 6; n++) { const b = guard(button('', to('wanted', { level: n }, { text: n === 1 ? 'One star.' : n + ' stars.' }), icon('i-star')), blocked('wanted')); b.setAttribute('aria-label', n + ' stars'); s.append(b); }
          s.append(guard(button('btn', to('wanted', { level: 0 }), 'Clear'), blocked('wanted')));
          const x = sec('Wanted', s); x.classList.add('amber'); c.append(x);
        }
        const out = [tile('disarm', 'Take weapon', to('disarm')), tile('kick', 'Kick', to('kick', {}, {})), tile('ban', 'Ban', to('ban', {}, {}))];
        if (out.some(Boolean)) { const x = sec('Stop them', row(3, ...out)); x.classList.add('rose'); c.append(x); }
        return c;
      }],
      (can('money') || can('job') || gangs) && ['own', [...my, id, p.money, p.job, p.gang, gangs, form.account, form.job, form.jobGrade, form.gang, form.gangGrade], () => {
        const c = el('div', 'cols two');
        if (can('money')) c.append(money(p, id));
        if (can('job')) c.append(work(p, id, 'job'));
        if (gangs) c.append(work(p, id, 'gang'));
        if (c.children.length === 3) c.className = 'cols three';
        return c;
      }],
    ];
  }

  function money(p, id) {
    const all = Object.keys(p.money || {}).sort((a, b) => (b === 'cash') - (a === 'cash') || (b === 'bank') - (a === 'bank') || a.localeCompare(b));
    if (!all.length) return sec('Money', none('Nothing is known of their money yet.'));
    if (!all.includes(form.account)) form.account = all[0];
    const how = (kind) => () => {
      const amount = Number(form.amount.replace(/[$,\s]/g, ''));
      if (!Number.isInteger(amount) || amount < 0 || (!amount && kind !== 'set') || !form.amount.trim()) return toast(false, 'Type a whole number first.');
      const words = { add: `Give ${dollars(amount)}, ${form.account}.`, remove: `Take ${dollars(amount)}, ${form.account}.`, set: `Set ${form.account} to ${dollars(amount)}.` }[kind];
      go('money', { target: id, how: kind, account: form.account, amount }, { text: words });
    };
    const why = blocked('money');
    return sec('Money', el('div', 'box',
      el('div', 'chips', ...all.map((a) => button('chip' + (a === form.account ? ' on' : ''), () => { form.account = a; draw(); }, upper(a), el('em', '', dollars(p.money[a]))))),
      input('amount', 'How much?', { max: 16 }),
      el('div', 'btns', guard(button('btn main', how('add'), 'Give'), why), guard(button('btn', how('remove'), 'Take'), why), guard(button('btn', how('set'), 'Set to'), why))));
  }

  // Their job or their gang, and the rank in it. kind is 'job' or 'gang'.
  function work(p, id, kind) {
    const all = arr(lists[kind + 's']), has = p[kind], rank = kind + 'Grade';
    const name = form[kind] || (has && has.name), j = all.find((x) => x.name === name);
    const why = blocked(kind), grade = form[kind] ? form[rank] : has ? has.grade : 0;
    const out = kind === 'gang' && !!j && j.name === 'none';
    return sec(upper(kind), el('div', 'box',
      scroll(el('div', 'chips', ...all.map((x) => button('chip' + (x === j ? ' on' : ''), () => { form[kind] = x.name; form[rank] = 0; draw(); }, x.label))), kind + 's'),
      j && !out && scroll(el('div', 'chips amber', ...arr(j.grades).map((g) => button('chip' + (g.level === grade ? ' on' : ''), () => { form[kind] = j.name; form[rank] = g.level; draw(); }, g.label))), kind + '-grades'),
      guard(button('btn main', () => go(kind, { target: id, [kind]: j.name, grade }, { text: out ? `${j.label}.` : `${j.label}, ${(arr(j.grades).find((g) => g.level === grade) || {}).label}.` }), out ? 'Take out of the gang' : kind === 'job' ? 'Give this job' : 'Set this gang'),
        why || !j || (has && has.name === j.name && has.grade === grade ? 'They have it' : ''))));
  }

  const an = (label) => (/^[aeiou]/i.test(label) ? 'an ' : 'a ') + label;

  // One car they own.
  function ownedRow(p, c) {
    const t = { target: p.id, id: c.id }, out = c.state === 'out', stored = c.state === 'garage', held = c.state === 'impound', shop = !out && !stored && !held;
    const where = shop ? `in repair, ${c.minutes || 1} min left` : stored ? 'in ' + (c.garage || 'a garage') : held ? 'impounded'
      : (c.locked ? 'locked' : 'unlocked') + (c.metres == null ? '' : `, ${c.metres} m from them`) + (c.tow == null ? '' : c.tow > 0 ? `, towed in ${c.tow} min` : ', the tow truck is there');
    const small = (name, tone, label, press) => can(name) && guard(button('btn ' + tone, press, label), blocked(name));
    const take = () => go('car_take', t, { own: { small: `${p.name} · ${c.plate}`, title: `Take the ${c.label} away?` },
      text: "They stop owning it and every key to it stops working. The car isn't erased: " + (c.count ? `${c.number} of ${c.count} is free again, so staff can give it to someone else.` : 'its record stays.') });
    return el('div', 'line own' + (shop || (out && c.tow != null) ? ' amber' : held ? ' rose' : ''), icon('i-car'),
      el('p', '', el('b', '', c.label), c.count && el('span', 'tag', `${c.number} of ${c.count}`), el('em', '', `${c.plate} · ${where}`)),
      shop ? small('car_fix', 'amber', 'Finish repair', () => act('car_fix', t)) : small('car_bring', 'teal', 'Bring', () => act('car_bring', t)),
      out && small('car_home', 'teal', 'To its garage', () => act('car_home', t)),
      held && small('car_free', 'teal', 'Free it to its garage', () => act('car_free', t)),
      small('car_take', 'rose', 'Take away', take));
  }

  function cars() {
    const p = target() || last, id = p.id, t = { target: id };
    const spawn = (model) => act('car_spawn', { ...t, model });
    const typed = () => { const m = form.model.trim().toLowerCase(); if (!/^[0-9a-f]{1,16}$/.test(m)) return toast(false, 'A model is up to 16 letters a-f and digits.'); spawn(m); };
    // To borrow or to keep. There is a free plate only while cars can be owned.
    const keeps = !!data.plate && can('car_keep'), keep = keeps && form.keep;
    const why = blocked(keep ? 'car_keep' : 'car_spawn');
    const way = (on, label) => { const b = button('btn' + (form.keep === on ? ' main' : ''), () => { form.keep = on; draw(); }, label); b.setAttribute('aria-pressed', String(form.keep === on)); return b; };
    const left = (c) => { const n = c.count && (data.left || {})[c.name]; return n == null || !c.count ? '' : n === 0 ? ' · taken' : ` · ${n} of ${c.count} left`; };
    const give = (c) => go('car_keep', { ...t, model: c.name }, { own: { small: 'For ' + p.name, title: `${upper(an(c.label))} to keep?`, plate: data.plate } });
    return [
      face(p),
      ['now', [id, p.car, blocked('car_delete'), why, data.can], () => sec('The car they are in', row(4,
        ...[['car_repair', 'Repair', () => act('car_repair', t)], ['car_flip', 'Put on its wheels', () => act('car_flip', t)],
          ['car_look', 'Write down its look', () => act('car_look', t)], ['car_delete', 'Remove', () => go('car_delete', t, {})]].map(([k, label, press]) => { const b = tile(k, label, press); if (b) { b.classList.add('low'); if (k === 'car_delete') b.classList.add('rose'); } return b; })))],
      p.owned && ['owned', [id, p.owned, blocked('car_bring'), blocked('car_take'), data.can], () => sec('Cars they own', el('div', 'lines',
        ...(arr(p.owned).length ? arr(p.owned).map((c) => ownedRow(p, c)) : [none('They own no car.')])))],
      ['model', [id, why, keep, keeps], () => {
        const r = el('div', 'btns wide', keeps && way(false, 'To borrow'), keeps && way(true, 'To keep'));
        if (!keep) r.append(input('model', 'Any other car: its model number', { max: 16, enter: typed }), guard(button('btn main', typed, 'Bring it'), why));
        return sec('A car for them', r);
      }],
      ...arr(lists.cars).filter((s) => arr(s.cars).length).map((s) => ['s-' + s.label, [id, p.name, why, keep, arr(s.cars).map((c) => left(c))], () => sec(s.label, row(4, ...arr(s.cars).map((c) => {
        const b = button('tile low' + (c.count ? ' amber' : ''), () => (keep ? give(c) : spawn(c.name)), icon('i-car'), el('span', '', c.label + left(c)));
        b.title = c.label + left(c);
        return guard(b, why);
      })))]),
    ].filter(Boolean);
  }

  /* ------------------------------------------ doors, kept by Phantom Doorlock */
  function doors(why) {
    const d = data.doors, stat = (cls, title, value) => el('div', 'stat ' + cls, el('small', '', title), el('b', '', String(value)));
    const [tone, title, about, edit] = d.off ? ['amber', "Phantom Doorlock isn't running", "Add it to your server's resources, or start it, to lock doors."]
      : d.problem === 'old_build' ? ['amber', "Doors can't lock yet", 'This server is too old for it. Update FasterMP, then start it again.']
        : d.problem ? ['amber', "Doors can't lock yet", 'Set empty_world = true in server.toml, then restart the server.']
          : !d.doors ? ['', 'No doors yet', 'Open the editor, stand at a door and press Scan & add.', true]
            : d.used >= d.max ? ['rose', 'No room for more doors', `All ${d.max} are in use. That's FasterMP's limit. Remove one to add another.`, true]
              : ['', 'Phantom Doorlock is running', 'Add doors, choose who gets in, lock a whole group', true];
    const open = edit && guard(button('btn main teal', () => act('doors_open'), 'Open the door editor'), why);
    return el('div', 'doors', sec('Doors',
      edit && d.doors > 0 && el('div', 'row stats', stat('teal', 'Doors', d.doors), stat('rose', 'Locked now', d.locked), stat('teal', 'Unlocked now', d.unlocked), stat('amber', 'Used of ' + d.max, d.used)),
      el('div', 'line own ' + tone, icon('i-door'), el('p', '', el('b', '', title), el('em', '', about)), open)));
  }

  /* ------------------------------------------ garages and the impound lot */
  const some = (n, word) => `${n} ${word}${n === 1 ? '' : 's'}`;
  const far = (m) => (m == null ? 'in another zone' : (m < 1000 ? m + ' m' : (m / 1000).toFixed(1) + ' km') + ' from you');

  function garages(why) {
    const all = arr(data.garages.list), places = all.filter((g) => g.kind === 'garage'), lot = all.find((g) => g.kind === 'impound');
    const small = (label, press, tone = 'teal') => guard(button('btn ' + tone, press, label), why);
    const put = () => (lot ? ask({ name: 'impound_put', data: {}, own: { small: 'Impound lot', title: 'Move the impound lot here?', yes: 'Move it here' },
      text: `Cars come out right here, facing the way you face. ${lot.spots === 1 ? 'The spot it has now is' : `The ${lot.spots} spots it has now are`} gone after. The cars inside stay in it.` }) : act('impound_put', {}));
    const make = () => ask({ name: 'garage_make', data: {}, own: { small: 'Where you stand now', title: 'Make a garage here?', yes: 'Make it', place: '' },
      text: 'Cars come out right here, facing the way you face. Players open it and put cars away here too. Add more spots after if it gets busy.' });
    const name = (g) => ask({ name: 'garage_name', data: { id: g.id }, own: { small: g.name, title: `Rename ${g.name}?`, yes: 'Rename it', place: g.name } });
    const remove = (g) => ask({ name: 'garage_remove', data: { id: g.id }, own: { small: g.name, title: `Remove ${g.name}?`, yes: 'Remove it' },
      text: !g.cars ? 'No car is inside.' : g.nearest ? `The ${g.cars === 1 ? 'car' : g.cars + ' cars'} inside ${g.cars === 1 ? 'moves' : 'move'} to ${g.nearest}, the nearest one, and their owners are told. No car is lost.`
        : `${some(g.cars, 'car')} ${g.cars === 1 ? 'is' : 'are'} inside and there is no other garage. Make another one first.` });
    const line = (g, about, ...buttons) => el('div', 'line own place' + (g.kind === 'impound' ? ' rose' : ''), icon('i-car'), el('p', '', el('b', '', g.name), el('em', '', about + ' · ' + far(g.metres))),
      small('Go there', () => act('garage_go', { id: g.id })), small('Add a spot here', () => act('garage_spot', { id: g.id })), ...buttons);
    return el('div', 'places',
      !data.garages.active && el('div', 'warn', (places.length ? 'No impound lot yet.' : 'No garage yet.') + " Cars don't get towed until there is a garage and an impound lot."),
      places.length > 0 && sec('Garages', el('div', 'lines', ...places.map((g) => line(g, `${some(g.spots, 'spot')} · ${some(g.cars, 'car')} inside`, small('Rename', () => name(g)), small('Remove', () => remove(g), 'rose'))))),
      lot && sec('Impound lot', el('div', 'lines', line(lot, `${some(lot.spots, 'spot')} · ${some(lot.cars, 'car')}`, small('Move it here', put)))),
      sec('Where you stand now', el('div', 'box', row(2, guard(button('btn main', make, 'Make a garage here'), why), guard(button('btn', put, 'Put the impound lot here'), why)),
        el('p', 'mono', 'Stand or sit in a car where cars should come out, facing the way they should face.'))));
  }

  function world() {
    const w = data.world, set = (k, v) => act('world', { set: k, value: v }), why = off() ? 'You are off duty' : '', at = w.hour * 60 + w.minute, now = w.cycle ? 'cycle' : w.weather;
    const slider = (label, max, value, show, done) => {
      const i = el('input'), v = el('i', '', show(value));
      i.type = 'range'; i.min = 0; i.max = max; i.value = value; i.disabled = !!why; i.setAttribute('aria-label', label);
      const paint = () => { i.style.setProperty('--p', i.value / max * 100 + '%'); v.textContent = show(Number(i.value)); };
      let wait = 0;
      i.oninput = paint; i.onchange = () => { clearTimeout(wait); wait = setTimeout(() => done(Number(i.value)), 250); };
      paint();
      return el('label', 'sl', el('b', '', label, v), i);
    };
    const flip = (label, k) => { const b = guard(button('sw', () => set(k, !w[k]), label, el('i')), why); b.setAttribute('role', 'switch'); b.setAttribute('aria-checked', w[k] === true); return b; };
    return [
      ['now', [now, w.weather, w.hour, w.minute], () => el('div', 'card now', icon('w-' + w.weather, 'big'), el('div', 't', el('small', '', '// Right now'), el('h2', '', w.weather === 'none' ? "Each player's own" : upper(w.weather)), el('p', '', w.cycle ? 'Changes by itself' : 'Stays until changed')),
        el('div', 'facts', el('div', '', el('b', '', hhmm(at)), el('small', '', 'Clock'))))],
      ['weather', [now, why], () => sec('Weather', row(6, ...arr(lists.weathers).map((k) => guard(button('tile' + (k === now ? ' on' : ''), () => set('weather', k), icon('w-' + k), el('span', '', { none: 'Their own', cycle: 'By itself' }[k] || upper(k))), why))))],
      ['rest', [w.hour, w.minute, w.traffic, w.people, w.cops, w.nameplates, why], () => el('div', 'cols two',
        sec('Time', el('div', 'box', slider('Clock', 1439, at, hhmm, (v) => set('time', hhmm(v))),
          el('div', 'btns', ...[['Morning', '08:00'], ['Noon', '12:00'], ['Evening', '19:30'], ['Night', '23:00']].map(([l, v]) => guard(button('btn', () => set('time', v), l), why))))),
        sec('Streets', el('div', 'box', el('div', 'cols two', ...[['Traffic', 'traffic'], ['People', 'people']].map(([l, k]) => slider(l, 100, Math.round((w[k] == null ? 1 : w[k]) * 100), (v) => v + '%', (v) => set(k, v / 100)))),
          row(2, flip('Police of the game', 'cops'), flip('Names over heads', 'nameplates')))))],
      data.doors && ['doors', [data.doors, why], () => doors(why)],
      data.garages && ['garages', [data.garages, why], () => garages(why)],
    ].filter(Boolean);
  }

  function server() {
    const why = off() ? 'You are off duty' : '';
    const say = () => { const t = form.say.trim(); if (!t) return toast(false, 'What do you want to say?'); act('announce', { reason: t }); form.say = ''; $('#f-say').value = ''; };
    const again = () => { const n = form.script.trim(); if (!n) return toast(false, 'Which script?'); go('restart', { name: n }, { who: n }); };
    const line2 = (a, b, name, press) => el('div', 'line', el('p', '', el('b', '', a), b && el('em', '', b)), guard(button('btn', press, name), why));
    return [
      (can('announce') || can('restart')) && ['do', [why, data.can], () => el('div', 'cols two',
        can('announce') && sec('Tell everybody', el('div', 'box', input('say', 'It shows big on every screen', { enter: say }), guard(button('btn main', say, 'Send'), why))),
        can('restart') && (() => { const s = sec('Restart a script', el('div', 'box', input('script', 'The name of its folder', { max: 64, enter: again }), guard(button('btn main', again, 'Restart'), why))); s.classList.add('rose'); return s; })())],
      can('ban') && ['bans', [why, data.bans, data.recent], () => el('div', 'cols two',
        (() => { const l = arr(data.bans), s = sec('Banned: ' + l.length, scroll(el('div', 'lines', ...(l.length ? l.map((b) => line2(b.name, `${b.text}, by ${b.by}: ${b.reason}`, 'Unban', () => go('unban', { id: b.id }, { who: b.name, text: b.reason }))) : [none('Nobody is banned.')])), 'bans')); s.classList.add('rose'); return s; })(),
        (() => { const l = arr(data.recent), s = sec('Left lately', scroll(el('div', 'lines', ...(l.length ? l.map((r) => line2(r.name, null, 'Ban', () => go('ban', { recent: r.id }, { who: r.name }))) : [none('Nobody you can ban has left since the last restart.')])), 'recent')); s.classList.add('amber'); return s; })())],
    ];
  }

  const TINT = { money: 'amber', jobs: 'amber', gangs: 'amber', access: 'rose' };
  function line(l, short) {
    const t = new Date(l.at * 1000);
    return el('div', 'line ' + (short ? 'one ' : '') + (TINT[l.category] || ''), el('time', '', two(t.getHours()) + ':' + two(t.getMinutes())), el('u', '', l.category),
      el('p', '', l.name && !String(l.text).startsWith(l.name) && el('b', '', l.name + (l.character ? ` (${l.character}) ` : ' ')), l.text));
  }
  function log() {
    const all = arr(data.log), kinds = [...new Set(all.map((l) => l.category))].sort();
    if (!kinds.includes(form.kind)) form.kind = '';
    const words = form.words.trim().toLowerCase();
    const seen = all.filter((l) => (!form.kind || l.category === form.kind) && (!words || `${l.name || ''} ${l.character || ''} ${l.text} ${l.script}`.toLowerCase().includes(words)));
    return [
      ['bar', [kinds, form.kind], () => { const f = input('words', 'Find in the log', { change: draw }); f.style.flex = '1'; const b = el('div', 'btns', f, el('div', 'chips', ...['', ...kinds].map((k) => button('chip' + (k === form.kind ? ' on' : ''), () => { form.kind = k; draw(); }, k ? upper(k) : 'All')))); b.style.alignItems = 'center'; return b; }],
      ['lines', seen, () => { const e = scroll(el('div', 'lines fill', ...(seen.length ? seen.map((l) => line(l)) : [none(all.length ? 'Nothing fits that.' : 'Nothing happened yet.')])), 'log'); return e; }],
    ];
  }

  /* -------------------------------------------------------- all of it */
  let pressed = false, late = false;
  function draw() {
    if (!open) return;
    const all = pages();
    if (!all.includes(page)) page = all[0];
    if (chosen == null) chosen = data.me;
    if (target()) last = target();
    put($('#tabs'), all.map((k) => [k, k === page, () => { const b = button(k === page ? 'on' : '', () => { page = k; draw(); }, PAGES[k].label); if (k === page) b.setAttribute('aria-current', 'page'); return b; }]));
    $('#stage').classList.toggle('wide', !!PAGES[page].wide);
    const d = $('#duty');
    d.hidden = !data.needDuty; d.setAttribute('aria-checked', !off()); d.firstChild.textContent = off() ? 'OFF DUTY' : 'ON DUTY';
    roster();
    const main = $('#main'), same = main.dataset.page === page;
    if (!same) { main.dataset.page = page; main.replaceChildren(); main.scrollTop = 0; }
    put(main, [
      off() && ['off', 0, () => { const e = el('div', 'off', 'You are off duty. You can look, but nothing works.'); e.append(button('btn main', () => act('duty', { on: true }), 'Go on duty')); return e; }],
      ...PAGES[page].make(),
    ]);
    watching();
  }

  function show(on) {
    open = on;
    document.body.classList.toggle('open', on);
    $('#stage').hidden = !on;
    if (!on) { radar.on = false; shutAsk(); $('#toasts').replaceChildren(); }
  }
  function close() { show(false); post('close'); }
  const turn = (by) => { const p = pages(); page = p[(p.indexOf(page) + by + p.length) % p.length]; draw(); };

  $('#duty').onclick = () => act('duty', { on: off() });
  $('#shut').onclick = close;
  $('#find').oninput = (e) => { form.find = e.target.value; roster(); };
  $('#find').onkeydown = (e) => { const first = $('#roster .p'); if (e.key === 'Enter' && first) first.click(); };
  // A block isn't swapped under a finger that is down: the click would be lost.
  addEventListener('pointerdown', () => { pressed = true; });
  for (const up of ['pointerup', 'pointercancel', 'blur']) addEventListener(up, () => { pressed = false; if (late) { late = false; setTimeout(draw); } });
  addEventListener('keydown', (e) => {
    if (!open) return;
    const k = e.key.toLowerCase();
    if (k === lists.key) { e.preventDefault(); return close(); }
    if (k === 'escape') { e.preventDefault(); return asking ? shutAsk() : close(); }
    if (asking || e.ctrlKey || e.altKey || (e.target.tagName === 'INPUT' && e.target.type !== 'range')) return;
    if (k === 'q') turn(-1);
    if (k === 'e') turn(1);
    if (k === '/') { e.preventDefault(); if (PAGES[page].wide) { page = 'players'; draw(); } $('#find').focus(); }
  });
  const fit = () => document.documentElement.style.setProperty('--fit', Math.min(innerWidth / 1600, innerHeight / 900));
  addEventListener('resize', fit); fit();

  /* ----------------------------------------------------- from the game */
  const take = {
    open(m) {
      data = m.data || {}; lists = m.lists || {};
      for (const [k, v] of Object.entries(lists.colours || {})) if (/^(teal|amber|rose)$/.test(k) && /^#[0-9a-f]{3,8}$/i.test(v)) document.documentElement.style.setProperty('--' + k, v);
      show(true); draw();
    },
    data(m) {
      data = m.data || {};
      if (pressed) late = true; else draw();
    },
    result(m) { toast(m.ok === true, String(m.text)); },
    close() { show(false); },
    radar(m) {
      radar.found = m.dark || !m.me ? [] : arr(m.found).filter((t) => t && KINDS[t.kind]).map((t) => place(t, m.me)).sort((a, b) => a.d - b.d);
      if (page !== 'radar') return;
      if (pressed) late = true; else draw();
    },
    aim: sight,
    // Back from the crosshair, with what was picked there.
    pick(m) {
      page = 'radar';
      if (m.thing) radar.picked = keyOf(m.thing);
      const t = m.thing && radar.found.find((x) => x.key === radar.picked);
      if (t && t.d > radar.range) radar.range = [150, 500, ALL].find((n) => n >= t.d) || ALL;
      if (t) radar.off.delete(t.kind);
      draw();
      if (m.remove && t && can('radar_remove') && !off()) { if (t.owned) toast(false, 'Somebody owns it. Send it home instead.'); else sureRemove(t); }
    },
  };
  addEventListener('message', (e) => { const m = e.data; if (m && Object.hasOwn(take, m.type)) take[m.type](m); });
})();
