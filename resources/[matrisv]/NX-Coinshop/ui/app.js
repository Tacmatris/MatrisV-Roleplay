let state = {};
let creatingPackage = false;
let confirmAction = null;
let purchaseHistoryPage = 1;
let purchaseHistoryTotalPages = 1;
let activePurchase = null;
let purchaseHoldStartedAt = 0;
let purchaseHoldFrame = 0;
let editorDirty = false;
let brandingDirty = false;
let pendingBannerImage;
let activeCategory = 'all';
let captureDepth = 0;

const $ = (selector) => document.querySelector(selector);
const $$ = (selector) => [...document.querySelectorAll(selector)];

window.addEventListener('message', (event) => {
    const message = event.data;
    if (message.action === 'setVisible') {
        const app = $('#app');
        if (!message.visible && app.contains(document.activeElement)) document.activeElement.blur();
        app.classList.toggle('is-hidden', !message.visible);
        app.setAttribute('aria-hidden', String(!message.visible));
        if (!message.visible) {
            closePurchaseExperience();
            if ($('#adminPanel').contains(document.activeElement)) document.activeElement.blur();
            $('#adminPanel').classList.add('is-hidden');
            $('#adminPanel').setAttribute('aria-hidden', 'true');
        }
        if (message.visible) fetchData();
    }
    if (message.action === 'data') render(message.data);
    if (message.action === 'notice') {
        if (!completePurchaseFromNotice(message.notice)) toast(message.notice.text, message.notice.type);
    }
    if (message.action === 'openCheckout') {
        if (activePurchase?.method === 'tebex' && activePurchase.step === 'processing') {
            setPurchaseState('checkout', 'Der Tebex-Checkout wurde geöffnet. Nach erfolgreicher Zahlung wird deine Bestellung automatisch verarbeitet.');
        }
        window.invokeNative('openUrl', message.url);
    }
    if (message.action === 'purchaseHistory') renderPurchaseHistory(message.data);
    if (message.action === 'images') receiveImages(message.images || {});
});

/* ---------- Bilder (db:<id> aus der Datenbank, mit lokalem Cache) ---------- */
const imageStore = new Map();
const imageRequested = new Map();
const imageMissing = new Set();
let imageRequestTimer = 0;

function imageRefId(ref) {
    const match = /^db:([0-9a-f]{1,32})$/i.exec(ref || '');
    return match ? match[1] : null;
}

function cachedImage(id) {
    if (imageStore.has(id)) return imageStore.get(id);
    try {
        const stored = localStorage.getItem(`nximg:${id}`);
        if (stored) {
            imageStore.set(id, stored);
            return stored;
        }
    } catch (error) { /* Speicher nicht verfügbar */ }
    return null;
}

function queueImageRequest(id) {
    if (imageMissing.has(id)) return;
    const last = imageRequested.get(id);
    if (last && Date.now() - last < 5000) return;
    imageRequested.set(id, Date.now());
    clearTimeout(imageRequestTimer);
    imageRequestTimer = setTimeout(() => {
        const ids = [...imageRequested.entries()]
            .filter(([key, time]) => !imageStore.has(key) && Date.now() - time < 5000)
            .map(([key]) => key)
            .slice(0, 40);
        if (ids.length && window.location.protocol !== 'file:') postNui('requestImages', { ids });
    }, 80);
}

function resolveImage(ref) {
    if (!ref) return '';
    const id = imageRefId(ref);
    if (!id) return ref;
    const data = cachedImage(id);
    if (data) return data;
    queueImageRequest(id);
    return '';
}

function applyImage(element, ref) {
    if (!element) return;
    element.dataset.imageRef = ref || '';
    const url = resolveImage(ref);
    if (url) {
        if (element.getAttribute('src') !== url) element.src = url;
        element.hidden = false;
    } else {
        element.removeAttribute('src');
        element.hidden = true;
    }
    element.parentElement?.classList.toggle('has-image', !element.hidden);
}

function receiveImages(images) {
    Object.entries(images).forEach(([id, data]) => {
        if (typeof data !== 'string' || !data.startsWith('data:image/')) {
            imageMissing.add(id);
            return;
        }
        imageStore.set(id, data);
        try { localStorage.setItem(`nximg:${id}`, data); } catch (error) { /* Cache voll – egal */ }
        $$(`[data-image-ref="db:${id}"]`).forEach(element => applyImage(element, `db:${id}`));
    });
}

function fetchData() {
    if (window.location.protocol === 'file:') {
        render({
            admin: true,
            balance: 0,
            name: 'Vorschau',
            theme: {
                name: 'Midnight Violet',
                primary: '#5400b4',
                secondary: '#d946ef',
                accent: '#ffc400',
                bannerStart: '#492078',
                bannerMiddle: '#7b2f80',
                bannerEnd: '#d05a3b',
                background: '#08090d',
                surface: '#11131a',
                text: '#f8fafc',
                muted: '#9aa3b2'
            },
            packages: [
                { id:'p1', name:'Sultan RS', description:'Tuning-Klassiker mit Allradantrieb.', coins:2500, price:'9,99 €', rewardType:'vehicle', vehicleModel:'sultanrs', category:'c1', featured:true, tebexPackageId:'111' },
                { id:'p2', name:'Reparaturkit', description:'Repariert dein Fahrzeug unterwegs.', coins:150, rewardType:'item', itemName:'repairkit', itemCount:3, category:'c2', image:'logo.png', autoImage:true },
                { id:'p3', name:'Charakter-Slot', description:'Schaltet einen weiteren Charakter frei.', coins:1000, price:'4,99 €', rewardType:'charslot', itemCount:1, tebexPackageId:'222' },
                { id:'p4', name:'VIP Gold (30 Tage)', description:'+3 Slots, 15 % Rabatt, Gehaltsbonus und mehr.', coins:0, price:'14,99 €', rewardType:'vip', vipTier:'gold', vipDays:30, tebexPackageId:'333' }
            ],
            categories: [{ id:'c1', name:'Fahrzeuge' }, { id:'c2', name:'Items' }],
            oxItems: [{ name:'repairkit', label:'Reparaturkit', image:'logo.png' }],
            vehiclePhoto: true,
            logs: [],
            slots: { base:2, purchased:0, vip:0, legacy:0, total:2, maxExtra:3, free:3, max:5 },
            vip: null,
            vipTiers: [{ id:'bronze', label:'VIP Bronze', slots:1 }, { id:'silver', label:'VIP Silber', slots:2 }, { id:'gold', label:'VIP Gold', slots:3 }],
            tebexPackages: [],
            characterLoaded: true,
            branding:{
                title:'Beliebt',
                description:'Entdecke exklusive Fahrzeuge, Gegenstände und Vorteile für deinen nächsten Einsatz.',
                image:'',
                copyVisible:true,
                serverName:'MatrisV',
                tagline:'Roleplay',
                priceDisplay:'coins'
            },
            tebex:{ enabled:true, storeUrl:'https://example.tebex.io', synced:false }
        });
        return;
    }
    postNui('requestData', {});
}

function invoke(endpoint, payload = {}) {
    if (window.location.protocol === 'file:') {
        if (endpoint === 'close') {
            if ($('#app').contains(document.activeElement) || $('#adminPanel').contains(document.activeElement)) document.activeElement.blur();
            $('#app').classList.add('is-hidden');
            $('#app').setAttribute('aria-hidden', 'true');
            $('#adminPanel').classList.add('is-hidden');
            $('#adminPanel').setAttribute('aria-hidden', 'true');
            return;
        }
        if (endpoint === 'purchase') {
            const item = (state.packages || []).find(packageItem => packageItem.id === payload.packageId);
            if (!item || !(item.rewardType || item.itemName || item.vehicleModel)) {
                setPurchaseState('error', 'Für dieses Produkt ist keine Lieferung eingerichtet.');
                return;
            }
            if (Number(state.balance || 0) < Number(item.coins || 0)) {
                setPurchaseState('error', 'Du hast nicht genug Coins für diesen Kauf.');
                return;
            }
            const nextBalance = Number(state.balance || 0) - Number(item.coins || 0);
            setPurchaseState('success', `${item.name} wurde in der Vorschau gekauft. Auf dem Server wird die Lieferung nach bestätigter Verarbeitung angezeigt.`);
            state.balance = nextBalance;
            $('#balance').textContent = `${state.balance.toLocaleString('de-DE')} Coins`;
            return;
        }
        if (endpoint === 'purchaseTebex') {
            setPurchaseState('checkout', 'Vorschau: Der Tebex-Checkout würde jetzt in einem neuen Fenster geöffnet.');
            return;
        }
        if (endpoint === 'syncTebex') {
            toast('Tebex-Synchronisation ausgeführt.', 'success');
            return;
        }
        if (endpoint === 'testPurchase') {
            const item = (state.packages || []).find(packageItem => packageItem.id === payload.packageId);
            if (!item) {
                toast('Bitte ein gültiges Produkt auswählen.', 'error');
                return;
            }
            state.balance = Number(state.balance || 0) + Number(item.tebexCoins ?? item.coins ?? 0);
            $('#balance').textContent = `${state.balance.toLocaleString('de-DE')} Coins`;
            toast(`Testkauf: ${Number(item.tebexCoins ?? item.coins ?? 0)} Coins wurden gutgeschrieben.`, 'success');
            return;
        }
        if (endpoint === 'purchaseHistory') {
            toast('Die Kaufhistorie ist nur auf dem FiveM-Server verfügbar.', 'error');
            return;
        }
        if (endpoint === 'redeemCode') {
            return Promise.resolve({ ok:false, message:'Vorschau: Einlösen nur auf dem Server möglich.' });
        }
        if (endpoint === 'grantCoins') {
            toast('Coin-Saldo wurde aktualisiert.', 'success');
            return;
        }
        if (endpoint === 'adminUpdate') {
            if (payload.type === 'categoryCreate') {
                state.categories.push({ id:`category-${Date.now()}`, name:payload.name });
                render(state);
            } else if (payload.type === 'categoryRename') {
                const category = state.categories.find(item => item.id === payload.categoryId);
                if (category) category.name = payload.name;
                render(state);
            } else if (payload.type === 'categoryDelete') {
                state.categories = state.categories.filter(category => category.id !== payload.categoryId);
                render(state);
            } else if (payload.type === 'packageCreate') {
                state.packages.push({ ...payload, id:`product-${Date.now()}` });
                render(state);
            } else if (payload.type === 'packageDelete') {
                state.packages = state.packages.filter(item => item.id !== payload.packageId);
                render(state);
            } else if (payload.type === 'package' && state.packages) {
                const item = state.packages.find(entry => entry.id === payload.packageId);
                if (item) Object.assign(item, payload, { id:item.id });
                render(state);
            }
            if (payload.type === 'theme') {
                state.theme = payload.theme;
                applyTheme(payload.theme);
                state.branding = {
                    ...state.branding,
                    title:payload.bannerTitle,
                    description:payload.bannerDescription,
                    image:payload.bannerImage,
                    copyVisible:payload.bannerCopyVisible !== false,
                    serverName:payload.serverName,
                    tagline:payload.serverTagline,
                    priceDisplay:payload.priceDisplay || 'coins'
                };
                render(state);
            }
            toast('Änderung gespeichert.', 'success');
            $('#savedState').textContent = 'Gespeichert';
            setTimeout(() => $('#savedState').textContent = 'Alles gespeichert', 1600);
            return;
        }
        toast('Aktion ausgeführt.', 'success');
        return;
    }
    postNui(endpoint, payload);
}

