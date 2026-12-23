/* Onyx cars: My cars and the notices. It shows what the server sent and passes the
 * clicks on. The server checks every one of them again. Created by BlckPhantom */
(() => {
  'use strict';
  const $ = (s) => document.querySelector(s);
  // The game sends an empty list as {}.
  const arr = (v) => (Array.isArray(v) ? v : []);
  const CAR = 'M3.5 16.5v-4l2-1.2L8 6.5h8l2.5 4.8 2 1.2v4zM5.5 11.3h13M6 16.5v2M18 16.5v2M6.5 14h1.5M16 14h1.5';
  const KEY = 'M12 12a4.2 4.2 0 1 1-8.4 0a4.2 4.2 0 0 1 8.4 0M12 12h9v3.5M17 12v3M7.8 12h.1';
  const WRENCH = 'M20 7.5a4.7 4.7 0 0 1-6.3 5L6.5 19.7a1.8 1.8 0 0 1-2.5-2.5l7.2-7.2a4.7 4.7 0 0 1 5-6.3L13.5 6.5l.7 3 3 .7z';
  const LOCK = 'M6 10.5h12v10H6zM8.5 10.5V7a3.5 3.5 0 0 1 7 0v3.5M12 14.5v2.5';
  const LOOSE = 'M6 10.5h12v10H6zM8.5 10.5V7a3.5 3.5 0 0 1 6.8-1.2M12 14.5v2.5';
  const SHUT = 'M5 5l14 14M19 5L5 19';
  const TONES = { ok: 'teal', warn: 'amber', bad: 'rose' };

  let open = false, cars = [], data = {}, at = null, skew = 0, menuKey = '', dialog = null;

  // el('b.big', { title: 'x', onclick: fn }, child, 'text', ...)
  function el(what, props, ...children) {
    const [tag, ...classes] = what.split('.');
    const e = document.createElement(tag);
    if (classes.length) e.className = classes.join(' ');
    for (const [k, v] of Object.entries(props || {})) {
      if (v === undefined || v === null || v === false) continue;
      if (k.startsWith('on')) e[k] = v; else e.setAttribute(k, v === true ? '' : v);
    }
    e.append(...children.filter((c) => c !== null && c !== undefined && c !== false));
    return e;
  }
  function icon(d, size = 24, width = 1.7) {
    const s = document.createElementNS('http://www.w3.org/2000/svg', 'svg');
    for (const [k, v] of Object.entries({ viewBox: '0 0 24 24', width: size, height: size, 'aria-hidden': 'true' })) s.setAttribute(k, v);
    const p = document.createElementNS('http://www.w3.org/2000/svg', 'path');
    for (const [k, v] of Object.entries({ d, fill: 'none', stroke: 'currentColor', 'stroke-width': width, 'stroke-linecap': 'round', 'stroke-linejoin': 'round' })) p.setAttribute(k, v);
    s.append(p);
    return s;
  }
  const send = (name, d) => fetch('/act', { method: 'POST', body: JSON.stringify({ name, data: d }) }).catch(() => {});

  // -------------------------------------------------------------- words
  const clock = () => Date.now() / 1000 + skew;
  const left = (c) => Math.max(0, Number(c.ready_at) - clock());
  const minutes = (s) => `${Math.max(1, Math.ceil(s / 60))} min`;
  const away = (m) => (m >= 1000 ? `${(m / 1000).toFixed(1)} km` : `${Math.round(m)} m`);
  const percent = (v) => (typeof v === 'number' ? `${Math.round(Math.min(1, Math.max(0, v)) * 100)}%` : '–');
  const only = (c) => c.count === 1;
  const busy = (c) => c.state !== 'out';
  const nth = (c) => c.number && c.count && `${c.number} of ${c.count}`;
  const title = (c) => `${c.label} · ${c.plate}`;
  const day = (t) => new Date(t * 1000).toLocaleDateString('en-US', { month: 'short', day: 'numeric' });
  function when(t) {
    const d = new Date(t * 1000), today = new Date(), before = new Date(Date.now() - 864e5);
    const word = d.toDateString() === today.toDateString() ? 'today' : d.toDateString() === before.toDateString() ? 'yesterday' : day(t);
    return `${word} at ${String(d.getHours()).padStart(2, '0')}:${String(d.getMinutes()).padStart(2, '0')}`;
  }
  function countdown(s) {
    s = Math.ceil(s);
    const h = Math.floor(s / 3600), two = (n) => String(n).padStart(2, '0');
    return `${h ? `${h}:` : ''}${two(Math.floor(s / 60) % 60)}:${two(s % 60)}`;
  }

  // -------------------------------------------------------------- the list
  function row(c) {
    const [tone, state] = busy(c) ? ['amber', `In repair ${minutes(left(c))}`] : !c.locked ? ['rose', 'Unlocked'] : only(c) ? ['amber', 'Parked'] : ['teal', 'Locked'];
    return el(`button.row.${tone}${c.id === at ? '.on' : ''}`, { 'data-k': `car${c.id}`, 'aria-current': c.id === at && 'true', onclick: () => choose(c.id) },
      el('span.a', null, icon(CAR, 30)),
      el('span.who', null, el('b', null, c.label), el('span.mono', null, c.plate + (c.mine ? '' : ` · from ${c.owner_name}`))),
      el('span.side', null, nth(c) && el('span.tag', null, nth(c)), el('span.st', null, state)));
  }
  function drawList() {
    const own = cars.filter((c) => c.mine), given = cars.filter((c) => !c.mine);
    $('#list').replaceChildren(...(cars.length ? [
      el('small', null, '// Yours'), el('h2', null, own.length === 1 ? '1 car' : `${own.length || 'No'} cars`), ...own.map(row),
      given.length && el('small', null, '// Keys you were given'), ...given.map(row)].filter(Boolean) : []));
    $('#keys').replaceChildren(...(cars.length > 1 ? [el('b', null, '↑ ↓'), 'choose a car'] : []), el('b', null, 'ESC'), 'close');
  }

  // -------------------------------------------------------------- one car
  const button = (what, text, onclick, off) => el(`button.btn${what}`, { 'data-k': text, disabled: off, onclick }, text);
  const stat = (name, value, tone) => el(`div.stat${tone ? `.${tone}` : ''}`, null, el('small', null, name), el('b', null, value));

  function head(c) {
    const where = busy(c) || typeof c.metres !== 'number' ? '' : ` · ${away(c.metres)} from you`;
    const small = !c.mine ? `${c.owner_name}'s car` : only(c) ? 'One of one' : c.section_label;
    return el(`div.card.line${only(c) ? '.amber' : ''}`, null, el('div.hex.big', null, icon(CAR, 46, 1.5)),
      el('div', null, el('small', null, `// ${small}`), el('h2', null, c.label), el('p.mono', null, c.plate + (only(c) ? ' · the only one on this server' : '') + where)),
      nth(c) ? el('span.tag.big', null, nth(c)) : el('span.a', null, icon(!c.mine ? KEY : c.locked ? LOCK : LOOSE, 44, 1.5)));
  }
  function repair(c) {
    const takes = Math.max(1, Number(c.takes) || 1);
    return el('div.card.repair.amber', null,
      el('div.line', null, el('span.a', null, icon(WRENCH, 44, 1.6)),
        el('div', null, el('h2', null, 'In repair'), el('p.mono', null, `${c.state === 'tow' ? 'Towed' : 'Wrecked'} ${when(Number(c.since) - skew)}. It isn't gone, it just needs time.`)),
        el('div.clock', null, el('small', null, 'Ready in'), el('p', { id: 'left' }, countdown(left(c))))),
      el('div.bar', null, el('i', { id: 'done', style: `width:${100 * (1 - Math.min(1, left(c) / takes))}%` })),
      el('p.say', null, `When it's done, the car comes back whole to the last place you parked it. The clock keeps going while you're away.`));
  }
  function holders(c) {
    const line = (name, what, more) => el('div.row', null, el('span.a', null, icon(KEY)), el('span.who', null, el('b', null, name), el('span.mono', null, what)), more);
    return el('div.holders', null, el('small.sec', null, '// Who has a key'), el('div.rows', null, line('You', 'Owner'),
      ...arr(c.keys).map((k) => line(k.name, `Since ${day(k.since)}`, el('button.btn.rose.low', { 'data-k': `take${k.holder}`, 'aria-label': `Take back the key from ${k.name}`, onclick: () => askBack(c, k) }, 'Take back')))));
  }
  function drawCar() {
    const box = $('#car'), c = cars.find((x) => x.id === at);
    box.className = c ? '' : 'none';
    if (!c) {
      return box.replaceChildren(el('div.card', null, el('div.hex.huge', null, icon(CAR, 54, 1.4)), el('h2', null, "You don't own a car yet"),
        el('p.say', null, 'Cars you own, and cars you were given a key to, show up here.')));
    }
    const map = button('.main', 'Show on map', () => send('map', { id: c.id }), busy(c));
    if (busy(c)) map.classList.remove('main');
    box.replaceChildren(...(c.mine ? [
      head(c),
      busy(c) ? repair(c) : el('div.stats', null, stat('Doors', c.locked ? 'Locked' : 'Unlocked', !c.locked && 'rose'), stat('Body', percent(c.body)), stat('Fuel', percent(c.fuel)), stat('Keys out', arr(c.keys).length)),
      el('div.do', null, map, button('', 'Give a key', () => askGive(c)), button(busy(c) ? '' : '.amber', 'Send a tow truck', () => askTow(c), busy(c))),
      holders(c),
      !busy(c) && el('p.mono', null, 'The lock works from beside the car, not from here.'),
    ] : [
      head(c), busy(c) && repair(c),
      el('p.say', null, 'You can lock it, open it and drive it. Only the owner can give out keys or send a tow truck.'),
      el('div.do', null, map, button('.rose', 'Give the key back', () => send('back', { id: c.id }))),
    ]).filter(Boolean));
  }

  // Drawn again every few seconds: what was scrolled and chosen stays.
  function draw() {
    const k = document.activeElement?.dataset?.k, scrolled = ['#list', '#car'].map((s) => $(s).scrollTop);
    if (!cars.some((c) => c.id === at)) at = cars[0]?.id ?? null;
    drawList(); drawCar();
    ['#list', '#car'].forEach((s, i) => { $(s).scrollTop = scrolled[i]; });
    if (k && !dialog) document.querySelector(`#stage [data-k="${CSS.escape(k)}"]`)?.focus({ preventScroll: true });
  }
  function choose(id) {
    if (at !== id) $('#car').scrollTop = 0;
    at = id; draw();
    document.querySelector('.row.on')?.scrollIntoView({ block: 'nearest' });
  }

  // -------------------------------------------------------------- the questions
  function ask(c, tone, text, body, yes, run, no = 'Cancel') {
    const go = button('.main', yes, run);
    dialog = { id: c.id };
    $('#ask').replaceChildren(el(`section.dlg${tone && `.${tone}`}`, { role: 'dialog', 'aria-modal': 'true', 'aria-label': text },
      el('small', null, `// ${title(c)}`), el('h2', null, text), ...body, el('div.two', null, button('', no, shut), go)));
    $('#ask').hidden = false;
    go.focus();
  }
  function shut() { dialog = null; $('#ask').hidden = true; $('#ask').replaceChildren(); }
  const then = (name, d) => () => { send(name, d); shut(); };

  const askTow = (c) => ask(c, 'amber', 'Send a tow truck?', [
    el('p.say', null, `For a car that is stuck, sunk or lost. It goes to the repair shop for ${Number(data.tow) === 1 ? '1 minute' : `${data.tow} minutes`}, then comes back whole to the last place you parked it.`),
    el('p.mono', null, 'Not while someone is in it.')], 'Send it', then('tow', { id: c.id }));
  const askBack = (c, k) => ask(c, 'rose', `Take the key back from ${k.name}?`, [
    el('p.say', null, "They can't open or drive it any more. If they are driving it now, they can keep going until they get out.")], 'Take it back', then('take', { id: c.id, holder: k.holder }));

  function askGive(c, list) {
    if (!list) { dialog = { id: c.id, wants: true }; return send('near', { id: c.id }); }
    if (!list.length) {
      ask(c, '', 'Give a key to who?', [el('p.say', null, `Nobody is close enough. Stand within ${data.give} m of each other.`)], 'Look again', () => send('near', { id: c.id }), 'Close');
      dialog.wants = true;
      return;
    }
    let to = list.some((p) => p.id === dialog?.to) ? dialog.to : list[0].id;
    const people = list.map((p) => el(`button.row${p.id === to ? '.on' : ''}`, { 'aria-pressed': String(p.id === to), onclick: () => pick(p.id) }, el('span.who', null, el('b', null, p.name)), el('span.mono', null, away(p.metres))));
    function pick(id) {
      to = dialog.to = id;
      list.forEach((p, i) => { people[i].classList.toggle('on', p.id === id); people[i].setAttribute('aria-pressed', String(p.id === id)); });
    }
    ask(c, '', 'Give a key to who?', [el('div.rows', null, ...people),
      el('p.mono', null, `Only people standing within ${data.give} m are listed. They can lock, open and drive this car until you take the key back.`)],
    'Give the key', () => then('give', { id: c.id, to })());
    dialog.to = to;
    dialog.step = (by) => pick(list[(list.findIndex((p) => p.id === to) + by + list.length) % list.length].id);
  }

  // -------------------------------------------------------------- the notices
  let gone = 0;
  function toast(tone, text) {
    const t = el(`div.toast.${TONES[tone] || 'teal'}`, null, String(text));
    $('#toasts').replaceChildren(t);
    clearTimeout(gone);
    gone = setTimeout(() => t.remove(), 4500);
  }

  // -------------------------------------------------------------- the game
  function take(d) {
    data = d || {};
    cars = arr(data.cars);
    skew = (Number(data.now) || Date.now() / 1000) - Date.now() / 1000;
    if (dialog && !cars.some((c) => c.id === dialog.id)) shut();
  }
  addEventListener('message', ({ data: m }) => {
    if (!m || typeof m !== 'object') return;
    if (m.type === 'open') {
      if (!open) { shut(); at = null; }
      open = true; menuKey = String(m.key || '');
      take(m.data);
      if (m.give) at = m.give;
      $('#stage').hidden = false; document.body.classList.add('open');
      draw();
      const c = m.give && cars.find((x) => x.id === m.give);
      if (c) askGive(c);
    } else if (m.type === 'data' && open) { take(m.data); draw(); }
    else if (m.type === 'near' && open && dialog?.wants && dialog.id === m.id) {
      const c = cars.find((x) => x.id === m.id);
      if (c) askGive(c, arr(m.list));
    } else if (m.type === 'say' && m.text) toast(m.tone, m.text);
    else if (m.type === 'close') { open = false; shut(); $('#stage').hidden = true; document.body.classList.remove('open'); }
  });

  addEventListener('keydown', (e) => {
    if (!open) return;
    const name = e.key.toLowerCase(), by = { ArrowDown: 1, ArrowUp: -1 }[e.key];
    if (name === 'escape' && !$('#ask').hidden) shut();
    else if (name === 'escape' || name === menuKey) { if (!e.repeat) send('close'); }
    else if (by && !$('#ask').hidden) dialog?.step?.(by);
    else if (by && cars.length) choose(cars[(cars.findIndex((c) => c.id === at) + by + cars.length) % cars.length].id);
    else return;
    e.preventDefault();
  });
  $('#shut').append(icon(SHUT, 20, 2));
  $('#shut').onclick = () => send('close');

  // The clock of a car in repair.
  setInterval(() => {
    const c = open && cars.find((x) => x.id === at), shown = $('#left');
    if (c && busy(c) && shown) {
      shown.textContent = countdown(left(c));
      $('#done').style.width = `${100 * (1 - Math.min(1, left(c) / Math.max(1, Number(c.takes) || 1)))}%`;
    }
  }, 500);

  const fit = () => document.documentElement.style.setProperty('--fit', Math.min(innerWidth / 1600, innerHeight / 900));
  addEventListener('resize', fit); fit();
})();
