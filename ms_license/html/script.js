'use strict';

// Breite, in der die Original-HTMLs gestaltet wurden (für scharfe Skalierung).
const DESIGN_WIDTH = { id: 900, driver: 1000, vip: 1000, weapon: 900, weapon_ext: 900, weapon_public: 900 };

const DRIVER_CLASSES = {
  AM: 'Mofa', A: 'Motorrad', M: 'Motorrad', B: 'PKW', BE: 'Anhänger',
  C: 'LKW', CE: 'LKW + Anh.', D: 'Bus', T: 'Traktor', H: 'Helikopter', F: 'Flugzeug', S: 'Boot',
};

// Lesbarkeit im Spiel: kleine Schriften der Vorlagen anheben (Werte in Design-Pixeln,
// die Karte wird danach auf ca. 70 % verkleinert).
const READABLE_CSS = `
  :host { -webkit-font-smoothing: antialiased; text-rendering: geometricPrecision; }
  label, .field label { font-size: 14px !important; letter-spacing: .06em !important; font-weight: 800 !important; margin-bottom: 4px !important; }
  .field strong, .field strong.small { font-size: 25px !important; font-weight: 800 !important; letter-spacing: .02em !important;
    white-space: nowrap; overflow: hidden; text-overflow: ellipsis; display: block; }
  .cap, .photo-caption, .photocap { font-size: 13px !important; letter-spacing: .08em !important; }
  .photo-id, .holder { font-size: 12px !important; letter-spacing: .08em !important; }
  .sub, .header-copy p, .headcopy p, .brand { font-size: 15px !important; letter-spacing: .1em !important; }
  .number, .header-right, .headright { font-size: 14px !important; letter-spacing: .06em !important; }
  .classTitle, .classesTitle { font-size: 13px !important; letter-spacing: .06em !important; }
  .class { font-size: 22px !important; line-height: 1.1 !important; padding-top: 4px !important; padding-bottom: 4px !important; }
  .class small, .class span { font-size: 12px !important; }
  .classrow { gap: 8px !important; }
  .classrow .class { font-size: 19px !important; padding: 2px 4px !important; display: flex; align-items: baseline; justify-content: center; gap: 8px; }
  .classrow .class small { display: inline; }
  .class b { font-size: 22px !important; }
  .signature { font-size: 30px !important; }
  .siglabel, .signature-label { font-size: 11px !important; letter-spacing: .06em !important; }
  .footright { font-size: 12px !important; }
`;

const wrap = document.getElementById('license-wrap');
const host = document.getElementById('license-host');
const shadow = host.attachShadow({ mode: 'open' });
const templates = {};
let hideTimer = null;
let width = 0;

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

// Breite der Karte auf dem Bildschirm: feste Pixel oder automatisch nach Auflösung
function cardWidth() {
  if (width > 0) return width;
  return Math.round(Math.min(780, Math.max(520, window.innerWidth * 0.34)));
}

function applyLayout(type) {
  const design = DESIGN_WIDTH[type] || 900;
  const w = cardWidth();
  wrap.style.width = `${w}px`;
  host.style.width = `${design}px`;
  // zoom statt transform: Chromium rendert die Schrift in Zielgröße -> schärfer
  host.style.zoom = String(w / design);
  host.style.transform = '';
}

async function show(data) {
  const tpl = await getTemplate(data.type);
  shadow.innerHTML = `<style>:host{display:block;font-family:Arial,Helvetica,sans-serif}</style>` + fill(tpl, data.meta || {})
    + `<style>${READABLE_CSS}</style>`;
  setPhoto((data.meta || {}).photo);
  applyLayout(data.type);
  clearTimeout(hideTimer);
  wrap.style.display = 'block';
  requestAnimationFrame(() => requestAnimationFrame(() => wrap.classList.add('visible')));
}

// Passfoto statt Platzhalter-Silhouette einsetzen
function setPhoto(src) {
  if (typeof src !== 'string' || !/^data:image\/(webp|png|jpeg);base64,/.test(src)) return;
  const box = shadow.querySelector('.photo');
  if (!box) return;
  const img = document.createElement('img');
  img.src = src;
  img.alt = '';
  img.style.cssText = 'width:100%;height:100%;object-fit:cover;object-position:50% 25%;display:block;image-rendering:auto';
  box.replaceChildren(img);
}

