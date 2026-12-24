/* Onyx shared screens: the prompt, toasts, menus, forms, progress and the task. It draws what the game's script says. That script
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

  // -------------------------------------------------------------- the game
  const takes = { prompt, toast, menu, progress, task, form: ask, at: (m) => rows.length && light(m.at),
    clear() { prompt({}); progress({}); menu({}); task({}); shut(); [...toasts.keys()].forEach(drop); } };
  addEventListener('message', ({ data: m }) => {
    if (m && typeof m === 'object' && Object.hasOwn(takes, m.type)) takes[m.type](m);
  });

  const fit = () => document.documentElement.style.setProperty('--fit', Math.min(innerWidth / 1600, innerHeight / 900));
  addEventListener('resize', fit); fit();
  send('ready', {});
})();
