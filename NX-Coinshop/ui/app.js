'use strict';
/* NX-Coinshop UI – keine Timer/Loops im Leerlauf. Animationen laufen nur, solange das Tablet offen ist. */

const IN_GAME = typeof GetParentResourceName === 'function';
const RES = IN_GAME ? GetParentResourceName() : 'NX-Coinshop';
const HOLD_MS = 3000;

const $ = (s, r = document) => r.querySelector(s);
const $$ = (s, r = document) => [...r.querySelectorAll(s)];
const esc = v => String(v ?? '').replace(/[&<>"']/g, c => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#039;' }[c]));
const num = n => Number(n || 0).toLocaleString('de-DE');
const cssUrl = u => String(u || '').replace(/["'()\\\s]/g, c => '%' + c.charCodeAt(0).toString(16));
const initials = n => String(n || '?').split(/\s+/).map(w => w[0] || '').join('').slice(0, 2).toUpperCase() || '?';

/* ---------------------------------------------------------------- Icons */
const ICONS = {
    home: '<path d="M3 10.5 12 3l9 7.5V20a1 1 0 0 1-1 1h-5v-6h-6v6H4a1 1 0 0 1-1-1z"/>',
    crown: '<path d="M3 7l4.5 4L12 4l4.5 7L21 7l-2 12H5z"/>',
    car: '<path d="M5 17h14M3 17v-4l2.2-5.2A2 2 0 0 1 7 6.5h10a2 2 0 0 1 1.8 1.3L21 13v4"/><circle cx="7.5" cy="17" r="2"/><circle cx="16.5" cy="17" r="2"/><path d="M3 13h18"/>',
    box: '<path d="M21 8 12 3 3 8v8l9 5 9-5z"/><path d="M3 8l9 5 9-5M12 13v8"/>',
    gun: '<path d="M3 8h16l2 2v2h-6l-1 2h-3l-1 4H6l1-6H3z"/>',
    star: '<path d="m12 3 2.7 5.6 6.1.9-4.4 4.3 1 6.1L12 17l-5.4 2.9 1-6.1L3.2 9.5l6.1-.9z"/>',
    gift: '<rect x="3" y="8" width="18" height="5" rx="1"/><path d="M5 13v8h14v-8M12 8v13M12 8S10.5 3 8 3.5 7 8 12 8zm0 0s1.5-5 4-4.5S17 8 12 8z"/>',
    shirt: '<path d="M8 3 3 6l2 4 2-1v12h10V9l2 1 2-4-5-3a4 4 0 0 1-8 0z"/>',
    coin: '<circle cx="12" cy="12" r="9"/><path d="M14.5 9.5A3 3 0 0 0 12 8.5c-1.7 0-3 .9-3 2s1.3 1.6 3 2 3 .9 3 2-1.3 2-3 2a3 3 0 0 1-2.6-1M12 7v1.5M12 16.5V18"/>',
    plus: '<path d="M12 5v14M5 12h14"/>', minus: '<path d="M5 12h14"/>', x: '<path d="M18 6 6 18M6 6l12 12"/>',
    search: '<circle cx="11" cy="11" r="7"/><path d="m20 20-3.5-3.5"/>',
    shield: '<path d="M12 3 4 6v6c0 5 3.5 8 8 9 4.5-1 8-4 8-9V6z"/><path d="m9 12 2 2 4-4"/>',
    users: '<circle cx="9" cy="8" r="3.5"/><path d="M2.5 20a6.5 6.5 0 0 1 13 0M16 4.5a3.5 3.5 0 0 1 0 7M21.5 20a6.5 6.5 0 0 0-4-6"/>',
    list: '<path d="M8 6h13M8 12h13M8 18h13M3 6h.01M3 12h.01M3 18h.01"/>',
    palette: '<path d="M12 3a9 9 0 1 0 0 18c1 0 1.5-.8 1.5-1.5 0-1.3-1-1.5-1-2.5S13.3 15 14.5 15H17a4 4 0 0 0 4-4c0-4.4-4-8-9-8z"/><circle cx="7.5" cy="11" r="1"/><circle cx="10" cy="7" r="1"/><circle cx="15" cy="7.5" r="1"/>',
    refresh: '<path d="M21 12a9 9 0 0 1-15.5 6.2L3 16M3 12a9 9 0 0 1 15.5-6.2L21 8M21 3v5h-5M3 21v-5h5"/>',
    trash: '<path d="M3 6h18M8 6V4h8v2M6 6l1 15h10l1-15"/>',
    up: '<path d="m6 15 6-6 6 6"/>', down: '<path d="m6 9 6 6 6-6"/>',
    copy: '<rect x="9" y="9" width="12" height="12" rx="2"/><path d="M5 15V5a2 2 0 0 1 2-2h10"/>',
    check: '<path d="m5 12 5 5 9-10"/>', cart: '<circle cx="9" cy="20" r="1.5"/><circle cx="18" cy="20" r="1.5"/><path d="M2 3h3l2.7 12.4a1 1 0 0 0 1 .8h9.6a1 1 0 0 0 1-.8L21 7H6"/>',
    back: '<path d="M15 18l-6-6 6-6"/>', ext: '<path d="M14 4h6v6M20 4l-9 9M18 14v5a1 1 0 0 1-1 1H5a1 1 0 0 1-1-1V7a1 1 0 0 1 1-1h5"/>',
    lock: '<rect x="4" y="11" width="16" height="10" rx="2"/><path d="M8 11V7a4 4 0 0 1 8 0v4"/>',
    info: '<circle cx="12" cy="12" r="9"/><path d="M12 8h.01M11 12h1v5h1"/>', alert: '<path d="M12 3 2 20h20z"/><path d="M12 10v4M12 17h.01"/>',
    discord: '<path d="M8 8.5c2.7-1 5.3-1 8 0M7.5 16c3 1.3 6 1.3 9 0M6.5 6.5 8 5l2 1h4l2-1 1.5 1.5c1.7 3 2.3 6.3 2 10l-3 2-1.5-2h-6L7.5 18.5l-3-2c-.3-3.7.3-7 2-10z"/><circle cx="9.5" cy="12" r="1"/><circle cx="14.5" cy="12" r="1"/>',
    id: '<rect x="3" y="5" width="18" height="14" rx="2"/><circle cx="9" cy="11" r="2"/><path d="M6 16c.5-1.5 1.6-2 3-2s2.5.5 3 2M15 10h3M15 13h3"/>',
    server: '<rect x="3" y="4" width="18" height="7" rx="1.5"/><rect x="3" y="13" width="18" height="7" rx="1.5"/><path d="M7 7.5h.01M7 16.5h.01"/>',
    edit: '<path d="M4 20h4L19 9l-4-4L4 16z"/>', sparkle: '<path d="M12 3v4M12 17v4M3 12h4M17 12h4M6 6l2.5 2.5M15.5 15.5 18 18M6 18l2.5-2.5M15.5 8.5 18 6"/>'
};
const ic = (n, cls = '') => `<i data-icon class="${cls}"><svg class="ic" viewBox="0 0 24 24">${ICONS[n] || ICONS.star}</svg></i>`;
function hydrate(root = document) {
    $$('i[data-icon]', root).forEach(el => {
        if (el.firstChild) return;
        el.innerHTML = `<svg class="ic" viewBox="0 0 24 24">${ICONS[el.dataset.icon] || ICONS.star}</svg>`;
    });
}

/* ---------------------------------------------------------------- State */
const S = {
    open: false, data: null, view: 'home', search: '', balance: 0, shownBalance: 0,
    hold: null, modalBusy: false,
    a: {
        open: false, tab: 'players', ov: null, field: 'auto', query: '', res: null, sel: null, mode: 'add',
        item: null, pkg: null, logFilter: 'all', design: null
    }
};

/* ---------------------------------------------------------------- Bridge */
function call(name, payload = {}) {
    if (!IN_GAME) return Mock.call(name, payload);
    return fetch(`https://${RES}/call`, { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify({ name, payload }) })
        .then(r => r.json()).catch(() => ({ ok: false, error: 'Verbindung fehlgeschlagen.' }));
}
function post(endpoint, payload = {}) {
    if (!IN_GAME) return;
    fetch(`https://${RES}/${endpoint}`, { method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify(payload) }).catch(() => {});
}
function openUrl(url) {
    if (!url) return toast('Kein Shop-Link hinterlegt.', 'error');
    if (window.invokeNative) window.invokeNative('openUrl', url);
    else window.open(url, '_blank');
    toast('Der Shop wurde in deinem Browser geöffnet.', 'info');
}

window.addEventListener('message', e => {
    const m = e.data || {};
    if (m.action === 'open') openShop(m.view);
    else if (m.action === 'close') closeShop(true);
    else if (m.action === 'balance') setBalance(m.balance);
    else if (m.action === 'notify' && m.notice) toast(m.notice.text, m.notice.type);
    else if (m.action === 'refresh') refresh();
    else if (m.action === 'openUrl') openUrl(m.url);
});

/* ---------------------------------------------------------------- Öffnen / Schließen */
async function openShop(view) {
    const root = $('#root');
    S.open = true;
    root.classList.add('visible');
    requestAnimationFrame(() => requestAnimationFrame(() => root.classList.add('shown')));
    if (!S.data) $('#view').innerHTML = '<div class="skeleton" style="height:14rem"></div>';
    await refresh();
    if (view === 'admin') {
        if (S.data && S.data.admin) openAdmin();
        else toast('Keine Berechtigung für das Admin-Panel.', 'error');
    }
}

function closeShop(fromGame) {
    if (!S.open) return;
    S.open = false;
    closeModal(true);
    const root = $('#root');
    root.classList.remove('shown');
    setTimeout(() => { if (!S.open) { root.classList.remove('visible'); closeAdmin(true); } }, 380);
    if (!fromGame) post('close');
}

async function refresh() {
    const r = await call('getData');
    if (!r || !r.ok) return toast((r && r.error) || 'Daten konnten nicht geladen werden.', 'error');
    S.data = r.data;
    document.body.classList.toggle('is-admin', !!r.data.admin);
    applyTheme(r.data.theme);
    applyBranding(r.data.branding);
    $('#userName').textContent = r.data.name || 'Spieler';
    $('#userAvatar').textContent = initials(r.data.name);
    $('#walletLabel').textContent = `DEINE ${String(r.data.currency || 'Coins').toUpperCase()}`;
    setBalance(r.data.balance, true);
    renderNav();
    renderView(false);
    if (S.a.open) loadAdmin();
}

/* ---------------------------------------------------------------- Theme / Branding */
function hexRgb(h) {
    const m = /^#?([\da-f]{2})([\da-f]{2})([\da-f]{2})$/i.exec(h || '');
    return m ? `${parseInt(m[1], 16)}, ${parseInt(m[2], 16)}, ${parseInt(m[3], 16)}` : '0, 0, 0';
}
function applyTheme(t) {
    if (!t) return;
    const root = document.documentElement.style;
    const map = { primary: 'primary', secondary: 'secondary', accent: 'accent', background: 'bg', surface: 'surface', text: 'text', muted: 'muted' };
    Object.entries(map).forEach(([k, v]) => {
        if (!t[k]) return;
        root.setProperty(`--${v}`, t[k]);
        root.setProperty(`--${v}-rgb`, hexRgb(t[k]));
    });
}
function applyBranding(b) {
    if (!b) return;
    $('#brandLogo').textContent = b.logo || 'M';
    $('#brandName').textContent = b.serverName || '';
    $('#brandTag').textContent = b.tagline || '';
    $$('[data-coin]').forEach(c => c.textContent = (b.logo || 'C').slice(0, 1));
}
const coinHtml = (cls = '') => `<span class="coin ${cls}">${esc(((S.data && S.data.branding && S.data.branding.logo) || 'C').slice(0, 1))}</span>`;

/* ---------------------------------------------------------------- Guthaben mit Hochzähl-Animation */
let balRaf = 0;
function setBalance(value, silent) {
    value = Math.max(0, Number(value) || 0);
    const from = S.shownBalance, el = $('#balance');
    S.balance = value;
    cancelAnimationFrame(balRaf);
    if (silent || from === value || !S.open) {
        S.shownBalance = value; el.textContent = num(value);
    } else {
        const start = performance.now(), dur = 700;
        const step = t => {
            const p = Math.min(1, (t - start) / dur), e = 1 - Math.pow(1 - p, 3);
            S.shownBalance = Math.round(from + (value - from) * e);
            el.textContent = num(S.shownBalance);
            if (p < 1) balRaf = requestAnimationFrame(step);
        };
        balRaf = requestAnimationFrame(step);
        el.classList.remove('bump'); void el.offsetWidth; el.classList.add('bump');
    }
    if (S.data) renderView(false, true);
}

/* ---------------------------------------------------------------- Navigation */
function catIcon(id) {
    const c = (S.data.categories || []).find(x => x.id === id);
    return (c && c.icon) || 'box';
}
function renderNav() {
    const d = S.data, items = (d.items || []).filter(i => !i.disabled);
    const count = id => items.filter(i => i.category === id).length;
    let h = `<button class="nav-item" data-goto="home">${ic('home')}<span>Übersicht</span><span class="nav-count">${items.length}</span></button>`;
    h += '<div class="nav-label">KATEGORIEN</div>';
    (d.categories || []).forEach(c => {
        h += `<button class="nav-item" data-goto="${esc(c.id)}">${ic(c.icon)}<span>${esc(c.label)}</span><span class="nav-count">${count(c.id)}</span></button>`;
    });
    h += `<div class="nav-sep"></div><button class="nav-item" data-goto="coins">${ic('coin')}<span>${esc(d.currency || 'Coins')} aufladen</span></button>`;
    $('#nav').innerHTML = h;
    markNav();
}
function markNav() { $$('#nav .nav-item').forEach(b => b.classList.toggle('active', b.dataset.goto === S.view)); }

function go(view) {
    if (S.view === view && !S.search) return;
    S.view = view; S.search = ''; $('#search').value = '';
    markNav();
    renderView(true);
}

/* ---------------------------------------------------------------- Shop-Ansichten */
function cardHtml(it, i) {
    const short = S.balance < it.price;
    const media = it.image ? `<div class="img" style="background-image:url(&quot;${esc(cssUrl(it.image))}&quot;)"></div>` : ic(catIcon(it.category), 'cat-icon');
    const cat = (S.data.categories || []).find(c => c.id === it.category);
    return `<article class="card ${it.featured ? 'featured' : ''}" data-buy="${esc(it.id)}" style="animation-delay:${Math.min(i, 12) * 45}ms">
        <div class="card-media">${media}<div class="card-shine"></div>
            <div class="card-badges">${it.featured ? `<span class="pill gold">${ic('star')}BELIEBT</span>` : ''}${it.badge ? `<span class="pill">${esc(it.badge)}</span>` : ''}</div>
        </div>
        <div class="card-body">
            <small>${esc(cat ? cat.label.toUpperCase() : 'SHOP')}</small>
            <h4>${esc(it.name)}</h4>
            <p>${esc(it.description)}</p>
            <div class="card-foot">
                <span class="price ${short ? 'short' : ''}">${coinHtml('sm')}${num(it.price)}</span>
                <span class="buy-mini ${short ? 'locked' : ''}">${short ? ic('lock') + 'Zu wenig' : ic('cart') + 'Kaufen'}</span>
            </div>
        </div>
    </article>`;
}
const gridHtml = list => list.length ? `<div class="grid">${list.map(cardHtml).join('')}</div>`
    : `<div class="empty">${ic('search')}<strong>Nichts gefunden</strong><span>Hier gibt es gerade keine Artikel.</span></div>`;

function renderView(animateTitle, quiet) {
    const d = S.data; if (!d) return;
    const items = (d.items || []).filter(i => !i.disabled);
    const view = $('#view');
    const keepScroll = quiet ? view.scrollTop : 0;
    let title = 'Übersicht', crumb = 'COINSHOP', html = '';
    const q = S.search.trim().toLowerCase();

    if (q) {
        title = 'Suche'; crumb = `„${S.search.trim()}“`;
        const list = items.filter(i => (i.name + ' ' + (i.description || '')).toLowerCase().includes(q));
        html = `<div class="section-head"><h3>${ic('search')}Suchergebnisse</h3><small>${list.length} Treffer</small></div>` + gridHtml(list);
    } else if (S.view === 'home') {
        const b = d.branding || {};
        const feat = items.filter(i => i.featured);
        html = `<section class="hero ${b.bannerImage ? 'has-image' : ''}" ${b.bannerImage ? `style="background-image:url(&quot;${esc(cssUrl(b.bannerImage))}&quot;)"` : ''}>
            <div class="hero-grid"></div><span class="hero-orb o1"></span><span class="hero-orb o2"></span><span class="hero-orb o3"></span>
            ${b.bannerImage ? '' : `<div class="hero-coins">${coinHtml('c1')}${coinHtml('c2')}${coinHtml('c3')}</div>`}
            <div class="hero-copy"><span class="pill">${ic('sparkle')}SERVER AKTION</span><h2>${esc(b.bannerTitle)}</h2><p>${esc(b.bannerText)}</p>
            <button class="btn gold" data-goto="coins">${ic('coin')}${esc(d.currency || 'Coins')} aufladen</button></div>
        </section>`;
        if (feat.length) html += `<div class="section-head"><h3>${ic('star')}Beliebt</h3><small>Die Favoriten der Community</small></div><div class="grid">${feat.map(cardHtml).join('')}</div><div class="section-gap"></div>`;
        html += `<div class="section-head"><h3>${ic('box')}Alle Artikel</h3><small>${items.length} Artikel</small></div>` + gridHtml(items);
    } else if (S.view === 'coins') {
        title = `${d.currency || 'Coins'} aufladen`; crumb = 'SUPPORT';
        const pk = d.packages || [];
        html = `<div class="section-head"><h3>${ic('coin')}Coin-Pakete</h3><small>Sicher bezahlen über unseren Webshop</small></div>`;
        html += pk.length ? `<div class="pkg-grid">${pk.map((p, i) => `
            <article class="pkg ${p.featured ? 'featured' : ''}" style="animation-delay:${i * 60}ms">
                ${p.featured ? '<span class="ribbon">BELIEBT</span>' : ''}
                <div class="pkg-stack">${coinHtml('lg').replace('class="coin lg"', 'class="coin lg" style="top:2.2rem;margin-left:-2.1rem"')}${coinHtml('lg').replace('class="coin lg"', 'class="coin lg" style="top:1.2rem;margin-left:-.8rem"')}${coinHtml('lg').replace('class="coin lg"', 'class="coin lg" style="top:2rem;margin-left:.4rem"')}</div>
                <h4>${esc(p.name)}</h4><strong class="amount">${num(p.coins)}</strong>
                <div class="bonus">${esc(p.bonus || '')}</div>
                <button class="btn ${p.featured ? 'gold' : ''}" data-pkg="${esc(p.id)}">${ic('ext')}${esc(p.price)}</button>
            </article>`).join('')}</div>` : `<div class="empty">${ic('coin')}<strong>Keine Pakete</strong><span>Ein Admin kann Pakete im Admin-Panel anlegen.</span></div>`;
        html += `<div class="info-banner">${ic('info')}<span>Nach dem Kauf im Webshop werden die ${esc(d.currency || 'Coins')} automatisch gutgeschrieben, sobald du auf dem Server bist. Bei Problemen melde dich im Support.</span></div>`;
    } else {
        const c = (d.categories || []).find(x => x.id === S.view);
        title = c ? c.label : 'Kategorie'; crumb = 'KATEGORIE';
        html = gridHtml(items.filter(i => i.category === S.view));
    }

    view.innerHTML = html;
    if (quiet) { $$('.card,.pkg,.hero', view).forEach(e => e.style.animation = 'none'); view.scrollTop = keepScroll; }
    else view.scrollTop = 0;
    const h1 = $('#pageTitle');
    if (h1.textContent !== title) { h1.textContent = title; if (animateTitle) { h1.classList.remove('swap'); void h1.offsetWidth; h1.classList.add('swap'); } }
    $('#crumb').textContent = crumb;
}

/* ---------------------------------------------------------------- Kauf-Dialog mit 3-Sekunden-Halten */
function openBuy(id) {
    const it = (S.data.items || []).find(i => i.id === id);
    if (!it) return;
    const after = S.balance - it.price, short = after < 0;
    const media = it.image ? `<div class="img" style="background-image:url(&quot;${esc(cssUrl(it.image))}&quot;)"></div>` : ic(catIcon(it.category), 'cat-icon');
    $('#modalCard').innerHTML = `
        <div class="m-media">${media}<button class="m-close" data-act="closeModal">${ic('x')}</button></div>
        <div class="m-body">
            <small>${it.featured ? 'BELIEBTER ARTIKEL' : 'ARTIKEL'}</small>
            <h3>${esc(it.name)}</h3>
            <p>${esc(it.description)}</p>
            <div class="m-summary">
                <div class="m-row"><span>Preis</span><strong>${coinHtml('sm')}${num(it.price)}</strong></div>
                <div class="m-row"><span>Dein Guthaben</span><strong>${coinHtml('sm')}${num(S.balance)}</strong></div>
                <div class="m-row"><span>Danach</span><strong class="${short ? 'neg' : ''}">${coinHtml('sm')}${short ? '−' + num(-after) : num(after)}</strong></div>
            </div>
            <button class="hold ${short ? 'locked' : ''}" id="holdBtn">
                <span class="fill"></span>
                <span class="label">${short ? ic('lock') + '<span class="hint">Nicht genug ' + esc(S.data.currency) + '</span>'
                    : '<svg class="ring" viewBox="0 0 24 24"><circle class="bg" cx="12" cy="12" r="10"/><circle class="fg" cx="12" cy="12" r="10"/></svg><span class="hint">Gedrückt halten zum Kaufen</span>'}</span>
            </button>
            <div class="hold-sub">${short ? `<a href="#" data-goto="coins" data-act="closeModal" style="color:var(--accent)">Jetzt ${esc(S.data.currency)} aufladen →</a>` : 'Halte den Button 3 Sekunden gedrückt (Maus oder Leertaste)'}</div>
        </div>`;
    const m = $('#modal');
    m.classList.remove('closing'); m.classList.add('open'); m.setAttribute('aria-hidden', 'false');
    S.modalBusy = false;
    if (!short) S.hold = bindHold($('#holdBtn'), () => doPurchase(it));
}

function bindHold(btn, onDone) {
    const fill = $('.fill', btn), ring = $('.ring .fg', btn), hint = $('.hint', btn);
    const C = 62.83, idle = hint.textContent;
    let progress = 0, holding = false, done = false, start = 0, raf = 0, last = 0;
    const draw = () => { fill.style.transform = `scaleX(${progress})`; ring.style.strokeDashoffset = C * (1 - progress); };
    const tick = t => {
        const dt = last ? t - last : 16; last = t;
        if (holding) {
            progress = Math.min(1, (t - start) / HOLD_MS);
            btn.classList.toggle('late', progress > .66);
            hint.textContent = `Halten … ${Math.max(1, Math.ceil((1 - progress) * HOLD_MS / 1000))}`;
        } else {
            progress = Math.max(0, progress - dt / 350);
        }
        draw();
        if (holding && progress >= 1) {
            holding = false; done = true; btn.classList.remove('holding', 'late');
            hint.textContent = 'Wird gekauft …';
            onDone();
            return;
        }
        if (holding || progress > 0) raf = requestAnimationFrame(tick);
        else { raf = 0; last = 0; }
    };
    const api = {
        down() {
            if (done || holding) return;
            holding = true; last = 0;
            start = performance.now() - progress * HOLD_MS;
            btn.classList.add('holding');
            if (!raf) raf = requestAnimationFrame(tick);
        },
        up() {
            if (!holding) return;
            holding = false; btn.classList.remove('holding', 'late');
            if (progress < 1) hint.textContent = progress > .05 ? 'Zu früh losgelassen – 3 Sek. halten' : idle;
            if (!raf) raf = requestAnimationFrame(tick);
        },
        reset() { done = false; holding = false; progress = 0; cancelAnimationFrame(raf); raf = 0; draw(); hint.textContent = idle; btn.classList.remove('busy'); },
        stop() { holding = false; cancelAnimationFrame(raf); raf = 0; }
    };
    btn.addEventListener('pointerdown', e => { if (e.button === 0) api.down(); });
    btn.addEventListener('pointerleave', api.up);
    return api;
}
window.addEventListener('pointerup', () => S.hold && S.hold.up());

async function doPurchase(it) {
    S.modalBusy = true;
    const btn = $('#holdBtn');
    btn.classList.add('busy');
    $('.label', btn).innerHTML = '<span class="spinner"></span><span class="hint">Wird gekauft …</span>';
    const r = await call('purchase', { itemId: it.id });
    S.modalBusy = false;
    if (r && typeof r.balance === 'number') setBalance(r.balance);
    if (!r || !r.ok) {
        toast((r && r.error) || 'Kauf fehlgeschlagen.', 'error');
        if ($('#holdBtn')) openBuy(it.id);
        return;
    }
    if (S.hold) S.hold.stop();
    S.hold = null;
    let burst = '';
    for (let i = 0; i < 18; i++) {
        const a = (Math.PI * 2 * i) / 18 + Math.random() * .3, d = 6 + Math.random() * 6;
        burst += `<span class="coin sm" style="--x:${(Math.cos(a) * d).toFixed(2)}rem;--y:${(Math.sin(a) * d).toFixed(2)}rem;--r:${Math.round(Math.random() * 720 - 360)}deg;animation-delay:${(Math.random() * .15).toFixed(2)}s">${esc((S.data.branding.logo || 'C').slice(0, 1))}</span>`;
    }
    $('#modalCard').innerHTML = `<div class="success"><div class="burst">${burst}</div>
        <div class="success-check"><svg viewBox="0 0 24 24"><path d="m5 12 5 5 9-10"/></svg></div>
        <h3>Kauf erfolgreich!</h3><p>${esc(it.name)} gehört jetzt dir.<br>Neues Guthaben: <b>${num(r.balance)} ${esc(S.data.currency)}</b></p>
        <button class="btn" data-act="closeModal">${ic('check')}Super!</button></div>`;
}

function closeModal(instant) {
    const m = $('#modal');
    if (!m.classList.contains('open') || S.modalBusy) return;
    if (S.hold) { S.hold.stop(); S.hold = null; }
    if (instant) { m.classList.remove('open', 'closing'); return; }
    m.classList.add('closing');
    setTimeout(() => m.classList.remove('open', 'closing'), 200);
}

/* ---------------------------------------------------------------- Toasts */
function toast(text, type = 'info') {
    if (!text) return;
    const el = document.createElement('div');
    el.className = `toast ${type}`;
    el.innerHTML = `<span class="t-icon">${ic(type === 'success' ? 'check' : type === 'error' ? 'alert' : 'info')}</span><span>${esc(text)}</span><span class="t-bar"></span>`;
    $('#toasts').appendChild(el);
    setTimeout(() => { el.classList.add('out'); setTimeout(() => el.remove(), 300); }, 3600);
    while ($('#toasts').children.length > 4) $('#toasts').firstChild.remove();
}

function copyText(t) {
    const ta = document.createElement('textarea');
    ta.value = t; document.body.appendChild(ta); ta.select();
    try { document.execCommand('copy'); toast('In die Zwischenablage kopiert.', 'success'); } catch (e) { /* ignore */ }
    ta.remove();
}

/* Zweistufige Bestätigung für Löschen */
function confirmClick(el, fn) {
    if (el.dataset.armed) { delete el.dataset.armed; fn(); return; }
    el.dataset.armed = '1';
    const old = el.innerHTML;
    el.innerHTML = ic('alert') + 'Wirklich?';
    setTimeout(() => { if (el.dataset.armed) { delete el.dataset.armed; el.innerHTML = old; } }, 3000);
}

/* ================================================================== ADMIN */
const TITLES = { players: 'Spieler & Coins', items: 'Artikel', packages: 'Coin-Pakete', design: 'Design', logs: 'Logs' };

function openAdmin() {
    S.a.open = true;
    $('#admin').classList.add('open');
    $('#admin').setAttribute('aria-hidden', 'false');
    loadAdmin();
}
function closeAdmin(silent) {
    S.a.open = false;
    $('#admin').classList.remove('open');
    $('#admin').setAttribute('aria-hidden', 'true');
    if (S.data) applyTheme(S.data.theme);
    S.a.design = null;
    if (!silent && S.data) renderView(false, true);
}
async function loadAdmin() {
    const btn = $('#adminRefresh');
    btn.classList.remove('spin'); void btn.offsetWidth; btn.classList.add('spin');
    const r = await call('admin:overview');
    if (!r || !r.ok) { toast((r && r.error) || 'Keine Berechtigung.', 'error'); return closeAdmin(); }
    S.a.ov = r;
    if (S.a.sel) {
        const fresh = [...r.online, ...(S.a.res || [])].find(x => x.identifier === S.a.sel.identifier);
        if (fresh) S.a.sel = fresh;
    }
    $('#adminInfo').innerHTML = `<div>Speicher <b>${esc(r.info.storage)}</b></div><div>Framework <b>${esc(r.info.framework)}</b></div><div>Online <b>${r.online.length}</b></div>`;
    renderAdmin();
}
function setTab(tab) {
    S.a.tab = tab;
    $$('#adminNav button').forEach(b => b.classList.toggle('active', b.dataset.tab === tab));
    $('#adminTitle').textContent = TITLES[tab];
    if (tab !== 'design' && S.a.design) { applyTheme(S.data.theme); S.a.design = null; }
    renderAdmin();
}
function renderAdmin() {
    if (!S.a.ov) return;
    const fn = { players: adminPlayers, items: adminItems, packages: adminPackages, design: adminDesign, logs: adminLogs }[S.a.tab];
    $('#adminView').innerHTML = fn();
    $('#adminView').scrollTop = 0;
    if (S.a.tab === 'items') updateItemPreview();
}

/* ------------------------------------------------ Spieler & Coins */
const FIELDS = [
    { id: 'auto', label: 'Automatisch', icon: 'sparkle', ph: 'Discord-ID, FiveM-ID, Server-ID, License oder Name' },
    { id: 'discord', label: 'Discord-ID', icon: 'discord', ph: 'z. B. 123456789012345678 oder <@123…>' },
    { id: 'fivem', label: 'FiveM-ID', icon: 'id', ph: 'z. B. 1234567 oder fivem:1234567' },
    { id: 'server', label: 'Server-ID', icon: 'server', ph: 'Ingame-ID, z. B. 12 (nur online)' },
    { id: 'license', label: 'License', icon: 'shield', ph: 'license:… (Rockstar)' },
    { id: 'name', label: 'Name', icon: 'users', ph: 'Spielername' }
];

function prow(p, i) {
    const active = S.a.sel && S.a.sel.identifier === p.identifier;
    const sub = p.discord || p.fivem || p.identifier;
    const tag = p.online ? `<span class="tag on">ID ${p.serverId}</span>` : p.pending ? '<span class="tag pending">VORMERKUNG</span>' : '<span class="tag">OFFLINE</span>';
    return `<button class="prow ${active ? 'active' : ''}" data-sel="${esc(p.identifier)}" style="animation-delay:${Math.min(i, 10) * 30}ms">
        <div class="avatar">${esc(initials(p.name))}</div>
        <div class="prow-main"><strong>${esc(p.name)} ${tag}</strong><small>${esc(sub)}</small></div>
        <div class="prow-coins">${coinHtml('sm')}${num(p.coins)}</div></button>`;
}

function adminPlayers() {
    const a = S.a, ov = a.ov, f = FIELDS.find(x => x.id === a.field);
    const total = ov.online.reduce((s, p) => s + p.coins, 0);
    let h = `<div class="stats">
        <div class="stat">${ic('users')}<div><small>Online</small><strong>${ov.online.length}</strong></div></div>
        <div class="stat">${ic('coin')}<div><small>Coins (online)</small><strong>${num(total)}</strong></div></div>
        <div class="stat">${ic('crown')}<div><small>Reichster Spieler</small><strong style="font-size:.95rem">${ov.top[0] ? esc(ov.top[0].name) + ' · ' + num(ov.top[0].coins) : '–'}</strong></div></div>
    </div>
    <div class="panel">
        <div class="panel-title"><h4>${ic('search')}Spieler suchen</h4><small>Coins per Discord-ID oder FiveM-ID verwalten – auch offline</small></div>
        <div class="chips">${FIELDS.map(x => `<button class="chip ${x.id === a.field ? 'active' : ''}" data-field="${x.id}">${ic(x.icon)}${x.label}</button>`).join('')}</div>
        <form class="searchbar" data-form="search">
            <div class="input-wrap">${ic(f.icon)}<input class="input" id="pQuery" value="${esc(a.query)}" placeholder="${esc(f.ph)}" autocomplete="off" spellcheck="false"></div>
            <button class="btn" type="submit">${ic('search')}Suchen</button>
            <button class="btn secondary" type="button" data-act="showOnline">${ic('users')}Online</button>
        </form>
    </div>
    <div class="split"><div class="panel">`;

    if (a.res) {
        h += `<div class="panel-title"><h4>${ic('list')}Suchergebnisse</h4><small>${a.res.length} gefunden</small></div>`;
        if (a.res.length) h += `<div class="plist">${a.res.map(prow).join('')}</div>`;
        else if (a.normalized) h += `<div class="empty" style="padding:2rem 1rem">${ic('users')}<strong>Kein Konto für ${esc(a.normalized)}</strong>
            <span>Der Spieler war noch nie auf dem Server. Du kannst ihm trotzdem schon Coins geben – sie werden beim ersten Join automatisch gutgeschrieben.</span></div>
            <form class="searchbar" data-form="create" style="margin-top:0">
                <div class="input-wrap">${coinHtml('sm')}<input class="input" id="createAmount" type="number" min="0" placeholder="Startguthaben, z. B. 1000"></div>
                <button class="btn gold" type="submit">${ic('plus')}Konto anlegen</button></form>`;
        else h += `<div class="empty" style="padding:2rem 1rem">${ic('search')}<strong>Keine Treffer</strong><span>Prüfe die ID oder wähle oben den passenden Typ.</span></div>`;
    } else {
        h += `<div class="panel-title"><h4>${ic('users')}Online-Spieler</h4><small>${ov.online.length} online</small></div>`;
        h += ov.online.length ? `<div class="plist">${ov.online.map(prow).join('')}</div>` : `<div class="empty" style="padding:2rem">${ic('users')}<strong>Niemand online</strong></div>`;
    }
    h += `</div>${detailHtml()}</div>`;
    return h;
}

function detailHtml() {
    const p = S.a.sel;
    if (!p) return `<div class="panel detail"><div class="empty" style="padding:3rem 1rem">${ic('users')}<strong>Kein Spieler ausgewählt</strong><span>Suche links nach einer ID oder wähle einen Online-Spieler.</span></div></div>`;
    const idr = (label, v) => v ? `<div class="id-row"><span>${label}</span><code>${esc(v)}</code><button data-copy="${esc(v)}" title="Kopieren">${ic('copy')}</button></div>` : '';
    const m = S.a.mode;
    return `<div class="panel detail">
        <div class="detail-head"><div class="avatar">${esc(initials(p.name))}</div><div><strong>${esc(p.name)}</strong>
            ${p.online ? `<span class="tag on">ONLINE · ID ${p.serverId}</span>` : p.pending ? '<span class="tag pending">WARTET AUF ERSTEN JOIN</span>' : `<span class="tag">OFFLINE${p.lastSeen ? ' · ' + new Date(p.lastSeen * 1000).toLocaleDateString('de-DE') : ''}</span>`}</div></div>
        <div class="ids">${idr('Discord', p.discord)}${idr('FiveM', p.fivem)}${idr('License', p.license)}${idr('Steam', p.steam)}${idr('Konto', p.identifier)}</div>
        <div class="big-balance"><div><small>KONTOSTAND</small><strong id="selBalance">${coinHtml()}${num(p.coins)}</strong></div></div>
        <div class="seg">
            <button data-mode="add" class="${m === 'add' ? 'active' : ''}">${ic('plus')}Geben</button>
            <button data-mode="remove" class="${m === 'remove' ? 'active' : ''}">${ic('minus')}Abziehen</button>
            <button data-mode="set" class="${m === 'set' ? 'active' : ''}">${ic('edit')}Setzen</button>
        </div>
        <form data-form="coins">
            <div class="input-wrap">${coinHtml('sm')}<input class="input" id="coinAmount" type="number" min="0" max="${S.a.ov.info.maxCoins}" placeholder="Betrag" autocomplete="off"></div>
            <div class="quick">${[100, 500, 1000, 2500, 5000, 10000].map(v => `<button type="button" data-quick="${v}">${m === 'set' ? '' : m === 'add' ? '+' : '−'}${num(v)}</button>`).join('')}</div>
            <div class="preview-line" id="coinPreview"></div>
            <div class="field"><input id="coinReason" maxlength="80" placeholder="Grund (optional, wird geloggt)"></div>
            <div class="form-actions"><button class="btn block grow" type="submit">${ic('check')}Übernehmen</button>
            ${p.online ? '' : `<button class="btn danger" type="button" data-act="deleteAccount" title="Konto löschen">${ic('trash')}</button>`}</div>
        </form>
    </div>`;
}

function updateCoinPreview() {
    const p = S.a.sel, el = $('#coinPreview'); if (!p || !el) return;
    const v = Math.max(0, Math.floor(Number($('#coinAmount').value) || 0));
    if (!v && S.a.mode !== 'set') { el.innerHTML = ''; return; }
    const max = S.a.ov.info.maxCoins;
    const next = S.a.mode === 'set' ? Math.min(v, max) : S.a.mode === 'add' ? Math.min(max, p.coins + v) : Math.max(0, p.coins - v);
    el.innerHTML = `Neuer Kontostand: <b>${num(p.coins)} → ${num(next)}</b>`;
}

async function doSearch() {
    const q = ($('#pQuery').value || '').trim();
    S.a.query = q;
    if (!q) return toast('Bitte eine ID oder einen Namen eingeben.', 'error');
    const r = await call('admin:search', { field: S.a.field, query: q });
    if (!r || !r.ok) return toast((r && r.error) || 'Suche fehlgeschlagen.', 'error');
    S.a.res = r.results; S.a.normalized = r.normalized || null; S.a.lastField = r.field;
    if (r.results.length === 1) S.a.sel = r.results[0];
    renderAdmin();
}

async function applyCoins() {
    const p = S.a.sel; if (!p) return;
    const amount = Math.floor(Number($('#coinAmount').value));
    if (!Number.isFinite(amount) || amount < 0 || (S.a.mode !== 'set' && amount === 0)) return toast('Bitte einen gültigen Betrag eingeben.', 'error');
    const r = await call('admin:setCoins', { identifier: p.identifier, mode: S.a.mode, amount, reason: $('#coinReason').value });
    if (!r || !r.ok) return toast((r && r.error) || 'Fehler.', 'error');
    toast(r.message, 'success');
    updateAccount(r.account);
    const b = $('#selBalance'); if (b) { b.classList.remove('bump'); void b.offsetWidth; b.classList.add('bump'); }
}
function updateAccount(acc) {
    S.a.sel = acc;
    const swap = list => list && list.forEach((x, i) => { if (x.identifier === acc.identifier) list[i] = acc; });
    swap(S.a.res); swap(S.a.ov.online);
    renderAdmin();
}

/* ------------------------------------------------ Artikel */
const REWARDS = { none: 'Keine (manuell / nur Log)', item: 'Item ins Inventar', money: 'Geld aufs Konto', command: 'Konsolenbefehl', event: 'Server-Event' };
const blankItem = () => ({ originalId: null, name: '', description: '', category: (S.data.categories[0] || {}).id, price: 1000, image: '', featured: false, badge: '', disabled: false, reward: { type: 'none' } });

function adminItems() {
    const items = S.a.ov.items;
    if (!S.a.item) S.a.item = items[0] ? { ...JSON.parse(JSON.stringify(items[0])), originalId: items[0].id } : blankItem();
    const d = S.a.item;
    const list = items.map((it, i) => `<button class="irow ${d.originalId === it.id ? 'active' : ''}" data-item="${esc(it.id)}" style="animation-delay:${Math.min(i, 12) * 25}ms">
        <span class="thumb" ${it.image ? `style="background-image:url(&quot;${esc(cssUrl(it.image))}&quot;)"` : ''}>${it.image ? '' : ic(catIcon(it.category))}</span>
        <span class="meta"><strong>${esc(it.name)}</strong><small>${num(it.price)} Coins${it.disabled ? ' · ausgeblendet' : ''}${it.featured ? ' · ★' : ''}</small></span>
        <span class="order"><span data-move="up" data-id="${esc(it.id)}">${ic('up')}</span><span data-move="down" data-id="${esc(it.id)}">${ic('down')}</span></span></button>`).join('');
    const cats = S.data.categories.map(c => `<option value="${esc(c.id)}" ${c.id === d.category ? 'selected' : ''}>${esc(c.label)}</option>`).join('');
    return `<div class="split wide-right">
        <div class="panel"><div class="panel-title"><h4>${ic('box')}Artikel</h4><button class="btn sm" data-act="newItem">${ic('plus')}Neu</button></div>
            <div class="ilist">${list || '<div class="empty">Noch keine Artikel</div>'}</div></div>
        <div class="panel"><div class="panel-title"><h4>${ic('edit')}${d.originalId ? 'Artikel bearbeiten' : 'Neuer Artikel'}</h4></div>
            <div class="editor-wrap"><form data-form="item">
                <div class="form-grid">
                    <label class="field full"><span>Name</span><input data-b="name" maxlength="48" value="${esc(d.name)}" placeholder="z. B. VIP Gold"></label>
                    <label class="field"><span>Kategorie</span><select data-b="category">${cats}</select></label>
                    <label class="field"><span>Preis (Coins)</span><input data-b="price" type="number" min="0" value="${esc(d.price)}"></label>
                    <label class="field"><span>Badge (optional)</span><input data-b="badge" maxlength="16" value="${esc(d.badge || '')}" placeholder="z. B. NEU, -20 %"></label>
                    <label class="field"><span>Bild-URL (https)</span><input data-b="image" value="${esc(d.image || '')}" placeholder="https://…"></label>
                    <label class="field full"><span>Beschreibung</span><textarea data-b="description" maxlength="160">${esc(d.description || '')}</textarea></label>
                    <label class="toggle"><input type="checkbox" data-b="featured" ${d.featured ? 'checked' : ''}><span class="sw"></span>Als „Beliebt“ zeigen</label>
                    <label class="toggle"><input type="checkbox" data-b="disabled" ${d.disabled ? 'checked' : ''}><span class="sw"></span>Ausblenden</label>
                    <label class="field full"><span>Belohnung beim Kauf</span><select data-b="reward.type">${Object.entries(REWARDS).map(([k, v]) => `<option value="${k}" ${d.reward.type === k ? 'selected' : ''}>${v}</option>`).join('')}</select></label>
                    <div class="full" id="rewardFields">${rewardFields()}</div>
                </div>
                <div class="form-actions"><button class="btn grow" type="submit">${ic('check')}Speichern</button>
                ${d.originalId ? `<button class="btn danger" type="button" data-act="deleteItem">${ic('trash')}Löschen</button>` : ''}</div>
            </form>
            <div class="editor-preview"><small>LIVE-VORSCHAU</small><div id="itemPreview"></div></div></div>
        </div></div>`;
}
function rewardFields() {
    const r = S.a.item.reward, allow = S.a.ov.info.allowCommands;
    if (r.type === 'item') return `<div class="form-grid"><label class="field"><span>Item-Name (Spawn-Name)</span><input data-b="reward.name" value="${esc(r.name || '')}" placeholder="z. B. repairkit"></label><label class="field"><span>Anzahl</span><input data-b="reward.amount" type="number" min="1" value="${esc(r.amount || 1)}"></label></div>`;
    if (r.type === 'money') return `<label class="field"><span>Betrag in $</span><input data-b="reward.amount" type="number" min="1" value="${esc(r.amount || 10000)}"></label>`;
    if (r.type === 'command') return `<label class="field"><span>Befehl</span><input data-b="reward.command" value="${esc(r.command || '')}" ${allow ? '' : 'disabled'} placeholder="givecar {id} sultan"></label><p class="note ${allow ? '' : 'warn'}">${allow ? 'Platzhalter: {id} {license} {discord} {fivem} {identifier}' : 'Gesperrt: Befehle nur in der config.lua (Config.AllowPanelCommands).'}</p>`;
    if (r.type === 'event') return `<label class="field"><span>Server-Event</span><input data-b="reward.event" value="${esc(r.event || '')}" ${allow ? '' : 'disabled'} placeholder="myscript:giveVip"></label><p class="note ${allow ? '' : 'warn'}">${allow ? 'Aufruf: TriggerEvent(event, source, itemId, reward)' : 'Gesperrt: Events nur in der config.lua (Config.AllowPanelCommands).'}</p>`;
    return '<p class="note">Es werden nur die Coins abgezogen und der Kauf geloggt (Discord-Webhook möglich). Ideal für manuelle Ausgabe.</p>';
}
function updateItemPreview() {
    const el = $('#itemPreview'); if (!el) return;
    const d = S.a.item;
    el.innerHTML = cardHtml({ ...d, id: '_preview', name: d.name || 'Artikelname', price: Number(d.price) || 0 }, 0).replace('data-buy="_preview"', '');
}

/* ------------------------------------------------ Coin-Pakete */
const blankPkg = () => ({ originalId: null, name: '', coins: 1000, price: '9,99 €', bonus: '', featured: false, url: '' });
function adminPackages() {
    const pk = S.a.ov.packages;
    if (!S.a.pkg) S.a.pkg = pk[0] ? { ...pk[0], originalId: pk[0].id } : blankPkg();
    const d = S.a.pkg;
    return `<div class="split wide-right">
        <div class="panel"><div class="panel-title"><h4>${ic('coin')}Pakete</h4><button class="btn sm" data-act="newPkg">${ic('plus')}Neu</button></div>
            <div class="ilist">${pk.map(p => `<button class="irow ${d.originalId === p.id ? 'active' : ''}" data-pkgsel="${esc(p.id)}"><span class="thumb">${coinHtml('sm')}</span><span class="meta"><strong>${esc(p.name)}</strong><small>${num(p.coins)} Coins · ${esc(p.price)}</small></span></button>`).join('') || '<div class="empty">Keine Pakete</div>'}</div>
            <div class="note" style="margin-top:1rem">Tebex-Sync übernimmt Pakete aus deinem Tebex-Shop.</div>
            <button class="btn secondary block" data-act="syncTebex" style="margin-top:.6rem" ${S.a.ov.info.tebex ? '' : 'disabled'}>${ic('refresh')}Tebex synchronisieren</button>
        </div>
        <div class="panel"><div class="panel-title"><h4>${ic('edit')}${d.originalId ? 'Paket bearbeiten' : 'Neues Paket'}</h4></div>
            <form data-form="pkg"><div class="form-grid">
                <label class="field"><span>Name</span><input data-p="name" maxlength="32" value="${esc(d.name)}"></label>
                <label class="field"><span>Coins</span><input data-p="coins" type="number" min="1" value="${esc(d.coins)}"></label>
                <label class="field"><span>Preis (Anzeige)</span><input data-p="price" maxlength="20" value="${esc(d.price)}"></label>
                <label class="field"><span>Bonus (optional)</span><input data-p="bonus" maxlength="16" value="${esc(d.bonus || '')}" placeholder="+20 %"></label>
                <label class="field full"><span>Checkout-Link (https, leer = Webshop-Link)</span><input data-p="url" value="${esc(d.url || '')}" placeholder="https://dein-shop.tebex.io/package/123"></label>
                <label class="toggle"><input type="checkbox" data-p="featured" ${d.featured ? 'checked' : ''}><span class="sw"></span>Hervorheben</label>
            </div>
            <div class="form-actions"><button class="btn grow" type="submit">${ic('check')}Speichern</button>
            ${d.originalId ? `<button class="btn danger" type="button" data-act="deletePkg">${ic('trash')}Löschen</button>` : ''}</div></form>
            <p class="note">Die Coins werden über den Tebex-Befehl <b>coinshop_add {sid} ${num(d.coins).replace(/\./g, '')}</b> gutgeschrieben.</p>
        </div></div>`;
}

/* ------------------------------------------------ Design */
const PRESETS = [
    { name: 'Midnight Violet', primary: '#7c3aed', secondary: '#d946ef', accent: '#facc15', background: '#0a0b10', surface: '#14161f', text: '#f5f6fa', muted: '#9198a8' },
    { name: 'Ocean Blue', primary: '#2563eb', secondary: '#06b6d4', accent: '#a3e635', background: '#080c14', surface: '#111827', text: '#f1f5f9', muted: '#8b98ab' },
    { name: 'Crimson', primary: '#e11d48', secondary: '#f97316', accent: '#fde047', background: '#0d0809', surface: '#1a1214', text: '#fdf2f4', muted: '#a8949a' },
    { name: 'Emerald', primary: '#059669', secondary: '#14b8a6', accent: '#facc15', background: '#070d0b', surface: '#111a17', text: '#ecfdf5', muted: '#8fa89f' },
    { name: 'Gold Rush', primary: '#d97706', secondary: '#eab308', accent: '#f5f5f4', background: '#0c0a07', surface: '#1a1610', text: '#fefce8', muted: '#a8a08c' }
];
const COLOR_LABELS = { primary: 'Primär', secondary: 'Sekundär', accent: 'Akzent', background: 'Hintergrund', surface: 'Karten', text: 'Text', muted: 'Nebentext' };
function adminDesign() {
    if (!S.a.design) S.a.design = { theme: { ...S.data.theme }, branding: { ...S.data.branding } };
    const t = S.a.design.theme, b = S.a.design.branding;
    return `<div class="panel"><div class="panel-title"><h4>${ic('sparkle')}Vorlagen</h4><small>Klicken zum Ausprobieren – erst „Speichern“ übernimmt es für alle</small></div>
        <div class="presets">${PRESETS.map((p, i) => `<button class="preset" data-preset="${i}"><span class="sw2" style="background:linear-gradient(135deg,${p.primary},${p.secondary})"></span>${esc(p.name)}</button>`).join('')}</div></div>
    <div class="panel" style="margin-top:1rem"><div class="panel-title"><h4>${ic('palette')}Farben</h4><label class="field" style="width:14rem"><input data-d="theme.name" maxlength="32" value="${esc(t.name)}"></label></div>
        <div class="colors">${Object.entries(COLOR_LABELS).map(([k, l]) => `<label class="color"><input type="color" data-d="theme.${k}" value="${esc(t[k])}"><div><span>${l}</span><small id="hex-${k}">${esc(t[k])}</small></div></label>`).join('')}</div></div>
    <div class="panel" style="margin-top:1rem"><div class="panel-title"><h4>${ic('edit')}Branding</h4></div>
        <form data-form="design"><div class="form-grid">
            <label class="field"><span>Servername</span><input data-d="branding.serverName" maxlength="24" value="${esc(b.serverName)}"></label>
            <label class="field"><span>Untertitel</span><input data-d="branding.tagline" maxlength="24" value="${esc(b.tagline)}"></label>
            <label class="field"><span>Logo-Zeichen</span><input data-d="branding.logo" maxlength="2" value="${esc(b.logo)}"></label>
            <label class="field"><span>Banner-Bild (https, optional)</span><input data-d="branding.bannerImage" value="${esc(b.bannerImage || '')}"></label>
            <label class="field full"><span>Banner-Titel</span><input data-d="branding.bannerTitle" maxlength="48" value="${esc(b.bannerTitle)}"></label>
            <label class="field full"><span>Banner-Text</span><textarea data-d="branding.bannerText" maxlength="180">${esc(b.bannerText)}</textarea></label>
        </div>
        <div class="form-actions"><button class="btn grow" type="submit">${ic('check')}Design speichern</button><button class="btn secondary" type="button" data-act="resetDesign">${ic('refresh')}Standard</button></div></form></div>`;
}

/* ------------------------------------------------ Logs */
const LOG_FILTERS = { all: 'Alle', purchase: 'Käufe', coins: 'Coins', admin: 'Admin', blocked: 'Blockiert' };
function adminLogs() {
    const f = S.a.logFilter;
    const list = [...S.a.ov.logs].reverse().filter(l => f === 'all' || l.kind === f).slice(0, 150);
    return `<div class="panel"><div class="panel-title"><div class="chips">${Object.entries(LOG_FILTERS).map(([k, v]) => `<button class="chip ${k === f ? 'active' : ''}" data-logf="${k}">${v}</button>`).join('')}</div>
        <button class="btn danger sm" data-act="clearLogs">${ic('trash')}Leeren</button></div>
        <div class="logs">${list.map((l, i) => `<div class="log ${esc(l.kind)}" style="animation-delay:${Math.min(i, 15) * 20}ms"><time>${new Date(l.time * 1000).toLocaleString('de-DE', { day: '2-digit', month: '2-digit', hour: '2-digit', minute: '2-digit' })}</time>
            <span class="act">${esc(l.action)}</span><span class="who" title="${esc(l.actor)} → ${esc(l.target)}">${esc(l.actor)} → ${esc(l.target)}</span><span class="det" title="${esc(l.details)}">${esc(l.details)}</span></div>`).join('') || `<div class="empty">${ic('list')}<strong>Keine Einträge</strong></div>`}</div></div>`;
}

/* ================================================================== Events (Delegation) */
function setPath(obj, path, value) {
    const k = path.split('.'); let o = obj;
    while (k.length > 1) { const p = k.shift(); o[p] = o[p] || {}; o = o[p]; }
    o[k[0]] = value;
}
const val = el => el.type === 'checkbox' ? el.checked : el.type === 'number' ? Number(el.value) : el.value;

document.addEventListener('click', async e => {
    const t = e.target.closest('[data-goto],[data-buy],[data-pkg],[data-act],[data-tab],[data-field],[data-sel],[data-mode],[data-quick],[data-copy],[data-item],[data-move],[data-pkgsel],[data-preset],[data-logf]');
    if (!t) return;
    const ds = t.dataset;
    if (t.tagName === 'A') e.preventDefault();

    if (ds.act === 'closeModal') closeModal();
    if (ds.goto) { if (S.a.open) closeAdmin(); go(ds.goto); return; }
    if (ds.buy && ds.buy !== '_preview') return openBuy(ds.buy);
    if (ds.pkg) { const p = S.data.packages.find(x => x.id === ds.pkg); return openUrl((p && p.url) || S.data.storeUrl); }
    if (ds.tab) return setTab(ds.tab);
    if (ds.field) { S.a.field = ds.field; renderAdmin(); $('#pQuery').focus(); return; }
    if (ds.sel) { S.a.sel = [...(S.a.res || []), ...S.a.ov.online].find(x => x.identifier === ds.sel); return renderAdmin(); }
    if (ds.mode) { S.a.mode = ds.mode; const v = $('#coinAmount').value; renderAdmin(); $('#coinAmount').value = v; return updateCoinPreview(); }
    if (ds.quick) { $('#coinAmount').value = ds.quick; return updateCoinPreview(); }
    if (ds.copy) return copyText(ds.copy);
    if (ds.move) {
        e.stopPropagation();
        const r = await call('admin:moveItem', { id: ds.id, dir: ds.move });
        if (r && r.ok) { S.a.ov.items = r.items; renderAdmin(); refresh(); }
        return;
    }
    if (ds.item) { const it = S.a.ov.items.find(x => x.id === ds.item); S.a.item = { ...JSON.parse(JSON.stringify(it)), originalId: it.id }; return renderAdmin(); }
    if (ds.pkgsel) { const p = S.a.ov.packages.find(x => x.id === ds.pkgsel); S.a.pkg = { ...p, originalId: p.id }; return renderAdmin(); }
    if (ds.preset) {
        S.a.design.theme = { ...PRESETS[+ds.preset] };
        applyTheme(S.a.design.theme); renderAdmin(); return;
    }
    if (ds.logf) { S.a.logFilter = ds.logf; return renderAdmin(); }

    switch (ds.act) {
        case 'showOnline': S.a.res = null; S.a.query = ''; return renderAdmin();
        case 'newItem': S.a.item = blankItem(); return renderAdmin();
        case 'newPkg': S.a.pkg = blankPkg(); return renderAdmin();
        case 'deleteAccount': return confirmClick(t, async () => {
            const r = await call('admin:deleteAccount', { identifier: S.a.sel.identifier });
            if (!r || !r.ok) return toast((r && r.error) || 'Fehler.', 'error');
            toast(r.message, 'success');
            if (S.a.res) S.a.res = S.a.res.filter(x => x.identifier !== S.a.sel.identifier);
            S.a.sel = null; renderAdmin();
        });
        case 'deleteItem': return confirmClick(t, async () => {
            const r = await call('admin:deleteItem', { id: S.a.item.originalId });
            if (!r || !r.ok) return toast((r && r.error) || 'Fehler.', 'error');
            toast(r.message, 'success'); S.a.ov.items = r.items; S.a.item = null; renderAdmin(); refresh();
        });
        case 'deletePkg': return confirmClick(t, async () => {
            const r = await call('admin:deletePackage', { id: S.a.pkg.originalId });
            if (!r || !r.ok) return toast((r && r.error) || 'Fehler.', 'error');
            toast(r.message, 'success'); S.a.ov.packages = r.packages; S.a.pkg = null; renderAdmin(); refresh();
        });
        case 'syncTebex': {
            t.disabled = true;
            const r = await call('admin:syncTebex');
            t.disabled = false;
            if (!r || !r.ok) return toast((r && r.error) || 'Fehler.', 'error');
            toast(r.message, 'success'); S.a.ov.packages = r.packages; S.a.pkg = null; renderAdmin(); refresh();
            return;
        }
        case 'resetDesign': return confirmClick(t, async () => {
            const r = await call('admin:resetDesign');
            if (!r || !r.ok) return toast((r && r.error) || 'Fehler.', 'error');
            toast(r.message, 'success'); S.a.design = null; await refresh(); renderAdmin();
        });
        case 'clearLogs': return confirmClick(t, async () => {
            const r = await call('admin:clearLogs');
            if (r && r.ok) { S.a.ov.logs = r.logs; renderAdmin(); }
        });
    }
});

document.addEventListener('input', e => {
    const el = e.target;
    if (el.id === 'search') { S.search = el.value; renderView(false); return; }
    if (el.id === 'coinAmount') return updateCoinPreview();
    if (el.dataset.b) {
        setPath(S.a.item, el.dataset.b, val(el));
        if (el.dataset.b === 'reward.type') $('#rewardFields').innerHTML = rewardFields();
        return updateItemPreview();
    }
    if (el.dataset.p) return setPath(S.a.pkg, el.dataset.p, val(el));
    if (el.dataset.d) {
        setPath(S.a.design, el.dataset.d, val(el));
        if (el.dataset.d.startsWith('theme.')) {
            applyTheme(S.a.design.theme);
            const hx = $('#hex-' + el.dataset.d.slice(6)); if (hx) hx.textContent = el.value;
        }
    }
});
document.addEventListener('change', e => { if (e.target.dataset.b === 'reward.type' || e.target.dataset.b === 'category') e.target.dispatchEvent(new Event('input', { bubbles: true })); });

document.addEventListener('submit', async e => {
    e.preventDefault();
    const f = e.target.dataset.form;
    if (f === 'search') return doSearch();
    if (f === 'coins') return applyCoins();
    if (f === 'create') {
        const r = await call('admin:createAccount', { field: S.a.lastField, value: S.a.normalized, amount: Number($('#createAmount').value) || 0 });
        if (!r || !r.ok) return toast((r && r.error) || 'Fehler.', 'error');
        toast(r.message, 'success'); S.a.res = [r.account]; S.a.sel = r.account; return renderAdmin();
    }
    if (f === 'item') {
        const r = await call('admin:saveItem', { item: S.a.item });
        if (!r || !r.ok) return toast((r && r.error) || 'Fehler.', 'error');
        toast(r.message, 'success'); S.a.ov.items = r.items;
        const it = r.items.find(x => x.id === r.id); S.a.item = { ...JSON.parse(JSON.stringify(it)), originalId: it.id };
        renderAdmin(); refresh(); return;
    }
    if (f === 'pkg') {
        const r = await call('admin:savePackage', { package: S.a.pkg });
        if (!r || !r.ok) return toast((r && r.error) || 'Fehler.', 'error');
        toast(r.message, 'success'); S.a.ov.packages = r.packages;
        const p = r.packages.find(x => x.id === r.id); S.a.pkg = { ...p, originalId: p.id };
        renderAdmin(); refresh(); return;
    }
    if (f === 'design') {
        const r = await call('admin:saveDesign', S.a.design);
        if (!r || !r.ok) return toast((r && r.error) || 'Fehler.', 'error');
        toast(r.message, 'success'); S.data.theme = r.theme; S.data.branding = r.branding;
        S.a.design = null; applyTheme(r.theme); applyBranding(r.branding); renderAdmin();
    }
});

document.addEventListener('keydown', e => {
    if (!S.open) return;
    if (e.key === 'Escape') {
        if ($('#modal').classList.contains('open')) return closeModal();
        if (S.a.open) return closeAdmin();
        return closeShop();
    }
    if ((e.code === 'Space' || e.key === 'Enter') && S.hold && $('#modal').classList.contains('open') && !e.repeat && !/INPUT|TEXTAREA/.test(e.target.tagName)) {
        e.preventDefault(); S.hold.down();
    }
});
document.addEventListener('keyup', e => { if ((e.code === 'Space' || e.key === 'Enter') && S.hold) S.hold.up(); });

$('#closeBtn').addEventListener('click', () => closeShop());
$('#openAdmin').addEventListener('click', openAdmin);
$('#closeAdmin').addEventListener('click', () => closeAdmin());
$('#adminRefresh').addEventListener('click', loadAdmin);
$('#modal').addEventListener('click', e => { if (e.target.id === 'modal') closeModal(); });
hydrate();

/* ================================================================== Browser-Vorschau (nur außerhalb von FiveM) */
const Mock = {
    db: null,
    init() {
        this.db = {
            balance: 3250,
            items: [
                { id: 'vip-gold', name: 'VIP Gold', category: 'vip', price: 2500, featured: true, description: '30 Tage alle Gold-Vorteile inkl. Priority-Queue.', image: '', badge: 'NEU', reward: { type: 'none' } },
                { id: 'vip-bronze', name: 'VIP Bronze', category: 'vip', price: 500, featured: false, description: '30 Tage Bronze-Vorteile.', image: '', reward: { type: 'none' } },
                { id: 'cash', name: '50.000 $ Startkapital', category: 'items', price: 800, featured: true, description: 'Direkt auf dein Bankkonto.', image: '', reward: { type: 'money', amount: 50000 } },
                { id: 'sultan', name: 'Sultan RS Classic', category: 'vehicles', price: 4000, featured: true, description: 'Getunter Klassiker – direkt in deine Garage.', image: '', reward: { type: 'none' } },
                { id: 'repair', name: '5x Reparaturkit', category: 'items', price: 150, featured: false, description: 'Für unterwegs.', image: '', reward: { type: 'item', name: 'repairkit', amount: 5 } },
                { id: 'skin', name: 'Gold-Skin Pistole', category: 'weapons', price: 1200, featured: false, description: 'Edler Goldlack.', image: '', reward: { type: 'none' } }
            ],
            packages: [
                { id: 'p1', name: 'Starter', coins: 500, price: '4,99 €', bonus: '', featured: false, url: '' },
                { id: 'p2', name: 'Beliebt', coins: 1200, price: '9,99 €', bonus: '+20 %', featured: true, url: '' },
                { id: 'p3', name: 'Profi', coins: 3000, price: '19,99 €', bonus: '+50 %', featured: false, url: '' }
            ],
            accounts: [
                { identifier: 'license:aa11', name: 'Max Mustermann', discord: 'discord:123456789012345678', fivem: 'fivem:1234567', license: 'license:aa11', coins: 3250, online: true, serverId: 1, lastSeen: 1764500000 },
                { identifier: 'license:bb22', name: 'Lisa Schmidt', discord: 'discord:987654321098765432', fivem: 'fivem:7654321', license: 'license:bb22', coins: 12000, online: true, serverId: 7, lastSeen: 1764500000 },
                { identifier: 'license:cc33', name: 'Tom Becker', discord: 'discord:555555555555555555', license: 'license:cc33', coins: 40, online: false, lastSeen: 1764000000 }
            ],
            logs: [{ time: 1764500000, kind: 'purchase', action: 'Kauf', actor: 'Lisa Schmidt', target: 'VIP Gold', details: '-2.500 Coins' }],
            theme: { ...PRESETS[0] },
            branding: { logo: 'M', serverName: 'MATRISV', tagline: 'ROLEPLAY', bannerTitle: 'Neu im Shop', bannerText: 'Entdecke exklusive Fahrzeuge, Gegenstände und Vorteile für deinen nächsten Einsatz.', bannerImage: '' }
        };
    },
    async call(name, p) {
        const db = this.db; await new Promise(r => setTimeout(r, 150));
        const me = db.accounts[0];
        switch (name) {
            case 'getData': return { ok: true, data: { admin: true, name: me.name, balance: me.coins, currency: 'Coins', theme: db.theme, branding: db.branding, categories: [{ id: 'vip', label: 'VIP', icon: 'crown' }, { id: 'vehicles', label: 'Fahrzeuge', icon: 'car' }, { id: 'items', label: 'Gegenstände', icon: 'box' }, { id: 'weapons', label: 'Waffenskins', icon: 'gun' }], items: db.items, packages: db.packages, storeUrl: 'https://example.tebex.io' } };
            case 'purchase': { const it = db.items.find(i => i.id === p.itemId); if (me.coins < it.price) return { ok: false, error: 'Nicht genug Coins.', balance: me.coins }; me.coins -= it.price; return { ok: true, balance: me.coins }; }
            case 'admin:overview': return { ok: true, online: db.accounts.filter(a => a.online), top: [...db.accounts].sort((a, b) => b.coins - a.coins), items: db.items, packages: db.packages, logs: db.logs, info: { storage: 'Vorschau', framework: 'Standalone', allowCommands: false, tebex: false, maxCoins: 100000000 } };
            case 'admin:search': { const q = p.query.replace(/\D/g, ''); const res = db.accounts.filter(a => (a.discord || '').includes(q) && q || (a.fivem || '').includes(q) && q || a.name.toLowerCase().includes(p.query.toLowerCase())); return { ok: true, results: res, field: p.field === 'auto' ? 'discord' : p.field, normalized: res.length ? null : 'discord:' + q }; }
            case 'admin:setCoins': { const a = db.accounts.find(x => x.identifier === p.identifier); a.coins = p.mode === 'set' ? p.amount : p.mode === 'add' ? a.coins + p.amount : Math.max(0, a.coins - p.amount); if (a === me) setBalance(a.coins); return { ok: true, account: { ...a }, message: 'Neuer Kontostand: ' + num(a.coins) }; }
            case 'admin:createAccount': { const a = { identifier: p.value, name: 'Noch nicht beigetreten', discord: p.value, coins: p.amount, pending: true }; db.accounts.push(a); return { ok: true, account: a, message: 'Konto angelegt.' }; }
            case 'admin:saveItem': { const it = { ...p.item, id: p.item.originalId || 'item-' + Date.now() }; const i = db.items.findIndex(x => x.id === it.id); if (i >= 0) db.items[i] = it; else db.items.push(it); return { ok: true, items: db.items, id: it.id, message: 'Gespeichert.' }; }
            case 'admin:deleteItem': db.items = db.items.filter(x => x.id !== p.id); return { ok: true, items: db.items, message: 'Gelöscht.' };
            case 'admin:moveItem': return { ok: true, items: db.items };
            case 'admin:savePackage': { const pk = { ...p.package, id: p.package.originalId || 'pkg-' + Date.now() }; const i = db.packages.findIndex(x => x.id === pk.id); if (i >= 0) db.packages[i] = pk; else db.packages.push(pk); return { ok: true, packages: db.packages, id: pk.id, message: 'Gespeichert.' }; }
            case 'admin:deletePackage': db.packages = db.packages.filter(x => x.id !== p.id); return { ok: true, packages: db.packages, message: 'Gelöscht.' };
            case 'admin:saveDesign': db.theme = p.theme; db.branding = p.branding; return { ok: true, theme: db.theme, branding: db.branding, message: 'Gespeichert.' };
            default: return { ok: true, logs: [], message: 'OK' };
        }
    }
};
if (!IN_GAME) { Mock.init(); openShop(); }
