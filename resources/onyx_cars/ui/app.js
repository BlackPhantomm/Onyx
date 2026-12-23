/* Onyx cars: My cars, the garages, the impound lot, the notices and the key to press. It shows what the server sent and passes the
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
  const GARAGE = 'M3 20V9.5L12 4l9 5.5V20M6.5 20v-8h11v8M6.5 14.7h11M6.5 17.3h11';
  const LOT = 'M4 20V8M8 20V8M12 20V8M16 20V8M20 20V8M3 11h18M3 17h18';
  const CLOCK = 'M20 12a8 8 0 1 1-16 0a8 8 0 0 1 16 0M12 7.5V12l3 2';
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
  const busy = (c) => c.state === 'wreck' || c.state === 'tow';
  const out = (c) => c.state === 'out';
  const idle = (c) => out(c) && typeof c.tow_in === 'number';
  // Until the tow truck comes. The server said how long when it sent the car.
  const towIn = (c) => Math.max(0, c.tow_in - (clock() - Number(data.now)));
  const cash = (n) => `$${Math.floor(Number(n) || 0).toLocaleString('en-US')}`;
  const view = () => (data.view === 'garage' || data.view === 'impound' ? data.view : 'cars');
  // Is it in the garage, or the lot, they stand at?
  const here = (c) => (view() === 'garage' ? c.state === 'garage' && c.garage === data.garage?.id : view() === 'impound' && c.state === 'impound');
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
  function state(c) {
    if (view() !== 'cars' && here(c)) return view() === 'impound' ? ['rose', cash(data.price)] : ['teal', 'Here'];
    if (busy(c)) return ['amber', `In repair ${minutes(left(c))}`];
    if (c.state === 'garage') return ['teal', c.garage_name || 'In a garage'];
    if (c.state === 'impound') return ['rose', 'Impounded'];
    if (idle(c)) return ['amber', `Towed in ${minutes(towIn(c))}`];
    if (view() !== 'cars') return ['amber', 'Out'];
    return !c.locked ? ['rose', 'Unlocked'] : only(c) ? ['amber', 'Parked'] : ['teal', 'Locked'];
  }
  function row(c) {
    const [tone, words] = state(c);
    return el(`button.row.${tone}${c.id === at ? '.on' : ''}`, { 'data-k': `car${c.id}`, 'aria-current': c.id === at && 'true', onclick: () => choose(c.id) },
      el('span.a', null, icon(CAR, 30)),
      el('span.who', null, el('b', null, c.label), el('span.mono', null, c.plate + (c.mine ? '' : (view() === 'cars' ? ` · from ${c.owner_name}` : ` · ${c.owner_name}'s`)))),
      el('span.side', null, nth(c) && el('span.tag', null, nth(c)), el('span.st', null, words)));
  }
  const footer = (enter) => $('#keys').replaceChildren(...(cars.length > 1 ? [el('b', null, '↑ ↓'), 'choose a car'] : []), ...(enter ? [el('b', null, 'ENTER'), enter] : []), el('b', null, 'ESC'), 'close');
  function drawPlace() {
    const lot = view() === 'impound', inside = cars.filter(here), rest = cars.filter((c) => !here(c)), c = cars.find((x) => x.id === at);
    $('#list').replaceChildren(...[
      el(`small${lot ? '.rose' : ''}`, null, '// You are at'), el('h2', null, data.garage?.name || (lot ? 'Impound lot' : 'Garage')), ...inside.map(row),
      rest.length && el('small', null, lot ? '// Not here' : '// Somewhere else'), ...rest.map(row)].filter(Boolean));
    footer(!lot && c && here(c) && 'pull it out');
  }
  function drawList() {
    $('#where').textContent = view() === 'cars' ? 'My cars' : view() === 'garage' ? 'Garage' : 'Impound lot';
    if (view() !== 'cars') return drawPlace();
    const own = cars.filter((c) => c.mine), given = cars.filter((c) => !c.mine);
    $('#list').replaceChildren(...(cars.length ? [
      el('small', null, '// Yours'), el('h2', null, own.length === 1 ? '1 car' : `${own.length || 'No'} cars`), ...own.map(row),
      given.length && el('small', null, '// Keys you were given'), ...given.map(row)].filter(Boolean) : []));
    footer();
  }

  // -------------------------------------------------------------- one car
  const button = (what, text, onclick, off) => el(`button.btn${what}`, { 'data-k': text, disabled: off, onclick }, text);
  const stat = (name, value, tone) => el(`div.stat${tone ? `.${tone}` : ''}`, null, el('small', null, name), el('b', null, value));

  function head(c) {
    const where = !out(c) || typeof c.metres !== 'number' ? '' : ` · ${away(c.metres)} from you`;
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
      el('p.say', null, `When it's done, the car comes back whole${data.towing ? ', in its garage' : ' to the last place you parked it'}. The clock keeps going while you're away.`));
  }
  // A card with a picture, two lines, and something on the right.
  const card = (tone, d, name, text, more) => el(`div.card.repair.${tone}`, null,
    el('div.line', null, el('span.a', null, icon(d, 44, 1.6)), el('div', null, el('h2', null, name), el('p.mono', null, text)), more));
  const amount = (name) => el('div.clock', null, name && el('small', null, name), el('p', null, cash(data.price)));
  function waiting(c) {
    const box = card('amber', CLOCK, 'Sitting empty', 'Drive it, or put it in a garage, before the tow truck comes.',
      el('div.clock', null, el('small', null, 'Towed in'), el('p', { id: 'left' }, countdown(towIn(c)))));
    box.append(el('div.bar', null, el('i', { id: 'done', style: `width:${gonePart(c)}%` })));
    return box;
  }
  const gonePart = (c) => 100 * (busy(c) ? 1 - Math.min(1, left(c) / Math.max(1, Number(c.takes) || 1))
    : Math.min(1, towIn(c) / Math.max(1, 60 * (Number(data.tow_after) || 1))));
  const place = (c) => c.garage_name || (c.state === 'impound' ? 'the impound lot' : 'a garage');
  const towed = (c) => (c.since ? `Towed ${when(Number(c.since) - skew)}.` : 'Towed.');
  function stored(c) {
    return c.state === 'garage' ? card('teal', GARAGE, `In ${place(c)}`, 'Go there to pull it out.')
      : card('rose', LOT, 'Impounded', `${towed(c)} Go to the impound lot to get it back.`, amount());
  }
  const showPlace = (c, what) => button(what, c.state === 'garage' ? 'Show the garage' : 'Show the impound lot', () => send('map', { id: c.id }));

  // At a garage or the lot: a car that is in there.
  function drawInside(c) {
    const lot = view() === 'impound', sum = Number(data.price) || 0, since = c.since && when(Number(c.since) - skew);
    const top = el(`div.card.line.${lot ? 'rose' : 'teal'}`, null, el('div.hex.big', null, icon(CAR, 46, 1.5)),
      el('div', null, el('small', null, lot ? '// Impounded' : c.mine ? '// Parked here' : `// ${c.owner_name}'s car`), el('h2', null, c.label),
        el('p.mono', null, c.plate + (since ? ` · ${lot ? 'towed' : 'put away'} ${since}` : ''))), nth(c) && el('span.tag.big', null, nth(c)));
    if (!lot) {
      return [top, el('div.stats.three', null, stat('Fuel', percent(c.fuel)), stat('Parked in', data.garage?.name || '–'), stat('Keys out', c.mine ? arr(c.keys).length : '–')),
        el('div.do.one', null, button('.main', 'Pull it out', () => pull(c))),
        el('p.say', null, 'It comes out on the free spot outside, unlocked.'),
        data.towing && el('p.mono', null, `Once it sits empty outside a garage for ${count(data.tow_after)}, it gets towed.`)];
    }
    const pay = (what, text, account) => button(what, text, () => send('pay', { id: c.id, account }), Number(data[account]) < sum);
    return [top, card('rose', LOT, `Left out for ${count(data.tow_after)}`, "It stays here until you come for it. The price doesn't go up.", amount('To pay')),
      el('div.stats.three', null, stat('Your cash', cash(data.cash), data.cash < sum && 'rose'), stat('Your bank', cash(data.bank), data.bank < sum && 'rose'), stat('Fuel', percent(c.fuel))),
      c.mine && el('div.do.half', null, pay('.main', 'Pay with cash', 'cash'), pay('', 'Pay from the bank', 'bank')),
      c.mine && data.cash < sum && data.bank < sum && el('p.say', null, `You don't have ${cash(sum)} in cash or in the bank. The car waits here.`),
      el('p.mono', null, 'Only the owner can get a car out of the impound lot.')];
  }
  const count = (n) => (Number(n) === 1 ? '1 minute' : `${n} minutes`);
  const pull = (c) => send('out', { id: c.id });
  // At a garage or the lot: a car that is somewhere else.
  function drawElsewhere(c) {
    const lot = view() === 'impound', far = typeof c.metres === 'number' ? `${away(c.metres)} from here. ` : '';
    const map = (text) => button('', text, () => send('map', { id: c.id }));
    if (busy(c)) return [head(c), repair(c)];
    if (out(c)) return [head(c), idle(c) ? waiting(c) : card('amber', CAR, 'Out in the world', `${far}Drive it onto a garage spot to put it away.`), el('div.do.half', null, map('Show it on the map'))];
    return [head(c), c.state === 'garage' ? card('teal', GARAGE, `It's in ${place(c)}`, `${far}You have to go there to pull it out.`)
      : card('rose', LOT, 'Impounded', `${far}${towed(c)} You get it back at the impound lot.`, amount('To pay')),
    el('div.do.half', null, !lot && c.state === 'garage' && button('', 'Pull it out', null, true), map(c.state === 'garage' ? `Show ${place(c)} on the map` : 'Show the impound lot on the map'))];
  }
  function nothing() {
    const [d, name, text] = view() === 'garage' ? [GARAGE, 'Nothing of yours is in here', 'Drive a car you own, or have a key to, onto the garage spot to put it away. F6 shows where your cars are.']
      : [LOT, 'Nothing of yours is in here', 'A car of yours that gets towed comes here.'];
    return el(`div.card${view() === 'impound' ? '.rose' : ''}`, null, el('div.hex.huge', null, icon(d, 54, 1.4)), el('h2', null, name), el('p.say', null, text.replace('F6', (menuKey || 'My cars').toUpperCase())));
  }
  function holders(c) {
    const line = (name, what, more) => el('div.row', null, el('span.a', null, icon(KEY)), el('span.who', null, el('b', null, name), el('span.mono', null, what)), more);
    return el('div.holders', null, el('small.sec', null, '// Who has a key'), el('div.rows', null, line('You', 'Owner'),
      ...arr(c.keys).map((k) => line(k.name, `Since ${day(k.since)}`, el('button.btn.rose.low', { 'data-k': `take${k.holder}`, 'aria-label': `Take back the key from ${k.name}`, onclick: () => askBack(c, k) }, 'Take back')))));
  }
  function drawCar() {
    const box = $('#car'), c = cars.find((x) => x.id === at);
    box.className = c ? '' : view() === 'cars' ? 'none' : 'none empty';
    if (view() !== 'cars') return box.replaceChildren(...(c ? (here(c) ? drawInside(c) : drawElsewhere(c)).filter(Boolean) : [nothing()]));
    if (!c) {
      return box.replaceChildren(el('div.card', null, el('div.hex.huge', null, icon(CAR, 54, 1.4)), el('h2', null, "You don't own a car yet"),
        el('p.say', null, 'Cars you own, and cars you were given a key to, show up here.')));
    }
    const kept = c.state === 'garage' || c.state === 'impound';
    const map = kept ? showPlace(c, '.main') : button(busy(c) ? '' : '.main', 'Show on map', () => send('map', { id: c.id }), busy(c));
    box.replaceChildren(...(c.mine ? [
      head(c),
      idle(c) && waiting(c),
      busy(c) ? repair(c) : kept ? stored(c) : el('div.stats', null, stat('Doors', c.locked ? 'Locked' : 'Unlocked', !c.locked && 'rose'), stat('Body', percent(c.body)), stat('Fuel', percent(c.fuel)), stat('Keys out', arr(c.keys).length)),
      el('div.do', null, map, button('', 'Give a key', () => askGive(c)), button(out(c) ? '.amber' : '', 'Send a tow truck', () => askTow(c), !out(c))),
      holders(c),
      out(c) && el('p.mono', null, 'The lock works from beside the car, not from here.'),
    ] : [
      head(c), busy(c) ? repair(c) : kept ? stored(c) : idle(c) && waiting(c),
      el('p.say', null, 'You can lock it, open it and drive it. Only the owner can give out keys or send a tow truck.'),
      el('div.do', null, map, button('.rose', 'Give the key back', () => send('back', { id: c.id }))),
    ]).filter(Boolean));
  }

  // Drawn again every few seconds: what was scrolled and chosen stays.
  function draw() {
    const k = document.activeElement?.dataset?.k, scrolled = ['#list', '#car'].map((s) => $(s).scrollTop);
    if (!cars.some((c) => c.id === at)) at = (cars.find(here) || (view() === 'cars' ? cars[0] : null))?.id ?? null;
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
    el('p.say', null, data.towing ? `For a car that is stuck, sunk or lost. It goes straight to the impound lot, and you get it back there for ${cash(data.price)}.` : `For a car that is stuck, sunk or lost. It goes to the repair shop for ${Number(data.tow) === 1 ? '1 minute' : `${data.tow} minutes`}, then comes back whole to the last place you parked it.`),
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
  // Under each other, the newest last. More of them stay longer.
  function toast(tone, text) {
    const t = el(`div.toast.${TONES[tone] || 'teal'}`, null, String(text)), all = $('#toasts');
    all.append(t);
    while (all.children.length > 4) all.firstChild.remove();
    setTimeout(() => t.remove(), 3000 + 1500 * all.children.length);
  }

  // -------------------------------------------------------------- the game
  function take(d) {
    data = d || {};
    cars = arr(data.cars);
    // What is in here comes first, as the list shows it: the arrow keys go by this.
    if (view() !== 'cars') cars = [...cars.filter(here), ...cars.filter((c) => !here(c))];
    skew = (Number(data.now) || Date.now() / 1000) - Date.now() / 1000;
    if (dialog && !cars.some((c) => c.id === dialog.id)) shut();
  }
  addEventListener('message', ({ data: m }) => {
    if (!m || typeof m !== 'object') return;
    if (m.type === 'open') {
      if (!open || view() !== (m.data?.view || 'cars')) { shut(); at = null; }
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
    else if (m.type === 'prompt') {
      $('#prompt').replaceChildren(...(m.text ? [el('b', null, String(m.key || '')), el('span', null, String(m.text))] : []));
      $('#prompt').hidden = !m.text;
    }
    else if (m.type === 'close') { open = false; shut(); $('#stage').hidden = true; document.body.classList.remove('open'); }
  });

  addEventListener('keydown', (e) => {
    if (!open) return;
    const name = e.key.toLowerCase(), by = { ArrowDown: 1, ArrowUp: -1 }[e.key];
    if (name === 'escape' && !$('#ask').hidden) shut();
    else if (name === 'escape' || name === menuKey) { if (!e.repeat) send('close'); }
    else if (name === 'enter' && $('#ask').hidden && view() === 'garage' && !document.activeElement?.closest('#car, #shut')) {
      const c = cars.find((x) => x.id === at);
      if (c && here(c) && !e.repeat) pull(c);
    } else if (by && !$('#ask').hidden) dialog?.step?.(by);
    else if (by && cars.length) choose(cars[(cars.findIndex((c) => c.id === at) + by + cars.length) % cars.length].id);
    else return;
    e.preventDefault();
  });
  $('#shut').append(icon(SHUT, 20, 2));
  $('#shut').onclick = () => send('close');

  // The clock of a car in repair, or of one the tow truck comes for.
  setInterval(() => {
    const c = open && cars.find((x) => x.id === at), shown = $('#left');
    if (c && (busy(c) || idle(c)) && shown) {
      shown.textContent = countdown(busy(c) ? left(c) : towIn(c));
      $('#done').style.width = `${gonePart(c)}%`;
    }
  }, 500);

  const fit = () => document.documentElement.style.setProperty('--fit', Math.min(innerWidth / 1600, innerHeight / 900));
  addEventListener('resize', fit); fit();
})();