function redeemRequest(code) {
    if (window.location.protocol === 'file:') return invoke('redeemCode', { code });
    return fetch(`https://${GetParentResourceName()}/redeemCode`, {
        method:'POST',
        headers:{ 'Content-Type':'application/json' },
        body:JSON.stringify({ code })
    }).then(response => response.json()).catch(() => ({ ok:false, message:'Verbindung zum Server fehlgeschlagen.' }));
}

function postNui(endpoint, payload) {
    return fetch(`https://${GetParentResourceName()}/${endpoint}`, {
        method:'POST',
        headers:{ 'Content-Type':'application/json' },
        body:JSON.stringify(payload)
    }).catch(() => {
        if (activePurchase?.step === 'processing') {
            setPurchaseState('error', 'Die Verbindung zum Shopserver ist fehlgeschlagen. Es wurde kein Kauf bestätigt.');
        } else {
            toast('Aktion konnte nicht an den Server gesendet werden.', 'error');
        }
    });
}

function render(data) {
    state = data;
    document.body.classList.toggle('is-admin', data.admin === true);
    $('#balance').textContent = `${Number(data.balance || 0).toLocaleString('de-DE')} Coins`;
    $('#coinLabel').textContent = `${data.branding?.serverName || 'MatrisV'} Coins`;
    renderAccount(data);
    if ($('#tebexStatus')) {
        $('#tebexStatus').textContent = !data.tebex?.enabled
            ? 'Deaktiviert (Config.Tebex.Enabled)'
            : !data.tebex.secretConfigured
                ? 'Secret fehlt – set nx_tebex_secret in der server.cfg'
                : data.tebex.webhookConfigured
                    ? 'Verbunden & Webhook bereit'
                    : 'Verbunden (Einlösen per tbx-Code) – Webhook optional';
    }
    if ($('#vehicleStorageInfo')) {
        $('#vehicleStorageInfo').textContent = data.vehicleStorage
            ? `Fahrzeug-Tabelle erkannt: ${data.vehicleStorage}`
            : 'Keine Tabelle owned_vehicle oder owned_vehicles erkannt. Fahrzeugkäufe sind deaktiviert.';
    }
    if ($('#tebexWebhookInfo') && data.tebex?.webhookUrlPath) {
        const synced = data.tebex.synced ? new Date(Number(data.tebex.synced) * 1000).toLocaleString('de-DE') : 'noch nie';
        $('#tebexWebhookInfo').textContent = `Webhook (optional): https://DEINE-DOMAIN${data.tebex.webhookUrlPath} – per Reverse-Proxy an FiveM weiterleiten und das Secret mit "set nx_tebex_webhook_secret" setzen. Tebex-Pakete zuletzt geladen: ${synced} (${(data.tebexPackages || []).length} Pakete).`;
    }
    if (!brandingDirty) applyTheme(data.theme);
    if (data.branding && !brandingDirty) {
        if ($('#bannerTitle')) $('#bannerTitle').value = data.branding.title || '';
        if ($('#bannerDescription')) $('#bannerDescription').value = data.branding.description || '';
        if ($('#bannerText')) $('#bannerText').textContent = data.branding.description || '';
        if ($('#bannerCopyVisible')) $('#bannerCopyVisible').checked = data.branding.copyVisible !== false;
        document.querySelector('.featured-banner')?.classList.toggle('copy-hidden', data.branding.copyVisible === false);
        applyImage($('#bannerImage'), data.branding.image);
        if ($('#bannerImageFilename')) {
            $('#bannerImageFilename').textContent = data.branding.image
                ? 'Gespeichertes Bannerbild'
                : 'Kein Bannerbild ausgewählt';
        }
        const bannerHeading = document.querySelector('.banner-copy h1');
        if (bannerHeading) bannerHeading.textContent = data.branding.title || 'Beliebt';
        const logoName = document.querySelector('.server-logo strong');
        const logoTag = document.querySelector('.server-logo small');
        if (logoName) logoName.textContent = data.branding.serverName || 'MatrisV';
        if (logoTag) logoTag.textContent = data.branding.tagline || 'Roleplay';
        if ($('#serverName')) $('#serverName').value = data.branding.serverName || 'MatrisV';
        if ($('#serverTagline')) $('#serverTagline').value = data.branding.tagline || 'Roleplay';
        if ($('#priceDisplay')) $('#priceDisplay').value = data.branding.priceDisplay || 'coins';
    }
    renderCategories(data.categories || []);
    renderTebexPackageList(data.tebexPackages || []);
    renderVipTierOptions(data.vipTiers || []);
    renderPackages(data.packages || []);
    renderTestPackages(data.packages || []);
    renderLogs(data.logs || []);
    renderOxItems(data.oxItems || []);
    renderPackageEditor(data.packages || []);
    if (!brandingDirty) fillThemeInputs(data.theme);
    renderVehiclePhotoState();
    updateSavedState();
}

function updateSavedState() {
    const element = $('#savedState');
    if (!element) return;
    const dirty = editorDirty || brandingDirty;
    element.textContent = dirty ? 'Ungespeicherte Änderungen' : 'Alles gespeichert';
    element.classList.toggle('is-dirty', dirty);
}

function renderVehiclePhotoState() {
    const available = state.vehiclePhoto === true;
    $('#captureVehiclePhoto').disabled = !available;
    $('#vehiclePhotoHint').textContent = available
        ? 'Das Fahrzeug wird vor einem Greenscreen fotografiert, freigestellt und automatisch als Produktbild eingefügt.'
        : 'Nicht verfügbar: Die Ressource „screenshot-basic“ muss gestartet sein (ensure screenshot-basic).';
    const missing = (state.packages || []).filter(item => rewardTypeOf(item) === 'vehicle' && !item.image && item.vehicleModel).length;
    $('#captureMissingVehicles').hidden = !available || missing === 0;
    $('#captureMissingVehicles').textContent = `Fehlende Fahrzeugbilder erstellen (${missing})`;
}

function renderAccount(data) {
    const slots = data.slots;
    if (slots) {
        $('#slotInfo').textContent = `Charakter-Slots: ${slots.total} / ${Math.max(slots.max, slots.total)}`;
        $('#slotInfo').title = `Basis ${slots.base} · gekauft ${slots.purchased} · VIP ${slots.vip}${slots.legacy > slots.base ? ` · Bestandsschutz ${slots.legacy}` : ''}`;
    }
    const badge = $('#vipBadge');
    badge.hidden = !data.vip;
    if (data.vip) {
        badge.textContent = data.vip.label;
        badge.title = `${vipPerkText(data.vip)}\n${data.vip.expires
            ? `Gültig bis ${new Date(data.vip.expires * 1000).toLocaleString('de-DE')}`
            : 'Dauerhaft'}`;
    }
    $('#openRedeem').hidden = !data.tebex?.enabled;
}

function renderTebexPackageList(packages) {
    const list = $('#tebexPackageList');
    if (!list) return;
    list.innerHTML = '';
    packages.forEach(item => {
        const option = document.createElement('option');
        option.value = item.id;
        option.label = `${item.name}${item.price ? ` (${item.price})` : ''}`;
        list.appendChild(option);
    });
}

function renderVipTierOptions(tiers) {
    ['#packageVipTier', '#vipTier'].forEach(selector => {
        const select = $(selector);
        if (!select) return;
        const current = select.value;
        select.innerHTML = '';
        if (selector === '#vipTier') {
            const none = document.createElement('option');
            none.value = 'none';
            none.textContent = 'VIP entfernen';
            select.appendChild(none);
        }
        tiers.forEach(tier => {
            const option = document.createElement('option');
            option.value = tier.id;
            option.textContent = tier.label;
            option.title = vipPerkText(tier);
            select.appendChild(option);
        });
        if ([...select.options].some(option => option.value === current)) select.value = current;
        else if (tiers[0]) select.value = tiers[0].id;
    });
}

function effectiveCoins(item) {
    const coins = Number(item.coins || 0);
    const discount = Number(state.vip?.discount || 0);
    if (coins < 1 || discount <= 0) return coins;
    return Math.max(1, Math.ceil(coins * (100 - discount) / 100));
}

function vipPerkText(vip) {
    return [
        vip.slots ? `+${vip.slots} Charakter-Slot${vip.slots === 1 ? '' : 's'}` : '',
        vip.discount ? `${vip.discount} % Shop-Rabatt` : '',
        vip.paycheckBonus ? `+${vip.paycheckBonus} % Gehalt` : '',
        vip.dailyCoins ? `${vip.dailyCoins} Coins täglich` : '',
        vip.inventoryWeight ? `+${(vip.inventoryWeight / 1000).toLocaleString('de-DE')} kg Inventar` : ''
    ].filter(Boolean).join(' · ');
}

function rewardTypeOf(item) {
    return item.rewardType || (item.itemName ? 'item' : (item.vehicleModel ? 'vehicle' : ''));
}

function tebexAvailable(item) {
    return Boolean(state.tebex?.enabled && state.tebex?.storeUrl && item.tebexPackageId);
}