const sendPhoto = (image) => fetch(`https://${GetParentResourceName()}/photoCaptured`, {
  method: 'POST',
  headers: { 'Content-Type': 'application/json; charset=UTF-8' },
  body: JSON.stringify({ image }),
}).catch(() => {});

function loadImage(src) {
  return new Promise((resolve, reject) => {
    const img = new Image();
    img.crossOrigin = 'anonymous';
    img.onload = () => resolve(img);
    img.onerror = reject;
    img.src = src;
  });
}

// Leichtes Nachschärfen (Unsharp Mask, 3x3) für knackigere Konturen
function sharpen(ctx, w, h, amount) {
  const src = ctx.getImageData(0, 0, w, h);
  const out = ctx.createImageData(w, h);
  const s = src.data, o = out.data;
  const k = [0, -amount, 0, -amount, 1 + 4 * amount, -amount, 0, -amount, 0];
  for (let y = 0; y < h; y++) {
    for (let x = 0; x < w; x++) {
      const i = (y * w + x) * 4;
      for (let c = 0; c < 3; c++) {
        let v = 0, n = 0;
        for (let ky = -1; ky <= 1; ky++) {
          const yy = Math.min(h - 1, Math.max(0, y + ky));
          for (let kx = -1; kx <= 1; kx++) {
            const xx = Math.min(w - 1, Math.max(0, x + kx));
            v += s[(yy * w + xx) * 4 + c] * k[n++];
          }
        }
        o[i + c] = v < 0 ? 0 : v > 255 ? 255 : v;
      }
      o[i + 3] = s[i + 3];
    }
  }
  ctx.putImageData(out, 0, 0);
}

function encode(canvas) {
  let data = canvas.toDataURL('image/webp', 0.92);
  if (!data.startsWith('data:image/webp')) data = canvas.toDataURL('image/jpeg', 0.92);
  return data;
}

// screenshot-basic: Vollbild -> Passbild im Hochformat (Kopf im oberen Drittel)
async function cropPhoto(image, width, height) {
  try {
    const img = await loadImage(image);
    const W = img.naturalWidth, H = img.naturalHeight;
    const ratio = width / height;
    const cropH = Math.round(H * 0.86);
    const cropW = Math.round(cropH * ratio);
    const sx = Math.round((W - cropW) / 2);
    const sy = Math.max(0, Math.min(H - cropH, Math.round(H / 2 - cropH * 0.42)));
    const c = document.createElement('canvas');
    c.width = width; c.height = height;
    const ctx = c.getContext('2d');
    ctx.imageSmoothingEnabled = true;
    ctx.imageSmoothingQuality = 'high';
    ctx.drawImage(img, sx, sy, cropW, cropH, 0, 0, width, height);
    sharpen(ctx, width, height, 0.25);
    sendPhoto(encode(c));
  } catch (e) {
    sendPhoto(false);
  }
}

// Ausweichlösung: GTA-Headshot (128 px) hochskalieren + schärfen, Hintergrund transparent
async function capturePhoto(txd) {
  try {
    const img = await loadImage(`https://nui-img/${txd}/${txd}?t=${Date.now()}`);
    const size = 384;
    const c = document.createElement('canvas');
    c.width = size; c.height = size;
    const ctx = c.getContext('2d');
    ctx.imageSmoothingEnabled = true;
    ctx.imageSmoothingQuality = 'high';
    ctx.drawImage(img, 0, 0, size, size);
    sharpen(ctx, size, size, 0.45);
    let data = c.toDataURL('image/webp', 0.92);
    if (!data.startsWith('data:image/webp')) data = c.toDataURL('image/png');
    sendPhoto(data);
  } catch (e) {
    sendPhoto(false);
  }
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
  width = Number(cfg.width) || 0; // 0 = automatisch
}

window.addEventListener('message', (e) => {
  const d = e.data || {};
  if (d.action === 'setup') setup(d.config);
  else if (d.action === 'show') show(d);
  else if (d.action === 'hide') hide();
  else if (d.action === 'capture') capturePhoto(d.txd);
  else if (d.action === 'cropPhoto') cropPhoto(d.image, d.width || 360, d.height || 480);
});

// Templates vorladen, damit die erste Anzeige sofort erscheint
Object.keys(DESIGN_WIDTH).forEach((t) => getTemplate(t).catch(() => {}));
