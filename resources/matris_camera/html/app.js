const ROWS = [
  { key: 'enabled', type: 'toggle' },
  { key: 'onFoot', type: 'toggle' },
  { key: 'shoulderAim', type: 'toggle', needs: 'onFoot' },
  { key: 'firstPerson', type: 'toggle', needs: 'onFoot' },
  { key: 'vehicle', type: 'toggle' },
  { key: 'effects', type: 'choice', options: ['off', 'soft', 'normal', 'strong'], needs: 'vehicle' },
  { key: 'distance', type: 'range', step: 0.05, show: v => Math.round(v * 100) + ' %' },
  { key: 'fov', type: 'range', step: 1, show: v => (v > 0 ? '+' : '') + Math.round(v) + '°' },
  { key: 'headBob', type: 'range', step: 0.05, show: v => Math.round(v * 100) + ' %', needs: 'firstPerson' },
  { key: 'sensitivity', type: 'range', step: 0.05, show: v => Math.round(v * 100) + ' %', needs: 'vehicle' },
  { key: 'invertY', type: 'toggle', needs: 'vehicle' },
];

const $ = id => document.getElementById(id);
const inGame = typeof GetParentResourceName === 'function';
let state = null;

function post(name, data = {}) {
  if (!inGame) return;
  fetch(`https://${GetParentResourceName()}/${name}`, { method: 'POST', body: JSON.stringify(data) }).catch(() => {});
}

function el(tag, props = {}, ...children) {
  const node = Object.assign(document.createElement(tag), props);
  node.append(...children);
  return node;
}

function change(key, value) {
  state.values[key] = value;
  post('set', { key, value });
  refresh();
}

function build() {
  const t = state.text;
  $('title').textContent = t.title;
  $('close').setAttribute('aria-label', t.close);
  $('reset').textContent = t.reset;
  $('rows').replaceChildren(...ROWS.map(row => {
    const label = el('span', { textContent: t[row.key] });
    if (state.locks[row.key]) label.append(el('small', { className: 'note', textContent: t.locked }));
    const node = el('div', { className: `row ${row.type}` });
    node.dataset.key = row.key;

    if (row.type === 'toggle') {
      const button = el('button', { type: 'button', className: 'switch' });
      button.setAttribute('role', 'switch');
      button.setAttribute('aria-label', t[row.key]);
      button.onclick = () => change(row.key, !state.values[row.key]);
      node.append(label, button);
    } else if (row.type === 'choice') {
      const group = el('div', { className: 'segments' });
      group.setAttribute('role', 'radiogroup');
      group.setAttribute('aria-label', t[row.key]);
      for (const option of row.options) {
        const button = el('button', { type: 'button', textContent: t[option] });
        button.setAttribute('role', 'radio');
        button.dataset.option = option;
        button.onclick = () => change(row.key, option);
        group.append(button);
      }
      node.append(el('div', { className: 'head' }, label), group);
    } else {
      const [min, max] = state.ranges[row.key];
      const input = el('input', { type: 'range' });
      Object.assign(input, { min, max, step: row.step });
      input.setAttribute('aria-label', t[row.key]);
      input.oninput = () => { state.values[row.key] = +input.value; refresh(); };
      input.onchange = () => change(row.key, +input.value);
      node.append(el('div', { className: 'head' }, label, el('output')), input);
    }
    return node;
  }));
}

function usable(row) {
  const v = state.values;
  if (row.key !== 'enabled' && !v.enabled) return false;
  if (!row.needs) return true;
  return v[row.needs] && usable(ROWS.find(r => r.key === row.needs));
}

function refresh() {
  for (const row of ROWS) {
    const node = document.querySelector(`[data-key="${row.key}"]`);
    const value = state.values[row.key];
    const on = usable(row);
    node.classList.toggle('dim', !on);
    node.querySelectorAll('button, input').forEach(c => { c.disabled = !on || !!state.locks[row.key]; });
    if (row.type === 'toggle') node.querySelector('button').setAttribute('aria-checked', value);
    if (row.type === 'choice') node.querySelectorAll('button').forEach(b => b.setAttribute('aria-checked', b.dataset.option === value));
    if (row.type === 'range') {
      node.querySelector('input').value = value;
      node.querySelector('output').textContent = row.show(value);
    }
  }
}

window.addEventListener('message', ({ data }) => {
  if (data.action === 'open') {
    state = { values: { ...data.values }, locks: data.locks, text: data.text, ranges: data.ranges };
    if (Array.isArray(state.locks)) state.locks = {};
    build();
    refresh();
    $('panel').hidden = false;
  } else if (data.action === 'close') {
    $('panel').hidden = true;
  }
});

$('close').onclick = () => post('close');
$('reset').onclick = () => post('reset');
window.addEventListener('keydown', e => { if (e.key === 'Escape') post('close'); });