function applyTheme(theme) {
    if (!theme) return;
    const root = document.documentElement;
    ['primary','secondary','accent','background','surface','text','muted','bannerStart','bannerMiddle','bannerEnd'].forEach(key => {
        const cssKey = key.replace(/[A-Z]/g, letter => `-${letter.toLowerCase()}`);
        root.style.setProperty(`--${cssKey}`, theme[key]);
    });
    const fontStacks = {
        Pricedown:'Pricedown,"Arial Black",Inter,"Segoe UI",sans-serif',
        'Arial Black':'"Arial Black",Inter,"Segoe UI",sans-serif',
        'Segoe UI':'"Segoe UI",Arial,sans-serif'
    };
    root.style.setProperty('--ui-font', fontStacks[theme.font] || fontStacks.Pricedown);
    const scale = Math.max(80, Math.min(120, Number(theme.scale) || 105));
    root.style.setProperty('--shop-scale', String(scale / 100));
}

const REWARD_MARKS = { vehicle:'FAHRZEUG', item:'ITEM', charslot:'SLOT', vip:'VIP' };

function oxImageFor(itemName) {
    if (!itemName) return '';
    const item = (state.oxItems || []).find(entry => entry.name === itemName);
    return item?.image || `nui://ox_inventory/web/images/${itemName}.png`;
}

function buildStoreCard(item, options = {}) {
    const card = document.createElement('article');
    const rewardType = rewardTypeOf(item);
    card.className = `store-card ${item.featured ? 'featured' : ''}`;
    card.dataset.category = item.category || '';
    const price = effectiveCoins(item);
    const coins = price < Number(item.coins || 0)
        ? `${price.toLocaleString('de-DE')} Coins (VIP −${state.vip.discount} %)`
        : `${Number(item.coins || 0).toLocaleString('de-DE')} Coins`;
    const cash = (item.price || '').trim();
    const priceMode = state.branding?.priceDisplay || 'coins';
    const hasCoinPrice = Number(item.coins) > 0;
    const displayedPrice = !hasCoinPrice
        ? (cash || 'Über Tebex erhältlich')
        : priceMode === 'cash'
            ? (cash || coins)
            : priceMode === 'both' && cash
                ? `${coins} · ${cash}`
                : coins;

    const media = document.createElement('div');
    media.className = `store-card-media is-${rewardType || 'coins'}`;
    const image = document.createElement('img');
    image.className = 'store-card-image';
    image.alt = '';
    image.classList.toggle('is-contain', rewardType === 'item' || rewardType === 'vehicle');
    image.addEventListener('error', () => { image.hidden = true; });
    applyImage(image, item.image);
    const mark = document.createElement('span');
    mark.className = 'store-card-mark';
    mark.textContent = REWARD_MARKS[rewardType] || 'COINS';
    media.append(image, mark);
    if (rewardType === 'item' && Number(item.itemCount) > 1) {
        const amount = document.createElement('span');
        amount.className = 'store-card-amount';
        amount.textContent = `${Number(item.itemCount).toLocaleString('de-DE')}×`;
        media.appendChild(amount);
    }
    card.appendChild(media);

    const content = document.createElement('div');
    content.className = 'store-card-content';
    content.innerHTML = `
        <small>${item.featured ? 'EMPFOHLEN' : (REWARD_MARKS[rewardType] || 'COIN SHOP')}</small>
        <h3>${escapeHtml(item.name || 'Produktname')}</h3>
        <p>${escapeHtml(item.description || '')}</p>
        <strong>${escapeHtml(displayedPrice)}</strong>`;
    card.appendChild(content);

    const slotsFull = rewardType === 'charslot' && Number(state.slots?.free ?? 0) < Number(item.itemCount || 1);
    if (rewardType === 'charslot' && state.slots) {
        const meta = document.createElement('span');
        meta.className = 'store-card-meta';
        meta.textContent = slotsFull ? 'Maximum erreicht' : `Deine Slots: ${state.slots.total}/${state.slots.max}`;
        card.appendChild(meta);
    }
    const actions = document.createElement('div');
    actions.className = 'store-card-actions';
    if (hasCoinPrice) {
        const coinButton = document.createElement('button');
        coinButton.type = 'button';
        coinButton.className = 'store-buy-button';
        coinButton.textContent = slotsFull ? 'Maximum erreicht' : 'Mit Coins kaufen';
        coinButton.disabled = options.preview || !rewardType || slotsFull;
        coinButton.title = !rewardType ? 'Für dieses Produkt ist keine Lieferung eingerichtet' : 'Produkt mit Coins kaufen';
        if (!options.preview) coinButton.addEventListener('click', () => openPurchaseExperience(item.id, 'coins'));
        actions.appendChild(coinButton);
    }
    if (options.preview ? Boolean(item.tebexPackageId) : tebexAvailable(item)) {
        const tebexButton = document.createElement('button');
        tebexButton.type = 'button';
        tebexButton.className = 'store-tebex-button';
        tebexButton.textContent = cash ? `Kaufen · ${cash}` : 'Über Tebex kaufen';
        tebexButton.disabled = options.preview === true;
        if (!options.preview) tebexButton.addEventListener('click', () => openPurchaseExperience(item.id, 'tebex'));
        actions.appendChild(tebexButton);
    }
    card.appendChild(actions);
    return card;
}

function renderPackages(packages) {
    const grid = $('#packages');
    grid.innerHTML = '';
    if (!packages.length) {
        const empty = document.createElement('div');
        empty.className = 'empty-catalog';
        empty.textContent = state.admin
            ? 'Noch keine Produkte. Füge Kategorien und Produkte im Adminpanel hinzu.'
            : 'Der Shop hat noch keine Produkte.';
        grid.appendChild(empty);
        return;
    }
    packages.forEach(item => grid.appendChild(buildStoreCard(item)));
    applyCategoryFilter();
}

function applyCategoryFilter() {
    const known = activeCategory === 'all' || (state.categories || []).some(category => category.id === activeCategory);
    if (!known) activeCategory = 'all';
    $$('#shopNav .shop-nav-item').forEach(item => item.classList.toggle('active', item.dataset.category === activeCategory));
    let visible = 0;
    $$('#packages .store-card').forEach(card => {
        const show = activeCategory === 'all' || card.dataset.category === activeCategory;
        card.style.display = show ? '' : 'none';
        if (show) visible += 1;
    });
    let empty = $('#packages .empty-category');
    if (!visible && $$('#packages .store-card').length) {
        if (!empty) {
            empty = document.createElement('div');
            empty.className = 'empty-catalog empty-category';
            empty.textContent = 'In dieser Kategorie gibt es noch keine Produkte.';
            $('#packages').appendChild(empty);
        }
    } else if (empty) {
        empty.remove();
    }
}

function renderLogs(logs) {
    const table = $('#logs');
    table.innerHTML = '';
    if (!logs.length) {
        table.innerHTML = '<div class="log-row"><span>-</span><span>leer</span><span>Keine Ereignisse</span><span>-</span></div>';
        return;
    }
    [...logs].reverse().slice(0, 50).forEach(log => {
        const date = new Date((log.time || 0) * 1000);
        const row = document.createElement('div');
        row.className = 'log-row';
        row.innerHTML = `<span>${date.toLocaleString('de-DE')}</span><span>${escapeHtml(log.action)}</span><span>${escapeHtml(log.actor)}</span><span>${escapeHtml(log.details)}</span>`;
        table.appendChild(row);
    });
}

function renderPackageEditor(packages) {
    const select = $('#packageIndex');
    if (!select) return;
    select.innerHTML = '';
    const emptyOption = document.createElement('option');
    emptyOption.value = '';
    emptyOption.textContent = packages.length ? 'Produkt auswählen' : 'Noch keine Produkte';
    select.appendChild(emptyOption);
    const previous = renderPackageEditor.selected;
    packages.forEach(item => {
        const option = document.createElement('option');
        option.value = item.id;
        option.textContent = item.name;
        select.appendChild(option);
    });
    if (editorDirty) {
        // Ungespeicherte Eingaben nicht überschreiben
        select.value = creatingPackage ? '' : (packages.some(item => item.id === previous) ? previous : '');
        select.disabled = creatingPackage || packages.length === 0;
        return;
    }
    select.disabled = packages.length === 0;
    $('#deletePackage').hidden = packages.length === 0;
    creatingPackage = false;
    if (packages.length) {
        const keep = packages.some(item => item.id === previous) ? previous : packages[packages.length - 1].id;
        select.value = keep;
        loadPackageEditor(keep);
    } else {
        clearPackageEditor();
    }
}

function renderOxItems(items) {
    const select = $('#oxItemSelect');
    const rewardSelect = $('#packageRewardItem');
    const selectedImage = select.value;
    const selectedReward = rewardSelect.value;
    select.innerHTML = '';
    rewardSelect.innerHTML = '';
    const emptyOption = document.createElement('option');
    emptyOption.value = '';
    emptyOption.textContent = items.length ? 'Kein Inventar-Item' : 'ox_inventory nicht verfügbar';
    select.appendChild(emptyOption);
    const emptyReward = document.createElement('option');
    emptyReward.value = '';
    emptyReward.textContent = items.length ? 'Kein Item ausgewählt' : 'ox_inventory nicht verfügbar';
    rewardSelect.appendChild(emptyReward);
    items.forEach(item => {
        const imageOption = document.createElement('option');
        imageOption.value = item.image;
        imageOption.textContent = `${item.label} (${item.name})`;
        select.appendChild(imageOption);
        const rewardOption = document.createElement('option');
        rewardOption.value = item.name;
        rewardOption.textContent = `${item.label} (${item.name})`;
        rewardSelect.appendChild(rewardOption);
    });
    select.value = items.some(item => item.image === selectedImage) ? selectedImage : '';
    rewardSelect.value = items.some(item => item.name === selectedReward) ? selectedReward : '';
}

function renderTestPackages(packages) {
    const select = $('#testPackage');
    const button = $('#runTestPurchase');
    const availablePackages = packages.filter(item => Number(item.tebexCoins) > 0 || rewardTypeOf(item));
    const selected = select.value;
    select.innerHTML = '';
    const placeholder = document.createElement('option');
    placeholder.value = '';
    placeholder.textContent = availablePackages.length ? 'Produkt auswählen' : 'Kein Produkt verfügbar';
    select.appendChild(placeholder);
    availablePackages.forEach(item => {
        const option = document.createElement('option');
        option.value = item.id;
        option.textContent = `${item.name}${Number(item.tebexCoins) > 0 ? ` — ${Number(item.tebexCoins).toLocaleString('de-DE')} Coins` : ''}${rewardTypeOf(item) ? ` + ${rewardTypeOf(item)}` : ''}`;
        select.appendChild(option);
    });
    select.value = availablePackages.some(item => item.id === selected)
        ? selected
        : (availablePackages[0]?.id || '');
    select.disabled = availablePackages.length === 0;
    button.disabled = availablePackages.length === 0;
}

