'use strict';

// Breite, in der die Original-HTMLs gestaltet wurden (für scharfe Skalierung).
const DESIGN_WIDTH = { id: 900, driver: 1000, vip: 1000, weapon: 900, weapon_ext: 900, weapon_public: 900 };

const DRIVER_CLASSES = {
  AM: 'Mofa', A: 'Motorrad', M: 'Motorrad', B: 'PKW', BE: 'Anhänger',
  C: 'LKW', CE: 'LKW + Anh.', D: 'Bus', T: 'Traktor', H: 'Helikopter', F: 'Flugzeug', S: 'Boot',
};

const wrap = document.getElementById('license-wrap');
const host = document.getElementById('license-host');
const shadow = host.attachShadow({ mode: 'open' });
const templates = {};
let hideTimer = null;
let width = 470;

const esc = (v) => String(v ?? '').replace(/[&<>"']/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));

async function getTemplate(type) {
  if (!templates[type]) {
    const res = await fetch(`cards/${type}.html`);
    templates[type] = await res.text();
  }
  return templates[type];
}

function renderClasses(classes) {
  const list = Array.isArray(classes) ? classes : (classes && typeof classes === 'object' ? Object.values(classes) : []);
  if (!list.length) return '<div class="class">–<small>Keine Klasse</small></div>';
  return list.map((c) => {
    const key = String(c).toUpperCase();
    return `<div class="class">${esc(key)}<small>${esc(DRIVER_CLASSES[key] || '')}</small></div>`;
  }).join('');
}

function fill(tpl, d) {
  const values = {
    firstname: esc(d.firstname), lastname: esc(d.lastname), dob: esc(d.dob), sex: esc(d.sex),
    nationality: esc(d.nationality), expiry: esc(d.expiry), number: esc(d.number),
    signature: esc(d.signature), classes: renderClasses(d.classes),
  };
  return tpl.replace(/\{\{(\w+)\}\}/g, (_, k) => (k in values ? values[k] : ''));
}

function applyLayout(type) {
  const design = DESIGN_WIDTH[type] || 900;
  host.style.width = `${design}px`;
  host.style.transform = `scale(${width / design})`;
  // Höhe des Wrappers an die skalierte Karte anpassen (Seitenverhältnis 1.586)
  wrap.style.height = `${Math.ceil(width / 1.586) + 4}px`;
}

async function show(data) {
  const tpl = await getTemplate(data.type);
  shadow.innerHTML = `<style>:host{display:block;font-family:Arial,Helvetica,sans-serif}</style>` + fill(tpl, data.meta || {});
  applyLayout(data.type);
  clearTimeout(hideTimer);
  wrap.style.display = 'block';
  requestAnimationFrame(() => requestAnimationFrame(() => wrap.classList.add('visible')));
}

function hide() {
  wrap.classList.remove('visible');
  clearTimeout(hideTimer);
  hideTimer = setTimeout(() => { wrap.style.display = 'none'; shadow.innerHTML = ''; }, 260);
}

function setup(cfg) {
  if (!cfg) return;
  wrap.style.left = wrap.style.right = 'auto';
  if (cfg.side === 'right') {
    wrap.style.right = cfg.x || '2%';
    wrap.classList.add('right');
  } else {
    wrap.style.left = cfg.x || '2%';
    wrap.classList.remove('right');
  }
  wrap.style.top = cfg.y || '22%';
  width = Number(cfg.width) || 470;
  wrap.style.width = `${width}px`;
}

window.addEventListener('message', (e) => {
  const d = e.data || {};
  if (d.action === 'setup') setup(d.config);
  else if (d.action === 'show') show(d);
  else if (d.action === 'hide') hide();
});

// Templates vorladen, damit die erste Anzeige sofort erscheint
Object.keys(DESIGN_WIDTH).forEach((t) => getTemplate(t).catch(() => {}));
