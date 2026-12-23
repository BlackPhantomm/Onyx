/* Onyx characters: the page. It shows what the server sent and passes the clicks
 * on. The server checks every one of them again. Created by BlckPhantom */
(() => {
  'use strict';
  const $ = (s) => document.querySelector(s);
  // The game sends an empty list as {}.
  const arr = (v) => (Array.isArray(v) ? v : []);
  const MONTHS = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];

  let open = false, data = {}, slots = [], at = 0, waitEnd = 0;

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
  function icon(d, size = 24) {
    const s = document.createElementNS('http://www.w3.org/2000/svg', 'svg');
    s.setAttribute('viewBox', '0 0 24 24'); s.setAttribute('width', size); s.setAttribute('height', size);
    s.append(path(d, 1.8));
    return s;
  }
  function path(d, width) {
    const p = document.createElementNS('http://www.w3.org/2000/svg', 'path');
    for (const [k, v] of Object.entries({ d, fill: 'none', stroke: 'currentColor', 'stroke-width': width, 'stroke-linecap': 'round', 'stroke-linejoin': 'round' })) p.setAttribute(k, v);
    return p;
  }

  // Height lines around a middle, as on a map. The same number gives the same hill.
  function hill(seed, size, rings, step, width) {
    let s = (Math.abs(Math.trunc(Number(seed) || 0)) * 7919 + 17) % 2147483647;
    const next = () => (s = (s * 16807) % 2147483647) / 2147483647;
    for (let i = 0; i < 4; i++) next();
    const waves = [2, 3, 4, 5].map((n) => ({ n, a: (next() * 0.62) / n, p: next() * Math.PI * 2 }));
    const svg = document.createElementNS('http://www.w3.org/2000/svg', 'svg');
    svg.setAttribute('viewBox', `${-size / 2} ${-size / 2} ${size} ${size}`);
    svg.setAttribute('aria-hidden', 'true');
    for (let r = 1; r <= rings; r++) {
      let d = '';
      const points = 60 + Math.round((r * step) / 3);
      for (let i = 0; i < points; i++) {
        const t = (i / points) * Math.PI * 2;
        const k = r * step * (1 + waves.reduce((sum, w) => sum + w.a * Math.sin(w.n * t + w.p + r * 0.09), 0));
        d += `${i ? 'L' : 'M'}${(Math.cos(t) * k).toFixed(1)} ${(Math.sin(t) * k).toFixed(1)}`;
      }
      svg.append(path(d + 'z', r % 4 ? width : width * 2));
    }
    return svg;
  }

  // ------------------------------------------------------------ to the game
  function send(name, d, waiting) {
    busy(waiting);
    fetch('/act', { method: 'POST', body: JSON.stringify({ name, data: d }) }).catch(() => {});
  }
  // Something is under way: no second click. It never lasts, whatever happens.
  function busy(text) {
    clearTimeout(waitEnd);
    $('#wait').hidden = !text;
    $('#waiting').textContent = text || '';
    if (text) waitEnd = setTimeout(() => { busy(); toast('That took too long. Try again.'); }, 12000);
  }
  function toast(text) {
    const t = el('div.toast', null, String(text));
    $('#toasts').replaceChildren(t);
    setTimeout(() => t.remove(), 5000);
  }

  // -------------------------------------------------------------- the cards
  const cash = (n) => '$' + Math.round(Number(n) || 0).toLocaleString('en-US');
  const day = (birth) => { const [y, m, d] = String(birth).split('-').map(Number); return `${d} ${MONTHS[m - 1] || ''} ${y}`; };
  function ago(t) {
    if (!t) return 'Never';
    const days = Math.floor((Date.now() / 1000 - t) / 86400);
    return days < 1 ? 'Today' : days === 1 ? 'Yesterday' : days < 60 ? `${days} days ago` : `${Math.floor(days / 30)} months ago`;
  }
  const letters = (c) => [c.first, c.last].map((n) => Array.from(String(n))[0] || '').join('').toUpperCase();

  function card(c, i) {
    const money = c.money && typeof c.money === 'object' ? c.money : null;
    const rows = [['Born', day(c.birth)], ['Work', c.job ? c.job.label + (c.job.grade && c.job.hasDuty ? `, ${c.job.grade.label}` : '') : 'New here'],
      c.gang && ['Gang', `${c.gang.label}, ${c.gang.grade.label}`],
      money && ['Cash', cash(money.cash)], money && money.bank !== undefined && ['Bank', cash(money.bank)], ['Played', ago(c.played)]].filter(Boolean);
    return el('article.card', { style: `--i:${i}`, 'data-i': i, onmousemove: () => at !== i && select(i), 'aria-label': c.name },
      el('div.seal', null, hill(c.id, 330, 24, 9.4, 1), el('b', null, letters(c)), el('small', null, 'Nº ' + String(c.id).padStart(5, '0')),
        data.rules.canDelete && el('button.bin', { type: 'button', title: `Delete ${c.name}`, 'aria-label': `Delete ${c.name}`, onclick: () => askDelete(c) }, icon('M4 7h16M9.5 11v6m5-6v6M6 7l1 13h10l1-13M9 7V4h6v3', 20))),
      el('div.id', null, el('h3', null, c.name), el('dl', null, ...rows.flatMap(([k, v]) => [el('dt', null, k), el('dd', null, v)]))),
      el('button.btn', { type: 'button', onfocus: () => select(i), onclick: () => play(c) }, 'Play'));
  }
  const empty = (slot, i) => el('button.card.new', { type: 'button', style: `--i:${i}`, 'data-i': i, onmousemove: () => at !== i && select(i), onfocus: () => select(i), onclick: () => askNew(slot) },
    el('div.hex', null, icon('M12 5v14M5 12h14', 40)), el('span', null, 'New character'), el('small', null, `Slot ${slot}`));

  function select(i) {
    at = i;
    for (const c of document.querySelectorAll('.card')) c.classList.toggle('on', Number(c.dataset.i) === i);
  }
  function play(c) { send('pick', { id: c.id }, `Waking up ${c.first}…`); }
  function press() { const s = slots[at]; if (s) s.c ? play(s.c) : askNew(s.slot); }

  function draw() {
    const list = arr(data.list), rules = data.rules;
    const highest = Math.max(0, ...list.map((c) => c.slot));
    slots = [];
    for (let slot = 1; slot <= Math.max(rules.slots, highest); slot++) {
      const c = list.find((x) => x.slot === slot);
      if (c || (slot <= rules.slots && list.length < rules.slots)) slots.push({ slot, c });
    }
    $('#title').textContent = data.title || 'ONYX';
    $('#count').textContent = `// ${list.length} of ${Math.max(rules.slots, list.length)}`;
    $('#cards').classList.toggle('many', slots.length > 3);
    $('#cards').replaceChildren(...slots.map((s, i) => (s.c ? card(s.c, i) : empty(s.slot, i))));
    // The one they played last comes first to hand.
    const last = list.reduce((a, b) => (b.played > (a ? a.played : 0) ? b : a), null);
    select(Math.max(0, last ? slots.findIndex((s) => s.c === last) : 0));
    keys();
  }
  function keys() {
    const line = $('#ask').hidden ? [['← →', 'choose'], ['ENTER', 'go on']] : [['ENTER', 'go on'], ['ESC', 'back']];
    $('#keys').replaceChildren(...line.flatMap(([k, t]) => [el('b', null, k), ` ${t} `]));
  }

  // ------------------------------------------------------------ the windows
  function show(rose, small, title, ...rest) {
    const form = el(rose ? 'form.rose' : 'form', { novalidate: true, autocomplete: 'off' }, el('div', null, el('small', null, `// ${small}`), el('h2', null, title)), ...rest);
    $('#ask').replaceChildren(form); $('#ask').hidden = false; keys();
    form.querySelector('input').focus();
    return form;
  }
  function hide() { $('#ask').hidden = true; $('#ask').replaceChildren(); keys(); }
  const field = (label, props) => el('label.f', null, el('span', null, label), el('input', { type: 'text', spellcheck: 'false', ...props }));
  const buttons = (yes) => el('div.btns', null, el('button.btn', { type: 'button', onclick: hide }, 'Back'), el('button.btn.main', { type: 'submit' }, yes));

  function askNew(slot) {
    const digits = (n) => ({ maxlength: n, inputmode: 'numeric', oninput() {
      this.value = this.value.replace(/\D/g, '');
      const next = this.closest('label').nextElementSibling;
      if (this.value.length === n && next) next.querySelector('input').select();
    } });
    const { youngest, oldest } = data.rules, year = new Date().getFullYear();
    const bad = el('p.bad', { role: 'alert' });
    const form = show(false, `Slot ${slot}`, 'New character',
      el('div.row', null, field('First name', { name: 'first', maxlength: 20 }), field('Last name', { name: 'last', maxlength: 20 })),
      el('div.row.date', null, field('Birth day', { name: 'd', placeholder: 'DD', ...digits(2) }), field('Month', { name: 'm', placeholder: 'MM', ...digits(2) }), field('Year', { name: 'y', placeholder: `${year - oldest} to ${year - youngest}`, ...digits(4) })),
      bad, buttons('Create'));
    form.onsubmit = (e) => {
      e.preventDefault();
      const v = Object.fromEntries(['first', 'last', 'd', 'm', 'y'].map((k) => [k, form.elements[k].value.trim()]));
      const wrong = (text, k) => { bad.textContent = text; form.elements[k].focus(); };
      if (v.first.length < 2) return wrong('Type a first name, 2 letters or more.', 'first');
      if (v.last.length < 2) return wrong('Type a last name, 2 letters or more.', 'last');
      if (!v.d) return wrong('Type the birth day.', 'd');
      if (!v.m) return wrong('Type the month as a number.', 'm');
      if (v.y.length !== 4) return wrong('Type the year with 4 digits.', 'y');
      bad.textContent = '';
      send('create', { first: v.first, last: v.last, birth: `${v.y}-${v.m.padStart(2, '0')}-${v.d.padStart(2, '0')}`, slot }, 'One moment…');
    };
  }
  function askDelete(c) {
    const input = field(`Type ${c.last} to go on`, { name: 'sure', maxlength: 20 });
    const form = show(true, 'Delete', `Delete ${c.name}?`,
      el('p', null, 'Their money, job and everything they own go with them. A new one may not get any start money.'), input, buttons('Delete'));
    const yes = form.querySelector('[type=submit]'), same = () => form.elements.sure.value.trim().toLowerCase() === String(c.last).toLowerCase();
    yes.disabled = true;
    form.elements.sure.oninput = () => { yes.disabled = !same(); };
    form.onsubmit = (e) => { e.preventDefault(); if (same()) { hide(); send('delete', { id: c.id }, 'One moment…'); } };
  }

  // ---------------------------------------------------------- from the game
  const on = {
    open(m) {
      const d = m.data || {}, first = !open;
      data = { list: arr(d.list), title: d.title, rules: { slots: 3, youngest: 18, oldest: 90, canDelete: false, ...d.rules } };
      for (const [k, v] of Object.entries(d.colours || {})) if (/^(teal|amber|rose)$/.test(k) && /^#[0-9a-f]{3,8}$/i.test(v)) document.documentElement.style.setProperty(`--${k}`, v);
      open = true;
      busy();
      draw();
      $('#stage').hidden = $('#map').hidden = false;
      if (first) { hide(); window.focus(); }
    },
    refused(m) {
      busy();
      const bad = $('#ask .bad');
      if (bad && !$('#ask').hidden) bad.textContent = m.text; else toast(m.text);
    },
    made(m) {
      hide();
      const i = slots.findIndex((s) => s.c && s.c.id === m.id);
      if (i >= 0) select(i);
    },
    close() { open = false; busy(); hide(); $('#stage').hidden = $('#map').hidden = true; $('#toasts').replaceChildren(); },
  };
  addEventListener('message', (e) => { const m = e.data; if (m && typeof m === 'object' && Object.hasOwn(on, m.type)) on[m.type](m); });

  addEventListener('keydown', (e) => {
    if (!open || !$('#wait').hidden) return;
    if (!$('#ask').hidden) { if (e.key === 'Escape') hide(); return; }
    if (e.key === 'ArrowRight' || e.key === 'ArrowLeft') {
      select((at + (e.key === 'ArrowRight' ? 1 : slots.length - 1)) % slots.length);
      const c = document.querySelector('.card.on');
      c.scrollIntoView({ inline: 'nearest', block: 'nearest' });
      if (document.activeElement) document.activeElement.blur();
    } else if (e.key === 'Enter' && (document.activeElement === document.body || !document.activeElement)) { e.preventDefault(); press(); }
  });

  const fit = () => document.documentElement.style.setProperty('--fit', Math.min(innerWidth / 1600, innerHeight / 900));
  addEventListener('resize', fit); fit();
  const land = hill(41, 1600, 26, 34, 1.2);
  land.setAttribute('preserveAspectRatio', 'xMidYMid slice');
  $('#map').append(land);
})();