function renderPurchaseHistory(data) {
    const list = $('#purchaseHistory');
    list.innerHTML = '';
    purchaseHistoryPage = Number(data.page) || 1;
    purchaseHistoryTotalPages = Math.max(1, Number(data.totalPages) || 1);
    $('#purchasePageInfo').textContent = `Seite ${purchaseHistoryPage} von ${purchaseHistoryTotalPages}`;
    $('#previousPurchases').disabled = purchaseHistoryPage <= 1;
    $('#nextPurchases').disabled = purchaseHistoryPage >= purchaseHistoryTotalPages;
    if (!data.rows?.length) {
        const empty = document.createElement('p');
        empty.className = 'purchase-history-empty';
        empty.textContent = 'Keine Käufe gefunden.';
        list.appendChild(empty);
        return;
    }
    data.rows.forEach(row => {
        const entry = document.createElement('article');
        entry.className = 'purchase-history-row';
        const details = document.createElement('div');
        const product = document.createElement('strong');
        product.textContent = row.productName || 'Unbekanntes Produkt';
        const player = document.createElement('small');
        player.textContent = `${row.playerName || 'Spieler'} · ${row.identifier || ''}`;
        const meta = document.createElement('p');
        const coinSummary = row.coinsSpent > 0
            ? `-${Number(row.coinsSpent).toLocaleString('de-DE')} Coins`
            : row.coinsCredited > 0
                ? `+${Number(row.coinsCredited).toLocaleString('de-DE')} Coins`
                : '';
        meta.textContent = [row.rewardDetails || row.rewardType, coinSummary, row.paymentMethod || 'Coins', row.createdAt || '']
            .filter(Boolean).join(' · ');
        const status = document.createElement('span');
        const statusClass = row.status === 'delivered' ? 'is-delivered' : (row.status === 'failed' ? 'is-failed' : 'is-pending');
        status.className = `purchase-status ${statusClass}`;
        status.textContent = row.status === 'delivered' ? 'Ausgeliefert' : (row.status === 'failed' ? 'Fehlgeschlagen' : 'Ausstehend');
        details.append(product, player, meta);
        entry.append(details, status);
        list.appendChild(entry);
    });
}

function requestPurchaseHistory(page = 1) {
    invoke('purchaseHistory', {
        search:$('#purchaseSearch').value.trim(),
        page
    });
}

function renderCategories(categories) {
    const nav = $('#shopNav');
    nav.innerHTML = '';
    const allButton = document.createElement('button');
    allButton.className = 'shop-nav-item';
    allButton.dataset.category = 'all';
    allButton.innerHTML = '<span>◆</span>';
    allButton.append(document.createTextNode('Alle Produkte'));
    nav.appendChild(allButton);
    categories.forEach((category, index) => {
        const button = document.createElement('button');
        button.className = 'shop-nav-item';
        button.dataset.category = category.id;
        const icon = document.createElement('span');
        icon.textContent = ['◈', '▰', '◉', '♜', '⚙'][index % 5];
        button.appendChild(icon);
        button.append(document.createTextNode(category.name));
        nav.appendChild(button);
    });

    const categorySelect = $('#packageCategory');
    const currentValue = categorySelect.value;
    categorySelect.innerHTML = '';
    const noCategory = document.createElement('option');
    noCategory.value = '';
    noCategory.textContent = 'Ohne Kategorie';
    categorySelect.appendChild(noCategory);
    categories.forEach(category => {
        const option = document.createElement('option');
        option.value = category.id;
        option.textContent = category.name;
        categorySelect.appendChild(option);
    });
    categorySelect.value = categories.some(category => category.id === currentValue) ? currentValue : '';

    const list = $('#adminCategories');
    list.innerHTML = '';
    if (!categories.length) {
        const empty = document.createElement('span');
        empty.className = 'admin-category';
        empty.textContent = 'Noch keine Kategorien angelegt.';
        list.appendChild(empty);
        return;
    }
    categories.forEach(category => {
        const item = document.createElement('div');
        item.className = 'admin-category';
        const name = document.createElement('input');
        name.type = 'text';
        name.maxLength = 32;
        name.value = category.name;
        name.setAttribute('aria-label', `Name der Kategorie ${category.name}`);
        const save = document.createElement('button');
        save.type = 'button';
        save.textContent = '✓';
        save.title = 'Kategorie umbenennen';
        save.addEventListener('click', () => invoke('adminUpdate', {
            type:'categoryRename',
            categoryId:category.id,
            name:name.value.trim()
        }));
        const remove = document.createElement('button');
        remove.type = 'button';
        remove.textContent = '×';
        remove.title = 'Kategorie löschen';
        remove.addEventListener('click', () => invoke('adminUpdate', {
            type:'categoryDelete',
            categoryId:category.id
        }));
        item.append(name, save, remove);
        list.appendChild(item);
    });
}

function loadPackageEditor(packageId) {
    const item = (state.packages || []).find(entry => entry.id === packageId);
    if (!item) return;
    renderPackageEditor.selected = item.id;
    creatingPackage = false;
    $('#deletePackage').hidden = false;
    $('#packageName').value = item.name || '';
    $('#packageCoins').value = item.coins || 0;
    $('#packagePrice').value = item.price || '';
    $('#packageTebexCoins').value = item.tebexCoins || 0;
    $('#packageFeatured').checked = item.featured === true;
    if ($('#packageCategory')) $('#packageCategory').value = item.category || '';
    $('#packageTebexId').value = item.tebexPackageId || '';
    $('#packageVipTier').value = item.vipTier || ($('#packageVipTier').options[0]?.value || '');
    $('#packageVipDays').value = item.vipDays ?? 30;
    if ($('#packageDescription')) $('#packageDescription').value = item.description || '';
    const ownImage = item.autoImage ? '' : (item.image || '');
    $('#packageImage').value = ownImage;
    $('#oxItemSelect').value = [...$('#oxItemSelect').options].some(option => option.value === ownImage) ? ownImage : '';
    $('#packageRewardType').value = rewardTypeOf(item);
    $('#packageRewardItem').value = item.itemName || '';
    $('#packageVehicleModel').value = item.vehicleModel || '';
    $('#packageRewardCount').value = item.itemCount || 1;
    $('#packageRewardType').dispatchEvent(new Event('change'));
    updateItemPreview();
    editorDirty = false;
    updateSavedState();
}

function clearPackageEditor() {
    $('#packageName').value = '';
    $('#packageTebexId').value = '';
    $('#packageVipDays').value = '30';
    $('#packageCoins').value = '';
    $('#packagePrice').value = '';
    $('#packageTebexCoins').value = '';
    $('#packageRewardType').value = '';
    $('#packageRewardItem').value = '';
    $('#packageVehicleModel').value = '';
    $('#packageRewardCount').value = '1';
    $('#packageFeatured').checked = false;
    $('#packageCategory').value = '';
    $('#packageDescription').value = '';
    $('#packageImage').value = '';
    $('#oxItemSelect').value = '';
    $('#packageRewardType').dispatchEvent(new Event('change'));
    updateItemPreview();
    editorDirty = false;
    updateSavedState();
}

function fillThemeInputs(theme) {
    if (!theme) return;
    $('#themeName').value = theme.name || '';
    $('#themeFont').value = theme.font || 'Pricedown';
    $('#themeScale').value = String(theme.scale || 105);
    $('#themeScaleValue').textContent = `${$('#themeScale').value}%`;
    const grid = $('#colorGrid');
    grid.innerHTML = '';
    const labels = {
        primary: 'Primärfarbe',
        secondary: 'Akzentfarbe',
        accent: 'Highlight',
        bannerStart: 'Banner-Verlauf Anfang',
        bannerMiddle: 'Banner-Verlauf Mitte',
        bannerEnd: 'Banner-Verlauf Ende',
        background: 'Hintergrund',
        surface: 'Oberflächen',
        text: 'Text',
        muted: 'Nebentext'
    };
    Object.entries(labels).forEach(([key, label]) => {
        const field = document.createElement('label');
        field.className = 'color-field';
        field.innerHTML = `<span>${label}</span><input type="color" data-theme-key="${key}" value="${theme[key]}">`;
        grid.appendChild(field);
    });
    $$('[data-theme-key]').forEach(input => input.addEventListener('input', () => {
        updateThemePreview();
    }));
}

function updateThemePreview() {
    const preview = {};
    $$('[data-theme-key]').forEach(control => preview[control.dataset.themeKey] = control.value);
    preview.name = $('#themeName').value;
    preview.font = $('#themeFont').value;
    preview.scale = Number($('#themeScale').value);
    $('#themeScaleValue').textContent = `${preview.scale}%`;
    applyTheme(preview);
}

$('#themeFont').addEventListener('change', updateThemePreview);
$('#themeScale').addEventListener('input', updateThemePreview);
$('#bannerTitle')?.addEventListener('input', event => {
    const heading = document.querySelector('.banner-copy h1');
    if (heading) heading.textContent = event.target.value || 'Beliebt';
});
$('#bannerDescription')?.addEventListener('input', event => {
    if ($('#bannerText')) $('#bannerText').textContent = event.target.value;
});
$('#bannerCopyVisible')?.addEventListener('change', event => {
    document.querySelector('.featured-banner')?.classList.toggle('copy-hidden', !event.target.checked);
});
$('#bannerImageFile')?.addEventListener('change', event => {
    const file = event.target.files[0];
    if (!file) return;
    const type = file.type || '';
    if (!['image/png', 'image/jpeg', 'image/webp'].includes(type)) {
        toast('Bitte eine PNG-, JPEG- oder WebP-Datei auswählen.', 'error');
        event.target.value = '';
        return;
    }
    if (file.size > 2 * 1024 * 1024) {
        toast('Das Bannerbild darf höchstens 2 MB groß sein.', 'error');
        event.target.value = '';
        return;
    }
    const reader = new FileReader();
    reader.onload = () => {
        const source = new Image();
        source.onload = () => {
            const canvas = document.createElement('canvas');
            const scale = Math.min(1, 1280 / Math.max(source.naturalWidth, source.naturalHeight));
            canvas.width = Math.max(1, Math.round(source.naturalWidth * scale));
            canvas.height = Math.max(1, Math.round(source.naturalHeight * scale));
            const context = canvas.getContext('2d');
            context.drawImage(source, 0, 0, canvas.width, canvas.height);
            let imageData = '';
            for (const quality of [0.86, 0.76, 0.66, 0.54, 0.42]) {
                imageData = canvas.toDataURL('image/jpeg', quality);
                if (imageData.length <= 300000) break;
            }
            if (imageData.length > 300000) {
                toast('Das Bannerbild konnte nicht klein genug komprimiert werden.', 'error');
                event.target.value = '';
                return;
            }
            pendingBannerImage = imageData;
            markBrandingDirty();
            applyImage($('#bannerImage'), imageData);
            $('#bannerImageFilename').textContent = `${file.name} (wird beim Speichern hochgeladen)`;
            event.target.value = '';
        };
        source.onerror = () => toast('Das Bannerbild konnte nicht gelesen werden.', 'error');
        source.src = reader.result;
    };
    reader.readAsDataURL(file);
});
$('#removeBannerImage')?.addEventListener('click', () => {
    pendingBannerImage = '';
    markBrandingDirty();
    applyImage($('#bannerImage'), '');
    $('#bannerImageFilename').textContent = 'Kein Bannerbild ausgewählt';
});

