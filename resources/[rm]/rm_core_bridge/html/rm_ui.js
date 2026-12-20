/*
  rm_core_bridge :: html/rm_ui.js
  Gemeinsames NUI-Kit fuer alle rm_*-Oberflaechen (window.RMUI).

  Einbinden (nach rm_theme.css):
    <script src="https://cfx-nui-rm_core_bridge/html/rm_ui.js"></script>

  Grundsaetze:
    * Daten werden ausschliesslich per textContent gesetzt (kein innerHTML mit Server-/Spielerdaten).
    * Jede Aktion geht ueber rm:call an den eigenen Ressourcen-Server, der alles erneut prueft.
    * ESC schliesst immer, Ruecktaste nur wenn kein Eingabefeld fokussiert ist (kein Fokus-Leak).
*/
(() => {
  'use strict';

  const RES = (typeof GetParentResourceName === 'function') ? GetParentResourceName() : 'rm_dev';

  // ---------------------------------------------------------------------------
  // Texte fuer Server-Gruende (Module ergaenzen per RMUI.addReasons)
  // ---------------------------------------------------------------------------
  const REASONS = {
    rate_limited: 'Zu viele Anfragen – bitte kurz warten.', not_loaded: 'Charakter nicht geladen.',
    no_permission: 'Keine Berechtigung.', cooldown: 'Bitte kurz warten.', timeout: 'Keine Antwort (Zeitüberschreitung).',
    nui_error: 'Verbindung zur Oberfläche fehlgeschlagen.', internal_error: 'Interner Serverfehler.',
    invalid_callback: 'Ungültiger Aufruf.', invalid_input: 'Ungültige Eingabe.', invalid_amount: 'Ungültiger Betrag.',
    invalid_count: 'Ungültige Menge.', invalid_item: 'Unbekannte Ware.', invalid_target: 'Ungültiges Ziel.',
    too_far: 'Zu weit entfernt.', target_too_far: 'Die Person ist zu weit entfernt.', lock_timeout: 'Vorgang blockiert – bitte erneut versuchen.',
    insufficient_funds: 'Nicht genug Geld.', cannot_carry: 'Du kannst das nicht mehr tragen.', not_enough_items: 'Nicht genug Gegenstände.',
    inventory_not_running: 'Inventar nicht verfügbar.', no_capability: 'Dieses Recht fehlt dir.', not_on_duty: 'Du bist nicht im Dienst.',
    outside_jurisdiction: 'Außerhalb des Zuständigkeitsgebiets.', amount_exceeds_limit: 'Betrag überschreitet dein Limit.',
    percent_exceeds_limit: 'Prozentwert überschreitet dein Limit.', minutes_exceeds_limit: 'Dauer überschreitet dein Limit.',
    level_exceeds_limit: 'Stufe überschreitet dein Limit.', quota_exhausted: 'Kontingent ausgeschöpft.',
    signoff_required: 'Gegenzeichnung erforderlich – Anfrage wurde gestellt.', signoff_invalid: 'Freigabe ungültig oder abgelaufen.',
    signoff_requested: 'Gegenzeichnung angefragt.', target_immune: 'Die Person ist immun.', mentor_required: 'In der Probezeit nur mit Mentor in der Nähe.',
    suspended: 'Suspendiert.', skill_failed: 'Geschicklichkeitsprobe misslungen.', job_inactive: 'Der Beruf ist deaktiviert.',
    declined: 'Abgelehnt.', not_found: 'Nicht gefunden.', db_error: 'Datenbankfehler.', unknown_city: 'Unbekannte Stadtkasse.',
  };
  const addReasons = (map) => Object.assign(REASONS, map || {});
  const reason = (code) => REASONS[code] || (typeof code === 'string' && code ? code : 'Unbekannter Fehler');

  // ---------------------------------------------------------------------------
  // DOM-Helfer
  // ---------------------------------------------------------------------------
  function h(tag, props, ...kids) {
    const el = document.createElement(tag);
    if (props) {
      for (const [k, v] of Object.entries(props)) {
        if (v === undefined || v === null || v === false) continue;
        if (k === 'class') el.className = v;
        else if (k === 'text') el.textContent = String(v);
        else if (k.startsWith('on') && typeof v === 'function') el.addEventListener(k.slice(2).toLowerCase(), v);
        else if (k === 'value') el.value = v;
        else if (k === 'checked') el.checked = true;
        else if (k === 'disabled') el.disabled = true;
        else if (k === 'selected') el.selected = true;
        else if (k === 'style') el.style.cssText = v;
        else el.setAttribute(k, v === true ? '' : String(v));
      }
    }
    for (const kid of kids.flat(Infinity)) {
      if (kid === null || kid === undefined || kid === false) continue;
      el.appendChild(kid instanceof Node ? kid : document.createTextNode(String(kid)));
    }
    return el;
  }

  const $ = (id) => document.getElementById(id);
  const arr = (x) => Array.isArray(x) ? x : (x && typeof x === 'object' ? Object.values(x) : []);
  const obj = (x) => (Array.isArray(x) && x.length === 0) || !x || typeof x !== 'object' ? {} : x;
  const money = (c) => '$' + ((Number(c) || 0) / 100).toLocaleString('de-DE', { minimumFractionDigits: 2, maximumFractionDigits: 2 });
  const fmtDate = (ts) => ts ? new Date(Number(ts) * 1000).toLocaleString('de-DE', { dateStyle: 'short', timeStyle: 'short' }) : '–';
  const fmtMin = (sec) => {
    const m = Math.max(0, Math.round((Number(sec) || 0) / 60));
    return m >= 60 ? `${Math.floor(m / 60)} Std. ${m % 60} Min.` : `${m} Min.`;
  };
  const badge = (text, cls) => h('span', { class: 'rm-badge' + (cls ? ' ' + cls : ''), text });
  const btn = (label, onclick, cls, attrs) => h('button', Object.assign({ class: 'rm-btn' + (cls ? ' ' + cls : ''), text: label, onclick, type: 'button' }, attrs || {}));

  function inp(value, oninput, attrs) {
    return h('input', Object.assign({ class: 'rm-input', value: value ?? '', oninput: (e) => oninput(e.target.value), type: 'text' }, attrs || {}));
  }
  function num(value, onchange, attrs) {
    return h('input', Object.assign({
      class: 'rm-input num', type: 'number', value: (value === undefined || value === null) ? '' : value,
      oninput: (e) => { const v = e.target.value; onchange(v === '' ? null : Number(v)); },
    }, attrs || {}));
  }
  /** Eingabe in Dollar, Rueckgabe in Cent (Integer) */
  function moneyInp(cents, onchange, attrs) {
    return num(cents === undefined || cents === null ? '' : (Number(cents) / 100).toFixed(2),
      (v) => onchange(v === null || Number.isNaN(v) ? null : Math.round(v * 100)), Object.assign({ step: '0.01', min: '0' }, attrs || {}));
  }
  function sel(options, current, onchange, attrs) {
    const s = h('select', Object.assign({ class: 'rm-select', onchange: (e) => onchange(e.target.value) }, attrs || {}));
    for (const o of options) s.appendChild(h('option', { value: o.value, text: o.label, selected: String(o.value) === String(current ?? '') }));
    return s;
  }
  function chk(label, checked, onchange, attrs) {
    return h('label', { class: 'rm-check' }, h('input', Object.assign({ type: 'checkbox', checked: !!checked, onchange: (e) => onchange(e.target.checked) }, attrs || {})), ' ', label);
  }
  const field = (label, control) => h('label', { class: 'rm-field' }, h('span', { class: 'rm-label', text: label }), control);

  // ---------------------------------------------------------------------------
  // Toast
  // ---------------------------------------------------------------------------
  let toastEl = null;
  let toastTimer = null;
  function toast(msg, type) {
    if (!toastEl) {
      toastEl = h('div', { class: 'rm-toast', role: 'status', 'aria-live': 'polite' });
      document.body.appendChild(toastEl);
    }
    toastEl.textContent = msg || '';
    toastEl.className = 'rm-toast show' + (type === 'error' ? ' err' : type === 'success' ? ' ok' : '');
    clearTimeout(toastTimer);
    toastTimer = setTimeout(() => { toastEl.className = 'rm-toast'; }, 4500);
  }

  // ---------------------------------------------------------------------------
  // Server-Kommunikation
  // ---------------------------------------------------------------------------
  function post(name, body) {
    return fetch(`https://${RES}/${name}`, {
      method: 'POST', headers: { 'Content-Type': 'application/json; charset=UTF-8' }, body: JSON.stringify(body || {}),
    }).then((r) => r.json()).catch(() => ({ ok: false, data: 'nui_error' }));
  }
  // nil-Loecher vermeiden: Lua-Seite bekommt false statt null
  const cleanArg = (v) => (v === undefined || v === null ? false : v);
  const call = (name, ...args) => post('rm:call', { name: `${RES}:${name}`, args: args.map(cleanArg), n: args.length });
  const callT = (timeout, name, ...args) => post('rm:call', { name: `${RES}:${name}`, args: args.map(cleanArg), n: args.length, timeout });

  /** Fuehrt einen Aufruf aus und zeigt Erfolg/Fehler als Toast. */
  async function act(promise, okMsg) {
    const r = await promise;
    if (r && r.ok) { if (okMsg) toast(okMsg, 'success'); } else toast(reason(r && r.data), 'error');
    return r || { ok: false };
  }

  // ---------------------------------------------------------------------------
  // Modale Dialoge
  // ---------------------------------------------------------------------------
  let modalState = null;
  function modal(title, body, buttons) {
    return new Promise((resolve) => {
      closeModal(null);
      const bb = h('div', { class: 'rm-row' });
      const box = h('div', { class: 'rm-modal rm-parchment', role: 'dialog', 'aria-modal': 'true' },
        h('h3', { text: title }), body || null, bb);
      const back = h('div', { class: 'rm-modal-back' }, box);
      for (const b of buttons) {
        bb.appendChild(h('button', {
          class: b.cls || 'rm-btn', text: b.label, type: 'button', 'data-primary': b.primary ? '1' : null, onclick: () => closeModal(b.value),
        }));
      }
      document.body.appendChild(back);
      modalState = { back, resolve, bb };
      const first = box.querySelector('input, textarea, select') || bb.querySelector('[data-primary]') || bb.lastChild;
      if (first) setTimeout(() => first.focus(), 0);
    });
  }
  function closeModal(value) {
    if (!modalState) return;
    const { back, resolve } = modalState;
    modalState = null;
    back.remove();
    resolve(value === undefined ? null : value);
  }
  const modalOpen = () => modalState !== null;
  const confirmDlg = (title, text, okLabel, danger) => modal(title, h('p', { text }), [
    { label: 'Abbrechen', value: false, cls: 'rm-btn ghost' },
    { label: okLabel || 'Bestätigen', value: true, cls: danger ? 'rm-btn danger' : 'rm-btn', primary: true },
  ]);
  async function promptDlg(title, label, def, attrs) {
    const i = inp(def || '', () => {}, attrs || {});
    const r = await modal(title, field(label, i), [
      { label: 'Abbrechen', value: false, cls: 'rm-btn ghost' }, { label: 'OK', value: 'ok', cls: 'rm-btn', primary: true },
    ]);
    return r === 'ok' ? i.value : null;
  }

  // ---------------------------------------------------------------------------
  // Tastatur & Schliessen
  // ---------------------------------------------------------------------------
  const isTyping = (e) => {
    const t = e.target;
    if (!t || !t.tagName) return false;
    const tag = t.tagName;
    return (tag === 'INPUT' && !['checkbox', 'radio', 'button'].includes(t.type)) || tag === 'TEXTAREA' || tag === 'SELECT' || t.isContentEditable;
  };

  /** Sendet rm:close an die eigene Ressource (gibt den NUI-Fokus frei). */
  const releaseFocus = () => post('rm:close', {});

  /**
   * Installiert die Standard-Tastenbelegung.
   * opts.isOpen(): boolean, opts.close(): schliesst die Ansicht (muss releaseFocus aufrufen),
   * opts.onKey(e): optional, weitere Tasten (wird nur bei offener Ansicht ohne Modal aufgerufen).
   */
  function installKeys(opts) {
    document.addEventListener('keydown', (e) => {
      if (modalOpen()) {
        if (e.key === 'Escape') { e.preventDefault(); closeModal(null); } else if (e.key === 'Enter' && e.target && e.target.tagName === 'INPUT') {
          const p = modalState.bb.querySelector('[data-primary]');
          if (p) { e.preventDefault(); p.click(); }
        }
        return;
      }
      if (!opts.isOpen()) return;
      if (e.key === 'Escape' || (e.key === 'Backspace' && !isTyping(e))) { e.preventDefault(); opts.close(); return; }
      if (opts.onKey) opts.onKey(e, isTyping(e));
    });
  }

  /** Nachrichten-Verteiler: handlers[action](msg) */
  function onMessage(handlers) {
    window.addEventListener('message', (ev) => {
      const m = ev.data || {};
      const fn = handlers[m.action];
      if (typeof fn === 'function') fn(m);
    });
  }

  window.RMUI = Object.freeze({
    RES, REASONS, addReasons, reason, h, $, arr, obj, money, fmtDate, fmtMin, badge, btn, inp, num, moneyInp, sel, chk, field,
    toast, post, call, callT, act, modal, closeModal, modalOpen, confirm: confirmDlg, prompt: promptDlg,
    isTyping, releaseFocus, installKeys, onMessage,
  });
})();
