/* Onyx shared screens: the prompt, toasts, menus, forms, progress, the task and the job wheel. It draws what the game's script says. That script
 * owns the keys of the menu, prompt and progress; only the form is used here. The server checks every answer. Created by BlckPhantom */
(() => {
  'use strict';
  const $ = (s) => document.querySelector(s);
  // The game sends an empty list as {}.
  const arr = (v) => (Array.isArray(v) ? v : []);
  const str = (v) => (typeof v === 'string' || typeof v === 'number' || typeof v === 'boolean' ? String(v) : '');
  const send = (name, body) => fetch('/' + name, { method: 'POST', body: JSON.stringify(body) }).catch(() => {});

  // el('b.big', { title: 'x', onclick: fn }, child, 'text', ...)
  function el(what, props, ...children) {
    const [tag, ...classes] = what.split('.');
    const e = document.createElement(tag);
    if (classes.length) e.className = classes.join(' ');
    for (const [k, v] of Object.entries(props || {})) {
      if (v === undefined || v === null || v === false) continue;
      if (k.startsWith('on')) e[k] = v; else e.setAttribute(k, v === true ? '' : v);
    }
    e.append(...children.filter((c) => c !== null && c !== undefined && c !== false && c !== ''));
    return e;
  }
  const show = (s, ...children) => {
    $(s).replaceChildren(...children.filter(Boolean));
    $(s).hidden = false;
  };
  const hide = (s) => { $(s).hidden = true; $(s).replaceChildren(); };

  // -------------------------------------------------------------- the prompt and progress
  let asked = false, running = null;
  const low = () => { $('#prompt').hidden = !asked || running !== null; };
  function prompt(m) {
    const title = str(m.title), line = str(m.line);
    asked = !!(title || line);
    show('#prompt', asked && el('span.key', null, str(m.key)), asked && el('div.words', null, title && el('b', null, title), line && el('span', null, line)));
    low();
  }
  function progress(m) {
    cancelAnimationFrame(running);
    running = null;
    const ms = Number(m.ms);
    if (!(ms > 0)) { hide('#progress'); return low(); }
    const percent = el('b', { id: 'percent' }), done = el('i');
    show('#progress', el('div.top', null, el('b', null, str(m.label)), percent), el('div.bar', null, done),
      m.stop && el('div.keys', null, el('b', null, 'X'), 'stop'));
    const from = performance.now();
    const step = () => {
      const part = Math.min(1, Math.max(0, (performance.now() - from) / ms));
      percent.textContent = `${Math.floor(part * 100)}%`;
      done.style.width = `${part * 100}%`;
      running = requestAnimationFrame(step);
    };
    step();
    low();
  }

  // -------------------------------------------------------------- the task
  function task(m) {
    const title = str(m.title), count = Number(m.count);
    if (!title) return hide('#task');
    const done = Number(m.done) || 0;
    show('#task', el('b', null, title), str(m.text) && el('p', null, str(m.text)),
      count > 0 && el('div.tally', null, el('span', null, `${done} / ${count}`),
        el('div.bar', null, el('i', { style: `width:${Math.min(1, Math.max(0, done / count)) * 100}%` }))));
  }

  // -------------------------------------------------------------- the toasts
  const toasts = new Map(); // the words -> { box, timer }
  function drop(words) {
    const t = toasts.get(words);
    if (!t) return;
    clearTimeout(t.timer);
    t.box.remove();
    toasts.delete(words);
  }
  function toast(m) {
    const words = str(m.text);
    if (!words) return;
    let t = toasts.get(words);
    if (t) clearTimeout(t.timer);
    else {
      t = { box: el('div.toast', { 'data-kind': str(m.kind) }, el('span', null, words)) };
      toasts.set(words, t);
      $('#toasts').append(t.box);
      if (toasts.size > 5) drop(toasts.keys().next().value);
    }
    t.timer = setTimeout(() => drop(words), Number(m.ms) > 0 ? Number(m.ms) : 5000);
  }

  // -------------------------------------------------------------- the menu
  let rows = [];
  function light(at) {
    const n = Number(at) - 1, list = $('#items'), row = rows[n];
    rows.forEach((r, i) => r.classList.toggle('on', i === n));
    if (!row) return;
    // Scroll the list, never the page.
    list.scrollTop = Math.max(row.offsetTop + row.offsetHeight - list.clientHeight, Math.min(list.scrollTop, row.offsetTop));
    const long = list.scrollHeight > list.clientHeight + 1;
    $('#count').textContent = long ? `${n + 1} / ${rows.length}` : '';
  }
  function menu(m) {
    if ((m.items ?? m.title ?? null) === null) { rows = []; return hide('#menu'); }
    rows = arr(m.items).map((it) => {
      const tone = it?.tone === 'amber' || it?.tone === 'rose' ? `.${it.tone}` : '';
      return el(`div.it${it?.disabled ? '.no' : ''}${tone}`, null,
        el('div', null, el('b', null, str(it?.label)), str(it?.description) && el('em', null, str(it.description))),
        str(it?.right) && el('u', null, str(it.right)));
    });
    const key = (k, words) => el('span', null, el('b', null, k), words);
    show('#menu', el('h2', null, str(m.title)), str(m.subtitle) && el('div.sub', null, str(m.subtitle)),
      el('div', { id: 'items' }, ...(rows.length ? rows : [el('p.none', null, 'Nothing here')])),
      el('div.keys', null, key('↑ ↓', 'move'), key('ENTER', 'pick'), key('BACKSPACE', m.back ? 'back' : 'close'), el('span', { id: 'count' })));
    light(m.at ?? 1);
  }

  // -------------------------------------------------------------- the form
  let form = null; // { id, fields: [{ f, node, control, read, bad }] }
  const shut = () => { form = null; hide('#form'); };
  function answer(body) {
    const id = form.id;
    shut();
    send('act', { id, ...body });
  }
  const no = () => answer({ no: true });
  function ok() {
    const value = [];
    let first = null;
    for (const part of form.fields) {
      const [v, wrong] = part.read();
      part.bad.textContent = wrong || '';
      part.bad.hidden = !wrong;
      if (wrong) first ||= part; else value.push([part.f.name, v]);
    }
    if (!first) return answer({ value: Object.fromEntries(value) });
    first.control.focus();
    first.node.scrollIntoView({ block: 'nearest' });
  }
  const closeList = () => $('.list')?.remove();

  // Each kind gives { control, shown, read }. read() gives [value] or [value, what is wrong].
  const num = (v) => (v === null || v === undefined || v === '' || !Number.isFinite(Number(v)) ? null : Number(v));
  function number(f, name) {
    const min = num(f.min) ?? -Infinity, max = num(f.max) ?? Infinity;
    const fit = (n) => Math.min(max, Math.max(min, f.decimals ? n : Math.round(n)));
    const input = el('input', { name, inputmode: 'decimal', autocomplete: 'off', placeholder: str(f.placeholder) });
    input.value = str(f.default);
    input.oninput = () => { input.value = input.value.replace(/[^0-9.-]/g, ''); };
    // From empty, the first step goes to the smallest.
    const step = (by) => { const n = num(input.value); input.value = String(fit(n === null ? num(f.min) ?? 0 : Math.round((n + by) * 1e9) / 1e9)); };
    input.onkeydown = (e) => {
      if (e.key !== 'ArrowUp' && e.key !== 'ArrowDown') return;
      e.preventDefault();
      step(e.key === 'ArrowUp' ? 1 : -1);
    };
    const button = (text, label, by) => el('button.step', { type: 'button', tabindex: -1, 'aria-label': label, onmousedown: (e) => e.preventDefault(), onclick: () => step(by) }, text);
    const range = max === Infinity ? `At least ${min}` : min === -Infinity ? `At most ${max}` : `${min} to ${max}`;
    return {
      control: input, shown: el('div.f', null, input, button('−', 'Less', -1), button('+', 'More', 1)),
      read() {
        const n = num(input.value);
        if (n === null) return f.required ? [n, 'Needed'] : [undefined];
        const put = fit(n);
        input.value = String(put);
        return [put, (n < min || n > max) && range];
      },
    };
  }
  function select(f, name) {
    const options = arr(f.options).filter((o) => o && o.value !== undefined);
    let at = options.findIndex((o) => str(o.value) === str(f.default));
    at = Math.max(0, at);
    let lit = at;
    const words = (o) => str(o?.label) || str(o?.value);
    const shown = el('span', null, words(options[at]));
    const control = el('button.f', { type: 'button', name, 'aria-haspopup': 'listbox' }, shown, el('i', null, '▾'));
    const pick = (i) => { at = i; shown.textContent = words(options[i]); closeList(); control.focus(); };
    const mark = (i) => {
      lit = (i + options.length) % options.length;
      const all = [...$('.list').children];
      all.forEach((o, n) => o.classList.toggle('on', n === lit));
      all[lit].scrollIntoView({ block: 'nearest' });
    };
    const isOpen = () => control.nextElementSibling?.className === 'list';
    function open() {
      closeList();
      if (!options.length) return;
      control.after(el('div.list', { role: 'listbox' }, ...options.map((o, i) =>
        el('button.opt', { type: 'button', tabindex: -1, role: 'option', onmousedown: (e) => e.preventDefault(), onclick: () => pick(i) }, words(o)))));
      mark(at);
      $('.list').scrollIntoView({ block: 'nearest' });
    }
    control.onclick = () => (isOpen() ? closeList() : open());
    control.onblur = closeList;
    control.onkeydown = (e) => {
      const up = { ArrowUp: -1, ArrowDown: 1 }[e.key], side = { ArrowLeft: -1, ArrowRight: 1 }[e.key];
      if (e.key === 'Enter' || e.key === ' ') {
        if (!e.repeat) isOpen() ? pick(lit) : open();
      } else if (e.key === 'Escape' && isOpen()) closeList();
      else if (up && isOpen()) mark(lit + up);
      else if (side && !isOpen() && options.length) pick((at + side + options.length) % options.length);
      else return;
      e.preventDefault();
      e.stopPropagation();
    };
    return { control, shown: control, read: () => [options[at]?.value, f.required && !options.length && 'Needed'] };
  }
  function check(f, name, label) {
    const control = el('button.check', { type: 'button', name, role: 'checkbox', 'aria-checked': String(!!f.default) }, el('i'), el('span', null, label));
    const on = () => control.getAttribute('aria-checked') === 'true';
    control.onclick = () => control.setAttribute('aria-checked', String(!on()));
    return { control, shown: control, read: () => [on(), f.required && !on() && 'Needed'] };
  }
  function text(f, name) {
    const min = num(f.min) ?? 0;
    const control = el('input.f', { name, autocomplete: 'off', maxlength: num(f.max) ?? 200, placeholder: str(f.placeholder) });
    control.value = str(f.default);
    return {
      control, shown: control,
      read() {
        const v = control.value;
        if (!v.trim()) return [v, f.required && 'Needed'];
        return [v, v.length < min && `At least ${min} letters`];
      },
    };
  }
  function field(f) {
    const name = str(f.name), label = str(f.label);
    const kind = { number, select, check }[f.type] || text;
    const part = kind(f, name, label);
    const bad = el('p.bad', { hidden: true });
    return { ...part, f: { name }, bad, node: el('div.field', null, f.type !== 'check' && label && el('label', null, label), part.shown, bad) };
  }
  function ask(m) {
    if (m.id === undefined || m.id === null) return shut();
    const fields = arr(m.fields).filter(Boolean).map(field), plain = !fields.length;
    form = { id: m.id, fields };
    const yes = el('button.btn.main', { type: 'button', id: 'yes', onclick: ok }, str(m.yes) || (plain ? 'Yes' : 'OK'));
    const not = el('button.btn', { type: 'button', id: 'no', onclick: no }, str(m.no) || (plain ? 'No' : 'Cancel'));
    const words = str(m.text);
    $('#form').className = plain ? 'pan yesno' : 'pan';
    show('#form', el('h2', null, str(m.title)), words && el(plain ? 'p.say' : 'div.sub', null, words),
      !plain && el('div.body', null, ...fields.map((p) => p.node)), el('div.btns', null, yes, not));
    (fields[0]?.control || yes).focus();
  }
  addEventListener('keydown', (e) => {
    if (!form || (e.key !== 'Enter' && e.key !== 'Escape')) return;
    e.preventDefault();
    if (e.repeat) return;
    if (e.key === 'Escape' || document.activeElement?.id === 'no') no(); else ok();
  });
  // A click beside an open list closes it.
  addEventListener('mousedown', (e) => { if (!e.target.closest('.list, [aria-haspopup]')) closeList(); });

  // -------------------------------------------------------------- the job wheel
  // Only a picture: the game holds the lit line, the page of each arc and the keys.
  // Onyx's own drawings: 24 px grid, one stroke, square ends.
  const ICONS = {
    right: '<path d="M4 12h15M13 6l6 6-6 6"/>',
    left: '<path d="M20 12H5M11 6l-6 6 6 6"/>',
    cross: '<path d="M5.5 5.5l13 13M18.5 5.5l-13 13"/>',
    plus: '<path d="M12 4.5v15M4.5 12h15"/>',
    check: '<path d="M4.5 12.5l5 5L19.5 7"/>',
    car: '<path d="M2.5 16.8v-3.5l3-.8L7.6 8h8.6l3.2 4.5 2.1.8v3.5"/><circle cx="7.3" cy="16.8" r="2.1"/><circle cx="16.9" cy="16.8" r="2.1"/><path d="M9.4 16.8h5.4M2.5 16.8h2.7M19 16.8h2.5"/>',
    pin: '<path d="M12 21.5c-3.8-3.9-6.5-7.4-6.5-11a6.5 6.5 0 0 1 13 0c0 3.6-2.7 7.1-6.5 11z"/><circle cx="12" cy="10.4" r="2.3"/>',
    paper: '<path d="M6 3h8l4 4v14H6z"/><path d="M14 3v4h4M9 12h6M9 16h6"/>',
    person: '<circle cx="12" cy="7.5" r="3.4"/><path d="M5.5 20.5v-1.2a6.5 6.5 0 0 1 13 0v1.2"/>',
    trash: '<path d="M4 6.5h16M9 6.5V3.8h6v2.7M6 6.5l1 14h10l1-14M10 10.5v6M14 10.5v6"/>',
    people: '<circle cx="9" cy="8" r="3.1"/><path d="M3 20.5v-1a6 6 0 0 1 12 0v1"/><path d="M15.5 5.1a3.1 3.1 0 0 1 0 5.8M18 14a6 6 0 0 1 3 5.5v1"/>',
    cash: '<path d="M2.5 6.5h19v11h-19z"/><circle cx="12" cy="12" r="2.7"/><path d="M5.8 12h.4M17.8 12h.4"/>',
    bag: '<path d="M5 8h14l1 12.5H4z"/><path d="M9 8V6.5a3 3 0 0 1 6 0V8"/>',
    star: '<path d="M12 3.5l2.2 5.9 6.4.3-5 4 1.7 6.1-5.3-3.5-5.3 3.5 1.7-6.1-5-4 6.4-.3z"/>',
    send: '<path d="M21 3L3 10.5l7 3.2 3.2 7z"/><path d="M21 3L10 13.7"/>',
    move: '<path d="M12 3v18M3 12h18M9.5 5.5L12 3l2.5 2.5M9.5 18.5L12 21l2.5-2.5M5.5 9.5L3 12l2.5 2.5M18.5 9.5L21 12l-2.5 2.5"/>',
    clock: '<circle cx="12" cy="12" r="9"/><path d="M12 6.8V12l3.6 2.2"/>',
    gear: '<circle cx="12" cy="12" r="6.3"/><circle cx="12" cy="12" r="2.4"/><path d="M12 2.5v3.2M12 18.3v3.2M2.5 12h3.2M18.3 12h3.2M5.3 5.3l2.2 2.2M16.5 16.5l2.2 2.2M5.3 18.7l2.2-2.2M16.5 7.5l2.2-2.2"/>',
    id: '<path d="M2.5 5.5h19v13h-19z"/><circle cx="8" cy="10.6" r="1.9"/><path d="M5 15.6a3 3 0 0 1 6 0M14 10h4.5M14 14h4.5"/>',
    cuffs: '<circle cx="6.4" cy="15.7" r="4.8"/><circle cx="17.6" cy="15.7" r="4.8"/><path class="full" d="M4.7 6.6h3.4v4.3H4.7zM15.9 6.6h3.4v4.3h-3.4z"/><path d="M8.1 8.4q3.9 3.4 7.8 0"/>',
    alert: '<path d="M12 3.5L21.5 20h-19z"/><path d="M12 10v4.6M12 17.2v.3"/>',
    search: '<circle cx="10.5" cy="10.5" r="6.2"/><path d="M15.2 15.2l5.6 5.6"/>',
    info: '<circle cx="12" cy="12" r="9"/><path d="M12 11v5.5M12 7.6v.3"/>',
    bandage: '<g transform="rotate(-45 12 12)"><rect x="2.5" y="8" width="19" height="8" rx="2"/><path d="M9 8v8M15 8v8"/></g><circle class="full" cx="12" cy="12" r="1.1"/>',
    work: '<path d="M3 8h18v12.5H3z"/><path d="M9 8V4.5h6V8M3 13.5h18"/>',
    split: '<path d="M12 21v-7.5L5.5 7M12 13.5L18.5 7M5.5 11.5V7H10M14 7h4.5v4.5"/>',
    shop: '<path d="M3 10l2-6h14l2 6z"/><path d="M4.5 10v10.5h15V10M10 20.5V14h4v6.5"/>',
    shirt: '<path d="M8.5 3.5L3 7l2.4 4 2.1-1.2v10.7h9V9.8l2.1 1.2L21 7l-5.5-3.5a3.5 3.5 0 0 1-7 0z"/>',
    parcel: '<path d="M4 8h16v12.5H4z"/><path d="M4 8l2.2-4.2h11.6L20 8M12 3.8V13"/>',
    medkit: '<path d="M3 8h18v12.5H3z"/><path d="M9 8V4.5h6V8M12 11v6.5M8.8 14.2h6.4"/>',
    lock: '<path d="M5.5 11h13v9.5h-13z"/><path d="M8.5 11V8a3.5 3.5 0 0 1 7 0v3M12 14.5v2.5"/>',
    light: '<path d="M8.6 14.6a6 6 0 1 1 6.8 0l-.4 2.9H9z"/><path d="M10 20.5h4"/>',
    leaf: '<path d="M4.5 19.5c0-9 5.5-15 15-15 0 9.5-5.5 15-15 15z"/><path d="M4.5 19.5l9-9"/>',
    home: '<path d="M3.5 11.5L12 4l8.5 7.5M5.5 10v10.5h13V10M10 20.5v-6h4v6"/>',
    body: '<circle cx="4.8" cy="15.2" r="2.3"/><path d="M8 16.8h7.5l5.5 2M11 16.8l2.2-3.6M2.5 20.8h19"/>',
    // New, drawn as pairs: the same thing, closed and open, in and out, together and apart.
    'cuffs-open': '<circle cx="6.4" cy="15.7" r="4.8"/><path d="M17.2 20.5A4.8 4.8 0 1 1 22.4 15.3"/><path d="M22.4 15.3q1.5 2.6.3 5.4"/><path class="full" d="M4.7 6.6h3.4v4.3H4.7zM15.9 6.6h3.4v4.3h-3.4z"/><path d="M8.1 8.4q3.9 3.4 7.8 0"/>',
    escort: '<circle cx="8" cy="6.5" r="2.4"/><circle cx="16" cy="6.5" r="2.4"/><path d="M4.5 20.5v-4.8a3.5 3.5 0 0 1 7 0v4.8M12.5 20.5v-4.8a3.5 3.5 0 0 1 7 0v4.8"/><path d="M8.5 16.6h7"/>',
    'escort-stop': '<circle cx="5.5" cy="6.5" r="2.4"/><circle cx="18.5" cy="6.5" r="2.4"/><path d="M2.5 20.5v-5a3 3 0 0 1 6 0v5M15.5 20.5v-5a3 3 0 0 1 6 0v5"/><path d="M10.2 13.8l3.6 3.6M13.8 13.8l-3.6 3.6"/>',
    'car-in': '<path d="M2.5 19.2v-2.8l2.8-.7 1.9-3.2h8.4l2.9 3.2 3 .7v2.8"/><circle cx="7.2" cy="19.2" r="1.9"/><circle cx="16.8" cy="19.2" r="1.9"/><path d="M9.1 19.2h5.8"/><path d="M12 2.5v7M8.8 6.6L12 9.8l3.2-3.2"/>',
    'car-out': '<path d="M2.5 19.2v-2.8l2.8-.7 1.9-3.2h8.4l2.9 3.2 3 .7v2.8"/><circle cx="7.2" cy="19.2" r="1.9"/><circle cx="16.8" cy="19.2" r="1.9"/><path d="M9.1 19.2h5.8"/><path d="M12 10V3M8.8 6.2L12 3l3.2 3.2"/>',
    impound: '<path d="M2.5 19.2v-2.8l2.8-.7 1.9-3.2h8.4l2.9 3.2 3 .7v2.8"/><circle cx="7.2" cy="19.2" r="1.9"/><circle cx="16.8" cy="19.2" r="1.9"/><path d="M9.1 19.2h5.8"/><path d="M9.5 2.5h5M12 2.5v4.8a2.3 2.3 0 0 1-4.6 0"/>',
    trunk: '<path d="M2.5 19.2v-3.4l3.5-1.1 2.5-3.5h5.5l2.5 3.5"/><path d="M16.5 14.7l5-5.2"/><path d="M21.5 14.7v4.5h-2.6"/><circle cx="7" cy="19.2" r="1.9"/><circle cx="17" cy="19.2" r="1.9"/><path d="M8.9 19.2h6.2M2.5 19.2h2.6"/>',
    crate: '<path d="M4.5 11.5h15v9h-15z"/><path d="M4.5 11.5l-2-4.5M19.5 11.5l2-4.5M9.5 15.5h5"/>',
    glovebox: '<path d="M3 5.5h18v8H3z"/><path d="M3 13.5l2.5 6h13l2.5-6"/><path d="M10.5 16.5h3"/>',
    licence: '<path d="M2.5 5.5h19v13h-19z"/><path d="M5.5 12.3l2.3 2.3 4-4.6M14.5 10h4M14.5 14h4"/>',
    'id-show': '<path d="M2.5 9.5H15v10H2.5z"/><circle cx="7" cy="13.6" r="1.6"/><path d="M4.6 17.2a2.4 2.4 0 0 1 4.8 0M11.2 13.5h1.6"/><path d="M15.5 8.5L21 3M16.5 3H21v4.5"/>',
    revive: '<path d="M12 20.5L4.6 13a4.7 4.7 0 0 1 6.6-6.6l.8.8.8-.8a4.7 4.7 0 0 1 6.6 6.6z"/><path d="M13 9l-2.6 3.8h3.2L11 16.6"/>',
    more: '<path d="M5 7h14M5 12h14M5 17h14"/>',
  };
  const UNKNOWN = '<circle class="full" cx="12" cy="12" r="3"/>';   // a name Onyx does not know
  const CX = 800, CY = 436;                 // centre of the ring on the 1600 x 900 stage
  const RHUB = 124, RIN = 138, ROUT = 214;  // hub, then a moat, then the wedges
  const POP = 10;                           // the lit wedge moves out by this much
  const ARCL = 7;                           // the line that names an arc runs this far outside the rim
  const JOBHALF = 120, ALLHALF = 44;        // the job arc owns 12 o'clock +-120 degrees, the everyone arc 6 o'clock +-44
  const WMIN = 20, WMAX = 34;               // a wedge is never narrower or wider than this, in degrees
  const HG = 2, CH = 9;                     // half of the gap between wedges; the house chamfer
  const COL = 296, ROWW = 366, ROWH = 48;   // ring side edge of both columns from the centre; row box
  const PITCH = 52, ROW1 = 236;             // row pitch; first job row this far above the centre, last everyone row this far below
  const PARTS = ['#w-head', '#w-hub', '#w-every', '#w-rows', '#w-detail', '#w-foot'];

  const rad = (d) => d * Math.PI / 180, deg = (r) => r * 180 / Math.PI;
  const clamp = (v, lo, hi) => Math.max(lo, Math.min(hi, v));
  const norm = (t) => ((t + 180) % 360 + 360) % 360 - 180;           // -180 .. 180, 0 is 12 o'clock, clockwise
  const pt = (t, r) => [CX + r * Math.sin(rad(t)), CY - r * Math.cos(rad(t))];
  const n2 = (v) => v.toFixed(2);
  const P = (p) => n2(p[0]) + ' ' + n2(p[1]);
  function sv(tag, attrs, ...kids) {
    const e = document.createElementNS('http://www.w3.org/2000/svg', tag);
    for (const k in attrs) e.setAttribute(k, attrs[k]);
    e.append(...kids.filter(Boolean));
    return e;
  }
  // Only the page's own drawings go in as markup.
  const drawing = (name) => (Object.hasOwn(ICONS, name) ? ICONS[name] : UNKNOWN);
  function icon(name, size, x, y) {
    const g = sv('g', { class: 'ico', transform: `translate(${n2(x - size / 2)} ${n2(y - size / 2)}) scale(${size / 24})` });
    g.innerHTML = drawing(name);
    return g;
  }
  function glyph(name, size) {
    const s = sv('svg', { class: 'ico', viewBox: '0 0 24 24', width: size, height: size });
    s.innerHTML = drawing(name);
    s.style.strokeWidth = 1.5;
    return s;
  }
  const cap = (text, what) => el(what || 'span.k', null, el('span', null, text));

  // The two arcs as the game sent them: the job's at the top, everyone's at the bottom.
  function plan(m) {
    const lines = (list, most) => arr(list).filter(Boolean).slice(0, most).map((a) => ({ a, key: str(a.key) }));
    const job = lines(m.job, 12), all = lines(m.all, 4);
    // One wedge width for the whole ring: the widest that lets both arcs stay inside their own span.
    const w = clamp(Math.min(job.length ? 2 * JOBHALF / job.length : WMAX, all.length ? 2 * ALLHALF / all.length : WMAX), WMIN, WMAX);
    const out = [], n = job.length, L = Math.ceil(n / 2), k2 = all.length, ML = Math.ceil(k2 / 2);
    // Job arc: keys run down the left half, then down the right half. Mirror wedges share a line.
    job.forEach((s, i) => { const left = i < L, k = left ? i : i - L, tc = left ? (L - n / 2 - k - .5) * w : (L - n / 2 + k + .5) * w;
      out.push({ ...s, arc: 'job', tc, side: left ? -1 : 1, y: CY - ROW1 + Math.floor(Math.abs(tc) / w + 1e-6) * PITCH }); });
    // Everyone arc: left to right like Z X C V on the keyboard.
    all.forEach((s, k) => { const left = k < ML, tc = 180 + (k2 / 2 - k - .5) * w;
      out.push({ ...s, arc: 'all', tc, side: left ? -1 : 1, y: CY + ROW1 - (left ? ML - 1 - k : k - ML) * PITCH }); });
    const at = str(m.lit);
    for (const s of out) { s.t0 = s.tc - w / 2; s.t1 = s.tc + w / 2; s.off = s.arc === 'job' && m.duty === false; s.no = !!str(s.a.no); s.on = !!at && str(s.a.id) === at; }
    return { w, list: out, job: n, all: k2, iconSize: w < 24 ? 32 : 36 };
  }

  // One wedge: gaps with parallel sides, and the house chamfer on the outer corner nearer 12 o'clock.
  function wedgePath(t0, t1) {
    const d0 = deg(Math.asin(HG / RIN)), d1 = deg(Math.asin(HG / ROUT)), ch = deg(CH / ROUT), right = norm((t0 + t1) / 2) > 0;
    const A = pt(t0 + d0, RIN), B = pt(t1 - d0, RIN), C = pt(t1 - d1, ROUT), D = pt(t0 + d1, ROUT);
    const inner = `M${P(A)}A${RIN} ${RIN} 0 0 1 ${P(B)}`, back = (to) => `A${ROUT} ${ROUT} 0 0 0 ${P(to)}`;
    if (right) { const D1 = [D[0] - CH * Math.sin(rad(t0)), D[1] + CH * Math.cos(rad(t0))]; return `${inner}L${P(C)}${back(pt(t0 + d1 + ch, ROUT))}L${P(D1)}Z`; }
    const C1 = [C[0] - CH * Math.sin(rad(t1)), C[1] + CH * Math.cos(rad(t1))];
    return `${inner}L${P(C1)}L${P(pt(t1 - d1 - ch, ROUT))}${back(D)}Z`;
  }
  const band = (t0, t1, r0, r1) => `M${P(pt(t0, r0))}A${r0} ${r0} 0 ${t1 - t0 > 180 ? 1 : 0} 1 ${P(pt(t1, r0))}L${P(pt(t1, r1))}A${r1} ${r1} 0 ${t1 - t0 > 180 ? 1 : 0} 0 ${P(pt(t0, r1))}Z`;
  const arcLine = (t0, t1, r) => `M${P(pt(t0, r - 6))}L${P(pt(t0, r))}A${r} ${r} 0 ${t1 - t0 > 180 ? 1 : 0} 1 ${P(pt(t1, r))}L${P(pt(t1, r - 6))}`;

  // One leader: level out of the key cap, at most one 45 degree elbow, ending on the wedge's rim.
  function leader(s, w) {
    const R = ROUT + (s.on ? POP : 0), a = Math.abs(norm(s.tc)), dy = s.y - CY;
    const want = Math.abs(dy) <= R ? deg(Math.acos(-dy / R)) : dy < 0 ? 0 : 180;
    const at = clamp(want, Math.max(0, a - .3 * w), Math.min(180, a + .3 * w));
    const x = CX + s.side * R * Math.sin(rad(at)), y = CY - R * Math.cos(rad(at)), end = CX + s.side * (COL + (s.on ? 0 : 10)), rise = Math.abs(y - s.y);
    return rise < .75 ? [[x, s.y], [end, s.y]] : [[x, y], [x + s.side * rise, s.y], [end, s.y]];
  }

  function wheel(m) {
    const ring = $('#w-ring');
    ring.replaceChildren();
    PARTS.forEach(hide);
    const { w, list, job, all, iconSize } = plan(m);
    $('#wheel').hidden = !list.length;
    if (!list.length) { delete window.WHEEL; return; }
    $('#wheel').dataset.tone = ['blue', 'rose'].includes(m.tone) ? m.tone : 'teal';
    const lit = list.find((s) => s.on), problems = [], off = m.duty === false;

    // The ring: a closed rail, the two arcs as quiet tracks on it, one line outside each arc.
    ring.append(sv('circle', { class: 'rail', cx: CX, cy: CY, r: ROUT }), sv('circle', { class: 'rail', cx: CX, cy: CY, r: RIN }));
    if (job) ring.append(sv('path', { class: 'track', d: band(-JOBHALF, JOBHALF, RIN, ROUT) }), sv('path', { class: 'arcl job' + (off ? ' offduty' : ''), d: arcLine(-JOBHALF, JOBHALF, ROUT + ARCL) }));
    if (all) ring.append(sv('path', { class: 'track', d: band(180 - ALLHALF, 180 + ALLHALF, RIN, ROUT) }), sv('path', { class: 'arcl all', d: arcLine(180 - ALLHALF, 180 + ALLHALF, ROUT + ARCL) }));
    ring.append(sv('circle', { class: 'hubdisc', cx: CX, cy: CY, r: RHUB }));
    const jobs = sv('g', { class: off ? 'offduty' : '' }), rest = sv('g', {}), leads = sv('g', {}), rows = [], sent = [];
    ring.append(jobs, rest, leads);
    for (const s of [...list.filter((s) => !s.on), ...list.filter((s) => s.on)]) {
      const out = s.on ? POP : 0, mv = [out * Math.sin(rad(s.tc)), -out * Math.cos(rad(s.tc))], size = iconSize + (s.on ? 4 : 0);
      const ic = pt(s.tc, RIN + 6 + iconSize / 2), kp = pt(s.tc, ROUT - 15), id = str(s.a.id), name = str(s.a.icon);
      const t = sv('text', { x: n2(kp[0]), y: n2(kp[1] + 1) });
      t.textContent = s.key;
      const g = sv('g', { class: 'wedge' + (s.on ? ' on' : '') + (s.off ? ' off' : s.no ? ' no' : ''), transform: `translate(${n2(mv[0])} ${n2(mv[1])})`, 'data-id': id },
        sv('path', { d: wedgePath(s.t0, s.t1) }), icon(name, size, ic[0], ic[1]), t);
      (s.off && !s.on ? jobs : rest).append(g);
      // The label row, in the same top to bottom order as the wedges.
      const style = `left:${s.side < 0 ? CX - COL - ROWW : CX + COL}px;top:${s.y - ROWH / 2}px`;
      rows.push(el(`div.row.${s.side < 0 ? 'L' : 'R'}${s.on ? '.on' : ''}${s.off ? '.dim' : s.no ? '.no' : ''}`, { 'data-id': id, style },
        cap(s.key), el('div.t', null, el('b', null, str(s.a.label)), s.no && !s.off && el('u', null, str(s.a.no)))));
      const pts = leader(s, w), elbow = pts.length === 3 ? Math.abs(pts[1][0] - CX) : 0;
      if (elbow > COL - 4) problems.push('leader has no room: ' + str(s.a.label));
      leads.append(sv('g', { class: s.off ? 'offduty' : '' }, sv('path', { class: 'lead' + (s.on ? ' on' : ''), d: 'M' + pts.map(P).join('L') }),
        !s.on && sv('circle', { class: 'dot', cx: n2(pts[0][0]), cy: n2(pts[0][1]), r: 3 })));
      sent.push({ id, key: s.key, icon: name, known: Object.hasOwn(ICONS, name), arc: s.arc, on: s.on, pts, chord: 2 * RIN * Math.sin(rad(w / 2)) - 2 * HG, iconSize });
    }
    show('#w-rows', ...rows);
    // The one loud path: plate, leader, wedge, this bar across the moat, the lock on the name.
    if (lit) ring.append(sv('path', { class: 'bridge', d: 'M' + P(pt(lit.tc, RHUB)) + 'L' + P(pt(lit.tc, RIN + POP)) }));

    // The hub says what the lit action hits: the action, the target big, how far.
    const people = arr(m.people).filter(Boolean), n = people.length, i = n ? clamp(Math.floor(Number(m.person) || 0), 0, n - 1) : 0;
    const player = lit?.a.target === 'player';
    if (lit) {
      const say = (name, kind, what) => [el(what || 'div.lock', null, el('b', null, name)), kind];
      const who = people[i], next = people[(i + 1) % n];
      let target;
      if (player && who) {
        target = say(str(who.name), el('div.kind', null, glyph('person', 16), `${str(who.far)} away${n > 1 ? `, ${i + 1} of ${n}` : ''}`));
        if (n > 1) target.push(el('div.next', null, cap('Tab', 'span.kc'), el('span', null, 'Next: ', el('b', null, str(next.name)))),
          el('div.far', null, `${str(next.far)} away, ${(i + 1) % n + 1} of ${n}`));
      } else if (player) target = say('Nobody near', el('div.kind', null, `Get within ${Number(lit.a.reach) || 3} m of someone`), 'div.lock.empty');
      else target = say('Just you', el('div.kind', null, 'Nobody else needed'));
      show('#w-hub', el('div.act', null, str(lit.a.label)), ...target);
    }

    // The job arc's name, docked above 12 o'clock. Off duty is said here, once.
    const tab = str(m.tab), how = str(m.how);
    if (tab) {
      show('#w-head', el('div.line', null, el('h2', null, tab), str(m.grade) && el('span.grade', null, str(m.grade)),
        typeof m.duty === 'boolean' && el(`span.duty${off ? '.off' : ''}`, null, off ? 'Off duty' : 'On duty')),
      off && el('div.why', null, 'You are off duty. ' + (how || 'Go on duty to use these.')));
    }
    if (all) { $('#w-every').textContent = 'Everyone'; $('#w-every').hidden = false; }

    // What the lit action does, in one fixed place under the ring. A blocked one says why first.
    const about = str(lit?.a.description);
    if (lit && (about || lit.no)) show('#w-detail', lit.no && el('u', null, lit.off ? 'You are off duty. ' + (how || 'Go on duty first.') : str(lit.a.no)), about && el('span', null, about));

    // Three hints at most. Tab only when a second person is in reach of the lit action.
    const hint = (k, words) => el('span', null, cap(k, 'span.kc'), words);
    show('#w-foot', player && n > 1 && hint('Tab', 'Next person'), hint('Enter', 'Pick'), hint('Esc', 'Close'));

    window.WHEEL = { cx: CX, cy: CY, rhub: RHUB, rin: RIN, rout: ROUT, pop: POP, arcl: ARCL, w, wedges: sent, problems };
  }

  // -------------------------------------------------------------- the game
  const takes = { prompt, toast, menu, progress, task, form: ask, wheel, at: (m) => rows.length && light(m.at),
    clear() { prompt({}); progress({}); menu({}); task({}); shut(); wheel({}); [...toasts.keys()].forEach(drop); } };
  addEventListener('message', ({ data: m }) => {
    if (m && typeof m === 'object' && Object.hasOwn(takes, m.type)) takes[m.type](m);
  });

  const fit = () => document.documentElement.style.setProperty('--fit', Math.min(innerWidth / 1600, innerHeight / 900));
  addEventListener('resize', fit); fit();
  send('ready', {});
})();