function markBrandingDirty() {
    brandingDirty = true;
    updateSavedState();
}
$('#admin-branding').addEventListener('input', event => { if (event.isTrusted) markBrandingDirty(); });
$('#admin-branding').addEventListener('change', event => { if (event.isTrusted) markBrandingDirty(); });
$('#admin-catalog .catalog-editor').addEventListener('input', markEditorDirty);
$('#admin-catalog .catalog-editor').addEventListener('change', markEditorDirty);

function markEditorDirty(event) {
    if (!event.isTrusted || event.target.id === 'packageIndex' || event.target.id === 'packageImageFile') return;
    editorDirty = true;
    updateSavedState();
}

$('#openAdmin')?.addEventListener('click', () => {
    if (!state.admin) {
        toast('Du hast keine Admin-Berechtigung.', 'error');
        return;
    }
    $('#adminPanel').classList.remove('is-hidden');
    $('#adminPanel').setAttribute('aria-hidden', 'false');
});

$('#closeAdmin')?.addEventListener('click', () => {
    if ($('#adminPanel').contains(document.activeElement)) document.activeElement.blur();
    $('#adminPanel').classList.add('is-hidden');
    $('#adminPanel').setAttribute('aria-hidden', 'true');
});

$$('[data-admin-view]').forEach(button => button.addEventListener('click', () => {
    $$('[data-admin-view]').forEach(item => item.classList.remove('active'));
    button.classList.add('active');
    $$('.admin-view').forEach(view => view.classList.remove('active'));
    $(`#admin-${button.dataset.adminView}`)?.classList.add('active');
    $('.admin-workspace').scrollTop = 0;
    const titles = { catalog:'Katalog verwalten', coins:'Coins verwalten', purchases:'Kaufhistorie', branding:'Branding & Design', tebex:'Tebex & Testkauf', logs:'Aktivitäts-Logs' };
    $('#adminTitle').textContent = titles[button.dataset.adminView];
    if (button.dataset.adminView === 'purchases') requestPurchaseHistory();
}));

$('#shopNav').addEventListener('click', event => {
    const button = event.target.closest('.shop-nav-item[data-category]');
    if (!button) return;
    activeCategory = button.dataset.category;
    applyCategoryFilter();
    $('#packages').scrollTop = 0;
});
$('#priceDisplay').addEventListener('change', event => {
    state.branding = { ...state.branding, priceDisplay:event.target.value };
    renderPackages(state.packages || []);
});
$('#deletePackage').addEventListener('click', () => {
    if (creatingPackage || !$('#packageIndex').value) return;
    const packageId = $('#packageIndex').value;
    showConfirmation('Dieses Produkt wirklich löschen?', () => {
        renderPackageEditor.selected = null;
        invoke('adminUpdate', { type:'packageDelete', packageId });
    });
});
$('#closeApp').addEventListener('click', () => invoke('close'));
$('#newPackage').addEventListener('click', () => {
    const startNewPackage = () => {
        creatingPackage = true;
        $('#packageIndex').value = '';
        $('#packageIndex').disabled = true;
        $('#deletePackage').hidden = true;
        clearPackageEditor();
        $('#packageName').focus();
    };
    if (editorDirty) showConfirmation('Ungespeicherte Änderungen verwerfen und ein neues Produkt anlegen?', startNewPackage);
    else startNewPackage();
});
$('#addCategory').addEventListener('click', () => {
    const name = $('#newCategoryName').value.trim();
    if (!name) {
        toast('Bitte einen Kategorienamen eingeben.', 'error');
        return;
    }
    invoke('adminUpdate', { type:'categoryCreate', name });
    $('#newCategoryName').value = '';
});
$('#grantCoins').addEventListener('click', () => invoke('grantCoins', {
    target: Number($('#targetId').value),
    amount: Number($('#coinAmount').value)
}));
$('#syncTebex').addEventListener('click', () => invoke('syncTebex'));
$('#searchPurchases').addEventListener('click', () => requestPurchaseHistory(1));
$('#purchaseSearch').addEventListener('keydown', event => {
    if (event.key === 'Enter') requestPurchaseHistory(1);
});
$('#previousPurchases').addEventListener('click', () => requestPurchaseHistory(purchaseHistoryPage - 1));
$('#nextPurchases').addEventListener('click', () => requestPurchaseHistory(purchaseHistoryPage + 1));
$('#packageRewardType').addEventListener('change', event => {
    const rewardType = event.target.value;
    $('#packageRewardItemField').hidden = rewardType !== 'item';
    $('#packageVehicleField').hidden = rewardType !== 'vehicle';
    $('#packageRewardCountField').hidden = rewardType !== 'item' && rewardType !== 'charslot';
    $('#packageRewardCountLabel').textContent = rewardType === 'charslot' ? 'Anzahl Slots' : 'Anzahl';
    $('#packageVipTierField').hidden = rewardType !== 'vip';
    $('#packageVipDaysField').hidden = rewardType !== 'vip';
    $('#vehiclePhotoField').hidden = rewardType !== 'vehicle';
    updateItemPreview();
});
$('#packageRewardItem').addEventListener('change', event => {
    if (event.target.value) {
        $('#packageRewardCount').value = '1';
    }
    updateItemPreview();
});
$('#packageRewardCount').addEventListener('input', updateItemPreview);
$('#runTestPurchase').addEventListener('click', () => {
    const packageId = $('#testPackage').value;
    const item = (state.packages || []).find(packageItem => packageItem.id === packageId);
    if (!item) {
        toast('Bitte ein gültiges Produkt auswählen.', 'error');
        return;
    }
    const coins = Number(item.tebexCoins || 0);
    const parts = [coins > 0 ? `${coins.toLocaleString('de-DE')} Coins` : '', rewardTypeOf(item) ? (REWARD_MARKS[rewardTypeOf(item)] || '').toLowerCase() : ''].filter(Boolean);
    showConfirmation(
        `Der Testkauf liefert „${item.name}“ (${parts.join(' + ') || 'Lieferung'}) an dein Admin-Konto. Es wird keine Zahlung über Tebex ausgelöst.`,
        () => invoke('testPurchase', { packageId })
    );
});
$('#packageIndex').addEventListener('change', event => {
    const packageId = event.target.value;
    if (!editorDirty) {
        loadPackageEditor(packageId);
        return;
    }
    event.target.value = renderPackageEditor.selected || '';
    showConfirmation('Ungespeicherte Änderungen verwerfen?', () => {
        event.target.value = packageId;
        loadPackageEditor(packageId);
    });
});
$('#oxItemSelect').addEventListener('change', event => {
    if (event.target.value) $('#packageImage').value = event.target.value;
    updateItemPreview();
});
$('#clearPackageImage').addEventListener('click', () => {
    $('#packageImage').value = '';
    $('#oxItemSelect').value = '';
    editorDirty = true;
    updateSavedState();
    updateItemPreview();
});
$('#packageImageFile').addEventListener('change', event => {
    const file = event.target.files[0];
    if (!file) return;
    const extension = file.name.split('.').pop().toLowerCase();
    const fileType = file.type || ({
        png:'image/png',
        jpg:'image/jpeg',
        jpeg:'image/jpeg',
        webp:'image/webp'
    })[extension];
    if (!['image/png', 'image/jpeg', 'image/webp'].includes(fileType)) {
        toast('Bitte eine PNG-, JPEG- oder WebP-Datei auswählen.', 'error');
        event.target.value = '';
        $('#packageImageFilename').textContent = 'Keine Datei ausgewählt';
        return;
    }
    if (file.size > 2 * 1024 * 1024) {
        toast('Die Originaldatei darf höchstens 2 MB groß sein.', 'error');
        event.target.value = '';
        $('#packageImageFilename').textContent = 'Keine Datei ausgewählt';
        return;
    }
    const reader = new FileReader();
    reader.onload = () => {
        const source = new Image();
        source.onload = () => {
            const canvas = document.createElement('canvas');
            const context = canvas.getContext('2d');
            if (!context) {
                toast('Das Bild konnte nicht verarbeitet werden.', 'error');
                return;
            }
            let imageData = '';
            const formats = [
                { type:'image/webp', qualities:[0.82, 0.7, 0.58, 0.46] },
                { type:'image/jpeg', qualities:[0.82, 0.7, 0.58, 0.46] },
                { type:'image/png', qualities:[undefined] }
            ];
            for (const maxDimension of [720, 512, 384]) {
                const scale = Math.min(1, maxDimension / source.width, maxDimension / source.height);
                canvas.width = Math.max(1, Math.round(source.width * scale));
                canvas.height = Math.max(1, Math.round(source.height * scale));
                context.clearRect(0, 0, canvas.width, canvas.height);
                context.drawImage(source, 0, 0, canvas.width, canvas.height);
                for (const format of formats) {
                    for (const quality of format.qualities) {
                        const candidate = canvas.toDataURL(format.type, quality);
                        if (candidate.startsWith(`data:${format.type};base64,`) && candidate.length <= 300000) {
                            imageData = candidate;
                            break;
                        }
                    }
                    if (imageData) break;
                }
                if (imageData) break;
            }
            event.target.value = '';
            if (!imageData) {
                $('#packageImageFilename').textContent = 'Keine Datei ausgewählt';
                toast('Das Bild konnte nicht klein genug komprimiert werden.', 'error');
                return;
            }
            $('#packageImage').value = imageData;
            $('#oxItemSelect').value = '';
            editorDirty = true;
            updateSavedState();
            updateItemPreview();
            $('#packageImageFilename').textContent = `${file.name} (wird beim Speichern hochgeladen)`;
        };
        source.onerror = () => {
            event.target.value = '';
            $('#packageImageFilename').textContent = 'Keine Datei ausgewählt';
            toast('Die Bilddatei konnte nicht gelesen werden.', 'error');
        };
        source.src = reader.result;
    };
    reader.onerror = () => {
        event.target.value = '';
        $('#packageImageFilename').textContent = 'Keine Datei ausgewählt';
        toast('Die Bilddatei konnte nicht gelesen werden.', 'error');
    };
    reader.readAsDataURL(file);
    event.target.value = '';
});
function collectPackageForm() {
    return {
        type:creatingPackage ? 'packageCreate' : 'package',
        packageId:$('#packageIndex').value,
        tebexPackageId:$('#packageTebexId').value.trim(),
        vipTier:$('#packageVipTier').value,
        vipDays:Number($('#packageVipDays').value),
        name:$('#packageName').value.trim(),
        description:$('#packageDescription').value,
        coins:Number($('#packageCoins').value),
        price:$('#packagePrice').value,
        tebexCoins:Number($('#packageTebexCoins').value),
        rewardType:$('#packageRewardType').value,
        itemName:$('#packageRewardItem').value,
        itemCount:Number($('#packageRewardCount').value),
        vehicleModel:$('#packageVehicleModel').value.trim(),
        featured:$('#packageFeatured').checked,
        category:$('#packageCategory').value,
        image:$('#packageImage').value.trim()
    };
}

function setPackageImage(image) {
    $('#packageImage').value = image;
    $('#oxItemSelect').value = '';
    editorDirty = true;
    updateSavedState();
    updateItemPreview();
}

async function savePackage() {
    const payload = collectPackageForm();
    if (!payload.name) {
        toast('Bitte einen Produktnamen eingeben.', 'error');
        $('#packageName').focus();
        return;
    }
    if (!creatingPackage && !payload.packageId) {
        toast('Bitte ein Produkt auswählen oder „Neues Produkt“ anlegen.', 'error');
        return;
    }
    // Fahrzeug ohne Bild: automatisch vor dem Greenscreen fotografieren
    if (payload.rewardType === 'vehicle' && !payload.image && payload.vehicleModel && state.vehiclePhoto) {
        try {
            payload.image = await captureVehiclePhoto(payload.vehicleModel);
            setPackageImage(payload.image);
        } catch (error) {
            toast(`Kein Fahrzeugfoto: ${error.message} Das Produkt wird ohne Bild gespeichert.`, 'error');
        }
    }
    if (payload.type === 'packageCreate') renderPackageEditor.selected = null;
    editorDirty = false;
    updateSavedState();
    $('#savePackage').disabled = true;
    setTimeout(() => { $('#savePackage').disabled = false; }, 800);
    invoke('adminUpdate', payload);
}

$('#savePackage').addEventListener('click', savePackage);

/* ---------- Fahrzeugfoto (Greenscreen) ---------- */
// Nur für die Browser-Vorschau: simuliert einen Greenscreen-Screenshot
function mockNuiRequest(endpoint) {
    if (endpoint !== 'captureVehicle') return Promise.resolve({ ok:false, message:'Nur auf dem Server verfügbar.' });
    const canvas = document.createElement('canvas');
    canvas.width = 1280;
    canvas.height = 720;
    const context = canvas.getContext('2d');
    context.fillStyle = 'rgb(18,232,34)';
    context.fillRect(0, 0, 1280, 720);
    context.fillStyle = '#b3122e';
    context.beginPath();
    context.moveTo(360, 420); context.lineTo(470, 330); context.lineTo(760, 320); context.lineTo(900, 400);
    context.lineTo(930, 470); context.lineTo(340, 480); context.closePath(); context.fill();
    context.fillStyle = '#20314a';
    context.fillRect(500, 340, 220, 60);
    context.fillStyle = '#111';
    [[450, 480], [820, 480]].forEach(([x, y]) => { context.beginPath(); context.arc(x, y, 48, 0, Math.PI * 2); context.fill(); });
    return new Promise(resolve => setTimeout(() => resolve({ ok:true, image:canvas.toDataURL('image/png') }), 600));
}

function nuiRequest(endpoint, payload) {
    if (window.location.protocol === 'file:') return mockNuiRequest(endpoint, payload);
    return fetch(`https://${GetParentResourceName()}/${endpoint}`, {
        method:'POST',
        headers:{ 'Content-Type':'application/json' },
        body:JSON.stringify(payload)
    }).then(response => response.json());
}

function setCaptureOverlay(active, text = '') {
    captureDepth = Math.max(0, captureDepth + (active ? 1 : -1));
    document.body.classList.toggle('is-capturing', captureDepth > 0);
    if (text) $('#captureStatus').textContent = text;
}

function loadImage(source) {
    return new Promise((resolve, reject) => {
        const image = new Image();
        image.onload = () => resolve(image);
        image.onerror = () => reject(new Error('Das Foto konnte nicht gelesen werden.'));
        image.src = source;
    });
}

// Entfernt den grünen Hintergrund, schneidet das Fahrzeug aus und verkleinert es
async function chromaKeyVehicle(dataUrl) {
    const source = await loadImage(dataUrl);
    const width = source.naturalWidth;
    const height = source.naturalHeight;
    const canvas = document.createElement('canvas');
    canvas.width = width;
    canvas.height = height;
    const context = canvas.getContext('2d', { willReadFrequently:true });
    context.drawImage(source, 0, 0);
    const frame = context.getImageData(0, 0, width, height);
    const pixels = frame.data;

    // Schlüsselfarbe am Bildrand messen (Tonemapping verändert das Grün leicht)
    let keyR = 0, keyG = 0, keyB = 0, samples = 0;
    const sample = (x, y) => {
        const index = (y * width + x) * 4;
        const r = pixels[index], g = pixels[index + 1], b = pixels[index + 2];
        if (g > r + 40 && g > b + 40) {
            keyR += r; keyG += g; keyB += b; samples += 1;
        }
    };
    for (let x = 0; x < width; x += 6) { sample(x, 0); sample(x, height - 1); }
    for (let y = 0; y < height; y += 6) { sample(0, y); sample(width - 1, y); }
    if (samples < 20) throw new Error('Kein Greenscreen auf dem Foto erkannt.');
    keyR /= samples; keyG /= samples; keyB /= samples;

    const inner = 60;
    const outer = 140;
    let minX = width, minY = height, maxX = -1, maxY = -1;
    for (let index = 0, pixel = 0; index < pixels.length; index += 4, pixel += 1) {
        const r = pixels[index], g = pixels[index + 1], b = pixels[index + 2];
        const distance = Math.sqrt((r - keyR) ** 2 + (g - keyG) ** 2 + (b - keyB) ** 2);
        let alpha = 255;
        if (distance <= inner) alpha = 0;
        else if (distance < outer) alpha = Math.round(255 * (distance - inner) / (outer - inner));
        if (alpha < 255) {
            const limit = Math.max(r, b);
            if (g > limit) pixels[index + 1] = limit;
        }
        pixels[index + 3] = alpha;
        if (alpha > 24) {
            const x = pixel % width;
            const y = (pixel / width) | 0;
            if (x < minX) minX = x;
            if (x > maxX) maxX = x;
            if (y < minY) minY = y;
            if (y > maxY) maxY = y;
        }
    }
    if (maxX < 0) throw new Error('Auf dem Foto wurde kein Fahrzeug erkannt.');
    context.putImageData(frame, 0, 0);

    const padding = Math.round(Math.max(maxX - minX, maxY - minY) * 0.04);
    minX = Math.max(0, minX - padding);
    minY = Math.max(0, minY - padding);
    maxX = Math.min(width - 1, maxX + padding);
    maxY = Math.min(height - 1, maxY + padding);
    const cropWidth = maxX - minX + 1;
    const cropHeight = maxY - minY + 1;
    const scale = Math.min(1, 720 / cropWidth, 480 / cropHeight);
    const output = document.createElement('canvas');
    output.width = Math.max(1, Math.round(cropWidth * scale));
    output.height = Math.max(1, Math.round(cropHeight * scale));
    const outputContext = output.getContext('2d');
    outputContext.imageSmoothingQuality = 'high';
    outputContext.drawImage(canvas, minX, minY, cropWidth, cropHeight, 0, 0, output.width, output.height);
    for (const quality of [0.9, 0.8, 0.7, 0.6, 0.5]) {
        const result = output.toDataURL('image/webp', quality);
        if (result.startsWith('data:image/webp') && result.length <= 300000) return result;
    }
    const png = output.toDataURL('image/png');
    if (png.length <= 390000) return png;
    throw new Error('Das Fahrzeugbild ist zu groß.');
}

async function captureVehiclePhoto(model, label = model) {
    if (!state.vehiclePhoto) throw new Error('screenshot-basic ist nicht gestartet.');
    setCaptureOverlay(true, `Fahrzeug: ${label}`);
    try {
        const result = await nuiRequest('captureVehicle', { model });
        if (!result?.ok || !result.image) throw new Error(result?.message || 'Das Foto ist fehlgeschlagen.');
        return await chromaKeyVehicle(result.image);
    } finally {
        setCaptureOverlay(false);
    }
}

$('#captureVehiclePhoto').addEventListener('click', async () => {
    const model = $('#packageVehicleModel').value.trim();
    if (!model) {
        toast('Bitte zuerst ein Fahrzeugmodell eingeben.', 'error');
        $('#packageVehicleModel').focus();
        return;
    }
    try {
        const image = await captureVehiclePhoto(model);
        setPackageImage(image);
        if (!creatingPackage && $('#packageIndex').value && $('#packageName').value.trim()) {
            toast('Fahrzeugfoto erstellt und gespeichert.', 'success');
            savePackage();
        } else {
            toast('Fahrzeugfoto eingefügt – jetzt das Produkt speichern.', 'success');
        }
    } catch (error) {
        toast(error.message, 'error');
    }
});

$('#captureMissingVehicles').addEventListener('click', async () => {
    const targets = (state.packages || []).filter(item => rewardTypeOf(item) === 'vehicle' && !item.image && item.vehicleModel);
    if (!targets.length) {
        toast('Alle Fahrzeugprodukte haben bereits ein Bild.', 'info');
        return;
    }
    let created = 0;
    setCaptureOverlay(true);
    try {
        for (const [index, item] of targets.entries()) {
            try {
                const image = await captureVehiclePhoto(item.vehicleModel, `${item.name} (${index + 1}/${targets.length})`);
                invoke('adminUpdate', { ...item, type:'package', packageId:item.id, image });
                created += 1;
                await new Promise(resolve => setTimeout(resolve, 500));
            } catch (error) {
                toast(`${item.name}: ${error.message}`, 'error');
                await new Promise(resolve => setTimeout(resolve, 1500));
            }
        }
    } finally {
        setCaptureOverlay(false);
    }
    toast(`${created} von ${targets.length} Fahrzeugbildern erstellt.`, created ? 'success' : 'error');
});

$('#saveTheme').addEventListener('click', () => {
    const theme = {
        name:$('#themeName').value,
        font:$('#themeFont').value,
        scale:Number($('#themeScale').value)
    };
    $$('[data-theme-key]').forEach(control => theme[control.dataset.themeKey] = control.value);
    invoke('adminUpdate', {
        type:'theme',
        theme,
        bannerTitle: $('#bannerTitle')?.value || '',
        bannerDescription: $('#bannerDescription')?.value || '',
        bannerImage: pendingBannerImage ?? state.branding?.image ?? '',
        bannerCopyVisible: $('#bannerCopyVisible')?.checked !== false,
        serverName: $('#serverName')?.value || '',
        serverTagline: $('#serverTagline')?.value || '',
        priceDisplay: $('#priceDisplay')?.value || 'coins'
    });
    brandingDirty = false;
    pendingBannerImage = undefined;
    updateSavedState();
});

function openPurchaseExperience(packageId, method) {
    const item = (state.packages || []).find(packageItem => packageItem.id === packageId);
    if (!item) {
        toast('Dieses Produkt ist nicht mehr verfügbar.', 'error');
        return;
    }
    activePurchase = { item, method, step:'review', timeout:null };
    const rewardType = item.rewardType || (item.itemName ? 'item' : (item.vehicleModel ? 'vehicle' : ''));
    const image = $('#purchaseImage');
    image.classList.toggle('is-contain', ['item', 'vehicle'].includes(rewardTypeOf(item)));
    applyImage(image, item.image);
    image.onerror = () => {
        image.hidden = true;
        $('#purchaseArt').classList.remove('has-image');
        image.removeAttribute('src');
    };
    activePurchase.mark = rewardType === 'vehicle'
        ? 'FAHRZEUG'
        : rewardType === 'charslot' ? 'SLOT'
        : rewardType === 'vip' ? 'VIP'
        : method === 'tebex' && Number(item.tebexCoins) > 0 && !rewardType
            ? 'COINS'
            : rewardType === 'item' ? 'ITEM' : 'SHOP';
    $('#purchaseProductMark').textContent = activePurchase.mark;
    $('#purchaseExperience').classList.add('is-open');
    $('#purchaseExperience').classList.remove('is-hidden');
    $('#purchaseExperience').setAttribute('aria-hidden', 'false');
    setPurchaseState('review');
    (Number(state.balance || 0) < effectiveCoins(item) && method === 'coins'
        ? $('#cancelPurchase')
        : $('#confirmPurchase')).focus();
}

function setPurchaseState(step, message = '') {
    if (!activePurchase) return;
    if (step !== 'review') cancelPurchaseHold();
    if (activePurchase.timeout) clearTimeout(activePurchase.timeout);
    activePurchase.timeout = null;
    activePurchase.step = step;
    const item = activePurchase.item;
    const isCoins = activePurchase.method === 'coins';
    const price = effectiveCoins(item);
    const balance = Number(activePurchase.balanceBefore ?? state.balance ?? 0);
    const insufficient = isCoins && balance < price;
    const experience = $('#purchaseExperience');
    const panel = experience.querySelector('.purchase-panel');
    panel.dataset.state = step;
    if ($('#purchaseImage').hidden) {
        $('#purchaseProductMark').textContent = step === 'success'
            ? 'OK'
            : step === 'error' ? 'FEHLER'
                : step === 'checkout' ? 'TEBEX'
                    : activePurchase.mark;
    }

    $('#purchaseEyebrow').textContent = step === 'review'
        ? (isCoins ? 'COIN-KAUF' : 'TEBEX-KAUF')
        : step === 'processing' ? 'IN BEARBEITUNG'
            : step === 'success' ? (activePurchase.method === 'tebex' ? 'ZAHLUNG BESTÄTIGT' : 'KAUF ERFOLGREICH')
                : step === 'checkout' ? 'TEBEX-CHECKOUT'
                    : 'NICHT ABGESCHLOSSEN';
    $('#purchaseTitle').textContent = step === 'review'
        ? item.name
        : step === 'processing' ? 'Kauf wird verarbeitet'
            : step === 'success' ? (activePurchase.method === 'tebex' ? 'Zahlung bestätigt' : 'Kauf erfolgreich')
                : step === 'checkout' ? 'Tebex-Checkout'
                    : 'Kauf fehlgeschlagen';
    $('#purchaseDescription').textContent = step === 'review'
        ? (insufficient
            ? 'Dein Coin-Guthaben reicht dafür noch nicht. Lade Coins auf und komm gleich wieder.'
            : item.description || (isCoins ? 'Kauf und Lieferung werden vom Server geprüft.' : 'Weiter zum sicheren Tebex-Checkout.'))
        : step === 'processing' ? 'Der Server prüft die Zahlung und führt die Lieferung aus.'
            : step === 'success' ? (activePurchase.method === 'tebex'
                ? 'Tebex hat die Zahlung bestätigt. Der Server verarbeitet deine Lieferung.'
                : 'Der Server hat deine Bestellung bestätigt.')
                : step === 'checkout' ? 'Schließe die Zahlung im Tebex-Fenster ab und löse danach deine Transaktions-ID (tbx-…) über „Tebex-Code einlösen“ ein.'
                    : 'Der Server hat den Kauf nicht bestätigt. Prüfe bei Verbindungsproblemen bitte Guthaben und Kaufhistorie.';
    $('#purchasePriceLabel').textContent = isCoins ? 'COIN-PREIS' : 'ZAHLUNGSART';
    $('#purchasePrice').textContent = isCoins
        ? `${price.toLocaleString('de-DE')} Coins`
        : (item.price || 'Tebex-Checkout');
    const showBalanceAfterPurchase = step === 'success' || (step === 'review' && !insufficient);
    $('#purchaseBalanceLabel').textContent = isCoins
        ? (showBalanceAfterPurchase ? 'GUTHABEN DANACH' : 'DEIN GUTHABEN')
        : 'LIEFERUNG';
    const tebexBonus = activePurchase.method === 'tebex' && Number(item.tebexCoins) > 0
        ? `${Number(item.tebexCoins).toLocaleString('de-DE')} Bonus-Coins`
        : '';
    const deliveryLabels = { vehicle:'Fahrzeug', item:'Inventar-Item', charslot:'Charakter-Slot', vip:'VIP-Status' };
    const delivery = [deliveryLabels[rewardTypeOf(item)] || '', tebexBonus].filter(Boolean).join(' · ');
    $('#purchaseBalance').textContent = isCoins
        ? `${Math.max(0, balance - (showBalanceAfterPurchase ? price : 0)).toLocaleString('de-DE')} Coins`
        : delivery || 'Direkte Zustellung';

    const isReview = step === 'review';
    const isProcessing = step === 'processing';
    const isResult = step === 'success' || step === 'error' || step === 'checkout';
    $('#purchaseDetails').hidden = !isReview && isProcessing;
    $('#purchaseProgress').hidden = !isProcessing;
    $('#purchaseResult').hidden = !isResult;
    $('#purchaseResultTitle').textContent = step === 'success'
        ? (activePurchase.method === 'tebex' ? 'Zahlung bestätigt' : 'Kauf erfolgreich')
        : step === 'checkout' ? 'Tebex-Checkout geöffnet'
            : 'Kauf fehlgeschlagen';
    $('#purchaseResultMessage').textContent = message;
    $('#purchaseFootnote').textContent = step === 'review'
        ? 'Der Server bestätigt die Lieferung nach dem Kauf.'
        : step === 'processing' ? 'Bitte kurz warten, bis der Server antwortet.'
            : step === 'checkout' ? 'Das Produkt wird nach bestätigter Tebex-Zahlung ausgeliefert.'
                : step === 'success' ? (activePurchase.method === 'tebex'
                    ? 'Offline-Items werden beim nächsten Beitritt nachgeliefert.'
                    : 'Die Lieferung wurde vom Server bestätigt.')
                    : 'Bei Verbindungsproblemen zuerst Kaufhistorie und Guthaben prüfen.';
    $('#closePurchase').hidden = isProcessing;
    $('#cancelPurchase').hidden = !isReview;
    $('#confirmPurchase').hidden = !isReview;
    $('#confirmPurchase').disabled = insufficient;
    $('#holdAction').textContent = isCoins ? 'Kauf 3 Sek. halten' : 'Checkout 3 Sek. halten';
    $('#holdHint').textContent = 'Gedrückt halten zum Bestätigen';
    $('#finishPurchase').hidden = !isResult;
    $('#finishPurchase').textContent = step === 'success' ? 'Weiter shoppen' : step === 'checkout' ? 'Zurück zum Shop' : 'Schließen';
}

function completePurchaseFromNotice(notice) {
    if (!activePurchase || !notice) return false;
    const waitingForTebexPayment = activePurchase.method === 'tebex'
        && activePurchase.step === 'checkout'
        && notice.type === 'success'
        && /^Tebex-Kauf gutgeschrieben/.test(notice.text || '');
    const waitingForServer = activePurchase.step === 'processing'
        && (notice.type === 'success' || notice.type === 'error' || notice.type === 'info');
    if (!waitingForTebexPayment && !waitingForServer) return false;
    setPurchaseState(notice.type === 'success' ? 'success' : 'error', notice.text || '');
    return true;
}

function confirmPurchase() {
    if (!activePurchase || activePurchase.step !== 'review') return;
    const { item, method } = activePurchase;
    if (method === 'coins' && Number(state.balance || 0) < effectiveCoins(item)) {
        setPurchaseState('review');
        return;
    }
    activePurchase.balanceBefore = Number(state.balance || 0);
    setPurchaseState('processing');
    activePurchase.timeout = setTimeout(() => {
        if (activePurchase?.step === 'processing') {
            setPurchaseState('error', 'Der Server antwortet nicht. Es wurde kein Kauf bestätigt.');
        }
    }, 25000);
    invoke(method === 'coins' ? 'purchase' : 'purchaseTebex', { packageId:item.id });
}

function startPurchaseHold(event) {
    if (!activePurchase || activePurchase.step !== 'review' || $('#confirmPurchase').disabled || purchaseHoldStartedAt) return;
    event.preventDefault();
    purchaseHoldStartedAt = performance.now();
    const button = $('#confirmPurchase');
    button.classList.add('is-holding');
    button.style.setProperty('--hold-progress', '0deg');
    $('#purchaseExperience').querySelector('.purchase-panel').dataset.holding = 'true';
    $('#holdHint').textContent = 'Noch 3 Sekunden halten';
    const tick = now => {
        if (!purchaseHoldStartedAt || activePurchase?.step !== 'review') return;
        const elapsed = now - purchaseHoldStartedAt;
        const progress = Math.min(1, elapsed / 3000);
        button.style.setProperty('--hold-progress', `${progress * 360}deg`);
        const seconds = Math.ceil((3000 - elapsed) / 1000);
        $('#holdHint').textContent = seconds > 0 ? `Noch ${seconds} Sekunde${seconds === 1 ? '' : 'n'} halten` : 'Loslassen — Kauf wird gestartet';
        if (progress >= 1) {
            finishPurchaseHold();
            return;
        }
        purchaseHoldFrame = requestAnimationFrame(tick);
    };
    purchaseHoldFrame = requestAnimationFrame(tick);
}

function cancelPurchaseHold() {
    if (purchaseHoldFrame) cancelAnimationFrame(purchaseHoldFrame);
    purchaseHoldFrame = 0;
    purchaseHoldStartedAt = 0;
    $('#confirmPurchase')?.classList.remove('is-holding');
    $('#confirmPurchase')?.style.removeProperty('--hold-progress');
    const panel = $('#purchaseExperience')?.querySelector('.purchase-panel');
    if (panel) delete panel.dataset.holding;
    if (activePurchase?.step === 'review') {
        $('#holdAction').textContent = activePurchase.method === 'coins' ? 'Kauf 3 Sek. halten' : 'Checkout 3 Sek. halten';
        $('#holdHint').textContent = 'Gedrückt halten zum Bestätigen';
    }
}

function finishPurchaseHold() {
    if (!purchaseHoldStartedAt || performance.now() - purchaseHoldStartedAt < 3000) return;
    cancelPurchaseHold();
    if ($('#purchaseExperience').classList.contains('is-open') && activePurchase?.step === 'review') {
        confirmPurchase();
    }
}

function closePurchaseExperience() {
    cancelPurchaseHold();
    if (activePurchase?.timeout) clearTimeout(activePurchase.timeout);
    activePurchase = null;
    $('#purchaseExperience').classList.remove('is-open');
    $('#purchaseExperience').classList.add('is-hidden');
    $('#purchaseExperience').setAttribute('aria-hidden', 'true');
}

$('#confirmPurchase').addEventListener('pointerdown', startPurchaseHold);
$('#confirmPurchase').addEventListener('pointerup', () => {
    if (purchaseHoldStartedAt && performance.now() - purchaseHoldStartedAt >= 3000) finishPurchaseHold();
    else cancelPurchaseHold();
});
$('#confirmPurchase').addEventListener('pointerleave', cancelPurchaseHold);
$('#confirmPurchase').addEventListener('pointercancel', cancelPurchaseHold);
$('#confirmPurchase').addEventListener('keydown', event => {
    if (event.key === ' ' || event.key === 'Enter') {
        event.preventDefault();
        if (!event.repeat) startPurchaseHold(event);
    }
});
$('#confirmPurchase').addEventListener('keyup', event => {
    if (event.key === ' ' || event.key === 'Enter') {
        event.preventDefault();
        if (purchaseHoldStartedAt && performance.now() - purchaseHoldStartedAt >= 3000) finishPurchaseHold();
        else cancelPurchaseHold();
    }
});
$('#confirmPurchase').addEventListener('click', event => event.preventDefault());
window.addEventListener('blur', cancelPurchaseHold);
$('#cancelPurchase').addEventListener('click', closePurchaseExperience);
$('#closePurchase').addEventListener('click', closePurchaseExperience);
$('#finishPurchase').addEventListener('click', closePurchaseExperience);
$('#purchaseExperience').addEventListener('click', event => {
    if (event.target === $('#purchaseExperience') || event.target.classList.contains('purchase-backdrop')) {
        if (activePurchase?.step === 'review' || activePurchase?.step === 'checkout') closePurchaseExperience();
    }
});

function showConfirmation(message, action) {
    confirmAction = action;
    $('#confirmMessage').textContent = message;
    $('#confirmDialog').classList.remove('is-hidden');
    $('#confirmDialog').setAttribute('aria-hidden', 'false');
    $('#acceptConfirm').focus();
}

function closeConfirmation() {
    confirmAction = null;
    $('#confirmDialog').classList.add('is-hidden');
    $('#confirmDialog').setAttribute('aria-hidden', 'true');
}

$('#cancelConfirm').addEventListener('click', closeConfirmation);
$('#acceptConfirm').addEventListener('click', () => {
    const action = confirmAction;
    closeConfirmation();
    if (action) action();
});

function updateItemPreview() {
    const preview = $('#itemPreview');
    if (!preview) return;
    const form = collectPackageForm();
    const ownImage = form.image;
    const autoImage = !ownImage && form.rewardType === 'item' ? oxImageFor(form.itemName) : '';
    const item = { ...form, image:ownImage || autoImage };
    preview.replaceChildren(buildStoreCard(item, { preview:true }));
    $('#packageImageFilename').textContent = !ownImage
        ? (autoImage ? 'Automatisch: Bild aus ox_inventory' : (form.rewardType === 'vehicle' ? 'Kein Bild – wird beim Speichern automatisch fotografiert' : 'Kein Bild'))
        : ownImage.startsWith('db:') ? 'Gespeichertes Bild'
            : ownImage.startsWith('data:') ? 'Neues Bild (wird beim Speichern hochgeladen)'
                : ownImage.startsWith('nui://') ? 'Bild aus ox_inventory'
                    : 'Bild-URL';
}

['packageName','packageDescription','packageCoins','packageImage','packagePrice','packageVehicleModel','packageFeatured','packageTebexId'].forEach(id => {
    $(`#${id}`)?.addEventListener('input', updateItemPreview);
});

function openRedeemDialog() {
    $('#redeemCode').value = '';
    $('#redeemStatus').textContent = '';
    $('#redeemStatus').className = 'redeem-status';
    $('#redeemDialog').classList.remove('is-hidden');
    $('#redeemDialog').setAttribute('aria-hidden', 'false');
    $('#redeemCode').focus();
}

function closeRedeemDialog() {
    $('#redeemDialog').classList.add('is-hidden');
    $('#redeemDialog').setAttribute('aria-hidden', 'true');
}

function submitRedeem() {
    const code = $('#redeemCode').value.trim().toLowerCase();
    const status = $('#redeemStatus');
    if (!/^tbx-[a-z0-9]+-[a-z0-9]+$/.test(code)) {
        status.textContent = 'Format: tbx-xxxxxxxxxxxxx-xxxxxx';
        status.className = 'redeem-status is-error';
        return;
    }
    const button = $('#submitRedeem');
    button.disabled = true;
    status.textContent = 'Wird bei Tebex geprüft …';
    status.className = 'redeem-status';
    redeemRequest(code).then(result => {
        button.disabled = false;
        status.textContent = result?.message || 'Unbekannte Antwort.';
        status.className = `redeem-status ${result?.ok ? 'is-success' : 'is-error'}`;
        if (result?.ok) setTimeout(closeRedeemDialog, 2500);
    });
}

$('#openRedeem').addEventListener('click', openRedeemDialog);
$('#cancelRedeem').addEventListener('click', closeRedeemDialog);
$('#submitRedeem').addEventListener('click', submitRedeem);
$('#redeemCode').addEventListener('keydown', event => {
    if (event.key === 'Enter') submitRedeem();
});
$('#setVip').addEventListener('click', () => invoke('adminUpdate', {
    type:'setVip',
    target:Number($('#vipTarget').value),
    tier:$('#vipTier').value,
    days:Number($('#vipDays').value)
}));
$('#adjustSlots').addEventListener('click', () => invoke('adminUpdate', {
    type:'adjustSlots',
    target:Number($('#slotTarget').value),
    amount:Number($('#slotAmount').value)
}));

function toast(text, type = 'info') {
    const element = $('#toast');
    element.textContent = text;
    element.style.borderColor = type === 'error' ? '#ef4444' : type === 'success' ? '#22c55e' : 'rgba(255,255,255,.1)';
    element.classList.add('show');
    clearTimeout(toast.timeout);
    toast.timeout = setTimeout(() => element.classList.remove('show'), 2800);
}

function escapeHtml(value) {
    return String(value ?? '').replace(/[&<>"']/g, char => ({ '&':'&amp;', '<':'&lt;', '>':'&gt;', '"':'&quot;', "'":'&#039;' }[char]));
}

window.addEventListener('keydown', event => {
    if (event.key !== 'Escape') return;
    event.preventDefault();
    if (!$('#purchaseExperience').classList.contains('is-hidden')) {
        if (activePurchase?.step !== 'processing') closePurchaseExperience();
        return;
    }
    if (!$('#confirmDialog').classList.contains('is-hidden')) {
        closeConfirmation();
        return;
    }
    if (!$('#redeemDialog').classList.contains('is-hidden')) {
        closeRedeemDialog();
        return;
    }
    if (document.body.classList.contains('is-capturing')) return;
    if (!$('#adminPanel').classList.contains('is-hidden')) {
        if ($('#adminPanel').contains(document.activeElement)) document.activeElement.blur();
        $('#adminPanel').classList.add('is-hidden');
        $('#adminPanel').setAttribute('aria-hidden', 'true');
        return;
    }
    if ($('#app').contains(document.activeElement) || $('#adminPanel').contains(document.activeElement)) document.activeElement.blur();
    $('#adminPanel').classList.add('is-hidden');
    $('#adminPanel').setAttribute('aria-hidden', 'true');
    $('#app').classList.add('is-hidden');
    $('#app').setAttribute('aria-hidden', 'true');
    invoke('close');
});

if (window.location.protocol === 'file:') {
    fetchData();
}
