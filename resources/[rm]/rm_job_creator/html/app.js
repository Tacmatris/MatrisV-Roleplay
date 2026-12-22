/*
  rm_job_creator :: app.js
  NUI fuer Berufe, Leitung, Gegenzeichnung und den Admin-Job-Creator.
  Sicherheit: Alle Texte werden per textContent gesetzt (kein innerHTML mit Daten).
  Jede Aktion geht ueber rm:call an den Server, der alles erneut prueft.
*/
(() => {
  'use strict';

  const RES = (typeof GetParentResourceName === 'function') ? GetParentResourceName() : 'rm_job_creator';
  const $ = (id) => document.getElementById(id);

  // ---------------------------------------------------------------------------
  // Texte fuer Server-Gruende
  // ---------------------------------------------------------------------------
  const REASONS = {
    rate_limited: 'Zu viele Anfragen – bitte kurz warten.', not_loaded: 'Charakter nicht geladen.', no_permission: 'Keine Berechtigung.',
    no_job: 'Du hast keinen Beruf.', cooldown: 'Bitte kurz warten.', timeout: 'Keine Antwort (Zeitüberschreitung).',
    nui_error: 'Verbindung zur Oberfläche fehlgeschlagen.', internal_error: 'Interner Serverfehler.', invalid_callback: 'Ungültiger Aufruf.',
    invalid_input: 'Ungültige Eingabe.', invalid_amount: 'Ungültiger Betrag.', invalid_level: 'Ungültige Stufe.', invalid_action: 'Ungültige Aktion.',
    invalid_data: 'Unvollständige Angaben.', invalid_target: 'Ungültiges Ziel.', invalid_key: 'Ungültiger Schlüssel.', invalid_rule: 'Ungültige Regel.',
    invalid_jobs: 'Ungültige Job-Auswahl.', invalid_state: 'Ungültiger Zustand.', invalid_direction: 'Ungültige Richtung.',
    invalid_capability: 'Unbekanntes Recht.', invalid_duration: 'Ungültige Dauer.', invalid_supplier: 'Ungültiger Lieferant.',
    unknown_job: 'Unbekannter Beruf.', unknown_grade: 'Unbekannter Rang.', unknown_zone: 'Unbekannte Zone.', unknown_department: 'Unbekannte Abteilung.',
    unknown_version: 'Unbekannte Version.', unknown_preset: 'Unbekannte Vorlage.', unknown_signoff: 'Gegenzeichnung existiert nicht mehr.',
    unknown_delegation: 'Delegation existiert nicht mehr.', unknown_contract: 'Vertrag existiert nicht.', unknown_flag: 'Flag existiert nicht.',
    unknown_target: 'Person nicht gefunden.', job_exists: 'Schlüssel bereits vergeben.', job_full: 'Der Beruf ist voll besetzt.',
    job_inactive: 'Der Beruf ist deaktiviert.', already_member: 'Bereits Mitglied.', already_on_duty: 'Bereits im Dienst.',
    already_in_notice: 'Kündigung läuft bereits.', already_voted: 'Du hast bereits abgestimmt.', already_settled: 'Bereits abgeschlossen.',
    not_member: 'Kein Mitglied.', not_on_duty: 'Nicht im Dienst.', not_in_notice: 'Keine laufende Kündigung.',
    max_jobs_reached: 'Maximale Anzahl an Berufen erreicht.', grade_too_high: 'Rang zu hoch für deine Befugnis.', grade_too_low: 'Dein Rang reicht nicht.',
    target_outranks: 'Die Person steht im Rang über dir.', target_too_far: 'Die Person ist zu weit entfernt.', too_far: 'Zu weit entfernt.',
    self_hire: 'Du kannst dich nicht selbst einstellen.', self_promotion: 'Keine Selbstbeförderung.', self_mentor: 'Niemand ist sein eigener Mentor.',
    self_delegation: 'Keine Delegation an dich selbst.', self_approval: 'Du kannst deine eigene Anfrage nicht gegenzeichnen.',
    same_account: 'Gleicher Spieler-Account – Freigabe nicht erlaubt.', use_resign: 'Nutze „Kündigen“ für dich selbst.',
    offer_declined: 'Angebot abgelehnt oder nicht beantwortet.', signoff_required: 'Gegenzeichnung erforderlich.',
    signoff_invalid: 'Freigabe ungültig oder abgelaufen.', signoff_vetoed: 'Veto eingelegt.', signoff_veto: 'Veto eingelegt.',
    signoff_not_required: 'Keine Gegenzeichnung nötig.', signoff_ineligible_vote: 'Nicht berechtigt zur Gegenzeichnung.',
    no_approver: 'Niemand kann diese Aktion freigeben.', no_approve_right: 'Kein Freigaberecht.', approver_job_missing: 'Freigebender Beruf fehlt.',
    too_many_pending: 'Zu viele offene Anfragen.', capability_denied: 'Recht verweigert.', no_capability: 'Dieses Recht fehlt dir.',
    not_delegable: 'Dieses Recht ist nicht delegierbar.', cannot_redelegate: 'Delegierte Rechte können nicht weitergegeben werden.',
    too_many_delegations: 'Zu viele aktive Delegationen.', minutes_exceeds_limit: 'Dauer überschreitet das Limit.',
    amount_exceeds_limit: 'Betrag überschreitet dein Limit.', level_exceeds_limit: 'Stufe überschreitet dein Limit.',
    percent_exceeds_limit: 'Prozentwert überschreitet dein Limit.', level_not_defined: 'Stufe ist nicht definiert.',
    escalation_too_low: 'Eskalationsstufe zu niedrig.', quota_exhausted: 'Kontingent ausgeschöpft.', skill_failed: 'Geschicklichkeitsprobe misslungen.',
    outside_jurisdiction: 'Außerhalb des Zuständigkeitsgebiets.', outside_undercover_zone: 'Außerhalb des Undercover-Gebiets.',
    not_in_duty_zone: 'Dienstbeginn nur im Dienstgebiet.', weather_forbidden: 'Bei diesem Wetter nicht möglich.', too_cold: 'Zu kalt.',
    too_hot: 'Zu heiß.', wrong_time: 'Zu dieser Uhrzeit nicht möglich.', mentor_required: 'In der Probezeit nur mit Mentor in der Nähe.',
    mentor_not_member: 'Mentor ist kein Mitglied.', mentor_grade_too_low: 'Rang des Mentors zu niedrig.', suspended: 'Suspendiert.',
    undercover_disabled: 'Undercover nicht freigegeben.', undercover_restricted: 'Undercover hier nicht erlaubt.', target_immune: 'Die Person ist immun.',
    insufficient_funds: 'Nicht genug Geld.', payout_failed: 'Auszahlung fehlgeschlagen.', db_error: 'Datenbankfehler.',
    db_transaction_failed: 'Datenbank-Transaktion fehlgeschlagen.', confirm_mismatch: 'Bestätigung stimmt nicht.', conflicts: 'Konflikte verhindern das Speichern.',
    department_cycle: 'Zirkuläre Abteilungs-Hierarchie.', department_in_use: 'Abteilung wird noch verwendet.', self_parent: 'Abteilung kann nicht ihr eigener Elternteil sein.',
    career_license_missing: 'Erforderliche Lizenz fehlt.', career_mentor_missing: 'Mentor-Zustimmung fehlt.', career_mentor_offline: 'Mentor nicht anwesend.',
    career_min_days: 'Mindestzeit im Rang nicht erreicht.', career_min_duty: 'Mindest-Dienststunden nicht erreicht.', no_career_step: 'Kein Karriereschritt definiert.',
    license_module_missing: 'Lizenzmodul nicht aktiv.', own_flag: 'Eigene Flags kannst du nicht auflösen.', not_economic: 'Kein Wirtschaftsrecht.',
    not_enough_rivals: 'Zu wenige Gegenspieler im Dienst.', too_many_participants: 'Zu viele Beteiligte.', delegation_revoked: 'Delegation entzogen.',
    member_removed: 'Mitglied entfernt.', expired: 'Abgelaufen.', vetoed: 'Veto.', no_coords: 'Position unbekannt.', invalid_event: 'Ungültiges Ereignis.',
  };
  const reason = (code) => REASONS[code] || (typeof code === 'string' ? code : 'Unbekannter Fehler');

  const WEATHER = ['SUNNY', 'CLOUDS', 'OVERCAST', 'HIGHPRESSURE', 'MISTY', 'FOG', 'DRIZZLE', 'SHOWER', 'RAIN', 'THUNDERSTORM', 'SLEET', 'SNOWLIGHT', 'SNOW', 'BLIZZARD', 'SANDSTORM'];
  const RISK_LABEL = { low: 'gering', medium: 'mittel', high: 'hoch', critical: 'kritisch' };
  const CAT_LABEL = {
    job: 'Verwaltung', law: 'Gesetz', medical: 'Medizin', economy: 'Wirtschaft', government: 'Regierung', bank: 'Bank', justice: 'Justiz',
    church: 'Kirche', trade: 'Handel', craft: 'Handwerk', transport: 'Verkehr', social: 'Gesellschaft & Unterhaltung', politics: 'Politik & Wahlen',
    crime: 'Unterwelt', bounty: 'Kopfgeld', civil: 'Zivil', animals: 'Tiere', housing: 'Immobilien', custom: 'Eigene',
  };

  // ---------------------------------------------------------------------------
  // Zustand
  // ---------------------------------------------------------------------------
  const S = {
    open: false, view: 'jobs', state: null, commands: {}, my: null, signoffs: [],
    boss: { job: null, data: null, sub: null, nearby: [], delegateNearby: [] },
    admin: {
      meta: null, sub: 'jobs', draft: null, isNew: false, dirty: false, conflicts: [], versions: [], info: {},
      tab: 'general', grade: 0, capFilter: '', checkTimer: null, checkSeq: 0,
      zoneForm: null, deptForm: null, matrixForm: { a: '', b: '', rule: 'deny' }, activityForm: null,
      exportSel: {}, exportFormat: 'json', exportText: '', importText: '', importFormat: 'json', importOverwrite: false, importDry: true, importReport: null,
      flags: null, checkAll: null, memberForm: { target: '', job: '', grade: 0 },
    },
    modalOpen: false,
  };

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

  const arr = (x) => Array.isArray(x) ? x : (x && typeof x === 'object' ? Object.values(x) : []);
  const obj = (x) => (Array.isArray(x) && x.length === 0) || !x || typeof x !== 'object' ? {} : x;
  const clone = (x) => JSON.parse(JSON.stringify(x === undefined ? null : x));
  const money = (c) => '$' + ((Number(c) || 0) / 100).toLocaleString('de-DE', { minimumFractionDigits: 2, maximumFractionDigits: 2 });
  const fmtDate = (ts) => ts ? new Date(Number(ts) * 1000).toLocaleString('de-DE', { dateStyle: 'short', timeStyle: 'short' }) : '–';
  const fmtMin = (sec) => { const m = Math.max(0, Math.round((Number(sec) || 0) / 60)); return m >= 60 ? `${Math.floor(m / 60)} Std. ${m % 60} Min.` : `${m} Min.`; };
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
    return h('label', { class: 'check' }, h('input', Object.assign({ type: 'checkbox', checked: !!checked, onchange: (e) => onchange(e.target.checked) }, attrs || {})), label);
  }
  const field = (label, control) => h('label', { class: 'field' }, label, control);
  function chips(options, selected, onchange) {
    const set = new Set(arr(selected));
    return h('div', { class: 'chips' }, options.map((o) => chk(o.label, set.has(o.value), (on) => {
      if (on) set.add(o.value); else set.delete(o.value);
      onchange(Array.from(set).sort());
    })));
  }

  function setStatus(msg, type) {
    const el = $('status-line');
    el.textContent = msg || '';
    el.className = type || '';
    clearTimeout(setStatus.t);
    if (msg) setStatus.t = setTimeout(() => { el.textContent = ''; el.className = ''; }, 7000);
  }

  // ---------------------------------------------------------------------------
  // Server-Kommunikation
  // ---------------------------------------------------------------------------
  function post(name, body) {
    return fetch(`https://${RES}/${name}`, {
      method: 'POST', headers: { 'Content-Type': 'application/json; charset=UTF-8' }, body: JSON.stringify(body || {}),
    }).then((r) => r.json()).catch(() => ({ ok: false, data: 'nui_error' }));
  }
  const cleanArg = (v) => (v === undefined || v === null ? false : v);
  function call(name, ...args) {
    return post('rm:call', { name: `${RES}:${name}`, args: args.map(cleanArg), n: args.length });
  }
  function callT(timeout, name, ...args) {
    return post('rm:call', { name: `${RES}:${name}`, args: args.map(cleanArg), n: args.length, timeout });
  }
  async function act(promise, okMsg) {
    const r = await promise;
    if (r && r.ok) { if (okMsg) setStatus(okMsg, 'success'); }
    else setStatus(reason(r && r.data), 'error');
    return r || { ok: false };
  }

  // ---------------------------------------------------------------------------
  // Modale Dialoge
  // ---------------------------------------------------------------------------
  let modalResolve = null;
  function modal(title, body, buttons) {
    return new Promise((resolve) => {
      if (modalResolve) modalResolve(null);
      $('modal-title').textContent = title;
      const mb = $('modal-body');
      mb.replaceChildren(body || '');
      const bb = $('modal-buttons');
      bb.replaceChildren(...buttons.map((b) => h('button', {
        class: b.cls || 'rm-btn', text: b.label, type: 'button', 'data-primary': b.primary ? '1' : null, onclick: () => closeModal(b.value),
      })));
      modalResolve = resolve;
      S.modalOpen = true;
      $('modal').classList.remove('rm-hidden');
      const first = mb.querySelector('input, textarea, select') || bb.querySelector('[data-primary]') || bb.lastChild;
      if (first) setTimeout(() => first.focus(), 0);
    });
  }
  function closeModal(value) {
    $('modal').classList.add('rm-hidden');
    S.modalOpen = false;
    const r = modalResolve;
    modalResolve = null;
    if (r) r(value === undefined ? null : value);
  }
  const confirmDlg = (title, text, okLabel, danger) => modal(title, h('p', { text }), [
    { label: 'Abbrechen', value: false, cls: 'rm-btn ghost dark' },
    { label: okLabel || 'Bestätigen', value: true, cls: danger ? 'rm-btn danger' : 'rm-btn', primary: true },
  ]);
  async function promptDlg(title, label, def, extra) {
    const i = inp(def || '', () => {}, extra || {});
    const r = await modal(title, field(label, i), [
      { label: 'Abbrechen', value: false, cls: 'rm-btn ghost dark' }, { label: 'OK', value: 'ok', cls: 'rm-btn', primary: true },
    ]);
    return r === 'ok' ? i.value : null;
  }
  function showText(title, text) {
    const ta = h('textarea', { class: 'rm-textarea', readonly: true, value: text || '' });
    return modal(title, h('div', { class: 'col' }, ta, h('div', { class: 'row' }, btn('In Zwischenablage', () => copyFrom(ta), 'ghost'))),
      [{ label: 'Schließen', value: true, cls: 'rm-btn', primary: true }]);
  }
  function copyFrom(ta) {
    ta.focus();
    ta.select();
    try { document.execCommand('copy'); setStatus('In die Zwischenablage kopiert.', 'success'); } catch (e) { setStatus('Kopieren nicht möglich – bitte manuell markieren.', 'error'); }
  }
  function conflictList(list) {
    return h('div', { class: 'col' }, arr(list).map((c) => h('div', { class: 'conflict ' + (c.level || 'info') },
      h('div', { text: c.message || c.code }), c.path ? h('div', { class: 'path', text: c.path }) : null)));
  }

  // ---------------------------------------------------------------------------
  // Hauptfenster
  // ---------------------------------------------------------------------------
  const isTyping = (e) => {
    const t = e.target;
    if (!t || !t.tagName) return false;
    if (t.tagName === 'TEXTAREA') return true;
    if (t.tagName === 'INPUT') return !['checkbox', 'radio', 'button'].includes(t.type);
    return false;
  };

  function canBoss() { return !!S.boss.job || (S.my && arr(S.my.jobs).some((j) => j.canManage)); }
  function canAdmin() { return !!S.admin.meta || (S.my && S.my.isAdmin); }
  function visibleTabs() {
    const t = [{ id: 'jobs', label: 'Meine Berufe' }, { id: 'signoff', label: 'Gegenzeichnung' }];
    if (canBoss()) t.push({ id: 'boss', label: 'Leitung' });
    if (canAdmin()) t.push({ id: 'admin', label: 'Verwaltung' });
    return t;
  }

  function renderTabs() {
    const nav = $('tabs');
    const tabs = visibleTabs();
    nav.replaceChildren(...tabs.map((t, i) => h('button', {
      class: 'rm-tab' + (S.view === t.id ? ' active' : ''), role: 'tab', 'aria-selected': S.view === t.id ? 'true' : 'false', type: 'button',
      text: `${i + 1} · ${t.label}` + (t.id === 'signoff' && S.signoffs.length ? ` (${S.signoffs.length})` : ''),
      onclick: () => switchView(t.id),
      onkeydown: (e) => {
        if (e.key === 'ArrowRight' || e.key === 'ArrowLeft') {
          e.preventDefault();
          const n = tabs[(i + (e.key === 'ArrowRight' ? 1 : tabs.length - 1)) % tabs.length];
          switchView(n.id).then(() => { const b = nav.querySelector('.rm-tab.active'); if (b) b.focus(); });
        }
      },
    })));
  }

  function render() {
    renderTabs();
    const c = $('content');
    const scroll = c.scrollTop;
    let node;
    if (S.view === 'jobs') node = viewJobs();
    else if (S.view === 'signoff') node = viewSignoff();
    else if (S.view === 'boss') node = viewBoss();
    else node = viewAdmin();
    c.replaceChildren(node);
    c.scrollTop = scroll;
  }

  function loading() { $('content').replaceChildren(h('div', { class: 'empty rm-parchment', text: 'Einen Moment …' })); }

  async function switchView(id) {
    if (S.view === 'admin' && id !== 'admin' && S.admin.dirty) {
      if (!await confirmDlg('Ungespeicherte Änderungen', 'Der Job-Entwurf hat ungespeicherte Änderungen. Trotzdem wechseln?', 'Verwerfen', true)) return;
      S.admin.dirty = false;
    }
    S.view = id;
    loading();
    renderTabs();
    if (id === 'jobs') await refreshJobs();
    else if (id === 'signoff') await refreshSignoffs();
    else if (id === 'boss') {
      if (!S.boss.job && S.my) { const j = arr(S.my.jobs).find((x) => x.canManage); if (j) S.boss.job = j.name; }
      await refreshBoss();
    } else if (id === 'admin' && !S.admin.meta) await refreshAdminMeta();
    render();
  }

  function openApp(payload) {
    payload = payload || {};
    S.open = true;
    S.state = payload.state || S.state;
    S.commands = payload.commands || S.commands;
    S.view = payload.view || 'jobs';
    const d = payload.data;
    if (S.view === 'jobs' || S.view === 'signoff') { S.my = d; setSignoffs(d && d.signoffs); }
    else if (S.view === 'boss') { S.boss.data = d; S.boss.job = d && d.job ? d.job.key : S.boss.job; S.boss.sub = null; }
    else if (S.view === 'admin') { S.admin.meta = d; }
    $('app').classList.remove('rm-hidden');
    render();
    const active = $('tabs').querySelector('.rm-tab.active');
    if (active) active.focus();
    if (!S.my) call('myJobs').then((r) => { if (r.ok) { S.my = r.data; setSignoffs(r.data.signoffs); renderTabs(); } });
  }

  async function closeApp() {
    if (!S.open) return;
    if (S.view === 'admin' && S.admin.dirty) {
      if (!await confirmDlg('Ungespeicherte Änderungen', 'Fenster schließen und Änderungen verwerfen?', 'Schließen', true)) return;
      S.admin.dirty = false;
    }
    hideApp();
    post('rm:close', {});
  }
  function hideApp() {
    S.open = false;
    $('app').classList.add('rm-hidden');
    if (S.modalOpen) closeModal(null);
  }

  // ---------------------------------------------------------------------------
  // Ansicht: Meine Berufe
  // ---------------------------------------------------------------------------
  async function refreshJobs() {
    const r = await call('myJobs');
    if (r.ok) { S.my = r.data; setSignoffs(r.data.signoffs); } else setStatus(reason(r.data), 'error');
  }

  async function setDuty(jobKey, state) {
    const r = await act(call('setDuty', jobKey, state), state === 'off' ? 'Dienst beendet.' : (state === 'undercover' ? 'Undercover-Dienst begonnen.' : 'Dienst begonnen.'));
    if (r.ok) { S.my = r.data; render(); }
  }

  function viewJobs() {
    const d = S.my;
    if (!d) return h('div', { class: 'empty rm-parchment', text: 'Einen Moment …' });
    const jobs = arr(d.jobs);
    const wrap = h('div', { class: 'col' });
    wrap.append(h('div', { class: 'row between' }, h('h2', { class: 'rm-title', text: d.name || 'Unbekannt', style: 'margin:0' }),
      btn('Aktualisieren', () => switchView('jobs'), 'ghost')));
    if (!jobs.length) {
      wrap.append(h('div', { class: 'empty rm-parchment', text: 'Du gehst derzeit keinem Beruf nach. Ein Vorgesetzter kann dir ein Angebot machen.' }));
    }
    const cards = h('div', { class: 'cards' });
    for (const j of jobs) cards.append(jobCard(j));
    wrap.append(cards);
    const dels = arr(d.delegations);
    if (dels.length) {
      wrap.append(h('div', { class: 'card rm-parchment' }, h('h3', { text: 'Übertragene Rechte' }),
        h('table', { class: 'rm-table' }, h('tr', {}, h('th', { text: 'Recht' }), h('th', { text: 'Beruf' }), h('th', { text: 'Läuft ab in' })),
          dels.map((x) => h('tr', {}, h('td', { text: x.label || x.capability }), h('td', { text: x.job }), h('td', { text: fmtMin(x.expiresIn) }))))));
    }
    return wrap;
  }

  function jobCard(j) {
    const badges = [];
    if (j.dutyState === 'on') badges.push(badge('Im Dienst', 'ok'));
    else if (j.dutyState === 'undercover') badges.push(badge('Undercover', 'warn'));
    else badges.push(badge('Außer Dienst'));
    if (j.isPrimary) badges.push(badge('Hauptberuf'));
    if (j.isBoss) badges.push(badge('Leitung'));
    if (j.probation) badges.push(badge('Probezeit', 'warn'));
    if (j.status === 'notice') badges.push(badge('Kündigungsfrist', 'err'));
    if (j.status === 'suspended') badges.push(badge('Suspendiert', 'err'));
    if (Number(j.escalation) > 0) badges.push(badge('Eskalation ' + j.escalation, 'err'));

    const actions = h('div', { class: 'row' });
    if (j.dutyState === 'off') {
      actions.append(btn('Dienst antreten', () => setDuty(j.name, 'on'), '', { disabled: j.status === 'suspended' }));
      if (j.undercoverAvailable) actions.append(btn('Undercover', () => setDuty(j.name, 'undercover'), 'ghost'));
    } else {
      actions.append(btn('Dienst beenden', () => setDuty(j.name, 'off')));
    }
    if (!j.isPrimary) {
      actions.append(btn('Als Hauptberuf', async () => {
        const r = await act(call('setPrimary', j.name), 'Hauptberuf gesetzt.');
        if (r.ok) { S.my = r.data; render(); }
      }, 'ghost'));
    }
    if (j.canManage) actions.append(btn('Leitung', () => { S.boss.job = j.name; S.boss.sub = null; switchView('boss'); }, 'ghost'));
    if (j.status !== 'notice') {
      actions.append(btn('Kündigen', async () => {
        const ok = await confirmDlg('Kündigung', `Möchtest du bei „${j.label}“ kündigen? In der Probezeit oder ohne Kündigungsfrist endet die Anstellung sofort, sonst beginnt die Frist.`, 'Kündigen', true);
        if (!ok) return;
        const r = await act(call('resign', j.name));
        if (r.ok) {
          setStatus(r.data.mode === 'notice' ? 'Kündigung eingereicht – die Frist läuft.' : 'Anstellung beendet.', 'success');
          S.my = r.data.data;
          render();
        }
      }, 'danger'));
    }

    const caps = arr(j.capabilities);
    return h('div', { class: 'card rm-parchment' },
      h('h3', { text: j.label }),
      h('div', { class: 'sub', text: `${j.gradeLabel} · Rang ${j.grade}` }),
      h('div', { class: 'row' }, badges),
      h('p', { class: 'small' },
        `Lohn: ${money(j.salary)} pro Stunde im Dienst`,
        j.noticeUntil ? ` · Frist endet: ${fmtDate(j.noticeUntil)}` : '',
        j.probationUntil && j.probation ? ` · Probezeit bis: ${fmtDate(j.probationUntil)}` : ''),
      j.description ? h('p', { class: 'small muted', text: j.description }) : null,
      actions,
      caps.length ? h('details', {}, h('summary', { text: `Befugnisse (${caps.length})` }), h('ul', { class: 'caplist' }, caps.map((c) => h('li', { text: c.label, title: c.key })))) : null);
  }

  // ---------------------------------------------------------------------------
  // Ansicht: Gegenzeichnung
  // ---------------------------------------------------------------------------
  function setSignoffs(list) {
    const now = Date.now();
    S.signoffs = arr(list).map((s) => Object.assign({}, s, { _at: now }));
  }
  async function refreshSignoffs() {
    const r = await call('signoffList');
    if (r.ok) setSignoffs(r.data); else setStatus(reason(r.data), 'error');
  }
  const remaining = (s) => Math.max(0, (Number(s.expiresIn) || 0) - (Date.now() - s._at) / 1000);

  async function decide(s, approve) {
    let why = '';
    if (!approve) {
      why = await promptDlg('Veto einlegen', 'Begründung (wird protokolliert)', '', { maxlength: 200 });
      if (why === null) return;
    }
    const r = await act(call('signoffDecide', s.id, approve, why), approve ? 'Gegengezeichnet.' : 'Veto eingelegt.');
    if (r.ok) { setSignoffs(r.data); render(); }
  }

  function viewSignoff() {
    const list = S.signoffs;
    const wrap = h('div', { class: 'col' }, h('div', { class: 'row between' },
      h('h2', { class: 'rm-title', text: 'Offene Gegenzeichnungen', style: 'margin:0' }), btn('Aktualisieren', () => switchView('signoff'), 'ghost')));
    if (!list.length) {
      wrap.append(h('div', { class: 'empty rm-parchment', text: 'Keine offenen Anfragen, die du gegenzeichnen darfst.' }));
      return wrap;
    }
    wrap.append(h('div', { class: 'cards' }, list.map((s) => h('div', { class: 'card rm-parchment' },
      h('h3', { text: s.summary || s.capabilityLabel }),
      h('div', { class: 'sub', text: `${s.jobLabel} · ${s.capabilityLabel}` }),
      h('p', { class: 'small' }, `Angefragt von: ${s.requester}`, h('br'), `Freigaben: ${s.approvals} / ${s.required}`, h('br'),
        'Verfällt in: ', h('span', { 'data-expires': s.id, text: fmtMin(remaining(s)) })),
      h('div', { class: 'row' }, btn('Gegenzeichnen', () => decide(s, true)), btn('Veto', () => decide(s, false), 'danger'))))));
    return wrap;
  }

  setInterval(() => {
    if (!S.open || S.view !== 'signoff') return;
    for (const s of S.signoffs) {
      const el = document.querySelector(`[data-expires="${s.id}"]`);
      if (el) el.textContent = fmtMin(remaining(s));
    }
  }, 5000);

  // ---------------------------------------------------------------------------
  // Ansicht: Leitung
  // ---------------------------------------------------------------------------
  async function refreshBoss() {
    if (!S.boss.job) return;
    const r = await call('bossData', S.boss.job);
    if (r.ok) S.boss.data = r.data; else { S.boss.data = null; setStatus(reason(r.data), 'error'); }
  }
  async function bossDo(promise, okMsg) {
    const r = await act(promise, okMsg);
    if (r.ok) { await refreshBoss(); render(); }
    return r;
  }
  async function withSignoff(r, action, value) {
    if (r.ok || r.data !== 'signoff_required') return;
    const ok = await confirmDlg('Gegenzeichnung nötig', 'Diese Aktion braucht eine Zwei-Personen-Freigabe. Jetzt eine Gegenzeichnung anfragen? Nach der Freigabe wird sie automatisch ausgeführt.', 'Anfragen');
    if (ok) await act(call('requestSignoff', action, S.boss.job, value), 'Gegenzeichnung angefragt.');
  }

  function viewBoss() {
    const d = S.boss.data;
    const wrap = h('div', { class: 'col' });
    const manageable = S.my ? arr(S.my.jobs).filter((j) => j.canManage) : [];
    if (S.boss.job && !manageable.find((j) => j.name === S.boss.job)) manageable.push({ name: S.boss.job, label: d && d.job ? d.job.label : S.boss.job });
    wrap.append(h('div', { class: 'row between' },
      h('div', { class: 'row' }, h('h2', { class: 'rm-title', text: 'Leitung', style: 'margin:0' }),
        manageable.length > 1 ? sel(manageable.map((j) => ({ value: j.name, label: j.label })), S.boss.job, async (v) => {
          S.boss.job = v; S.boss.sub = null; loading(); await refreshBoss(); render();
        }) : null),
      btn('Aktualisieren', async () => { await refreshBoss(); render(); }, 'ghost')));
    if (!d) { wrap.append(h('div', { class: 'empty rm-parchment', text: 'Keine Leitungsdaten verfügbar.' })); return wrap; }

    const p = obj(d.perms);
    const subs = [];
    if (d.members) subs.push(['members', 'Personal']);
    if (p['job.hire']) subs.push(['hire', 'Einstellen']);
    if (p['job.funds_view'] || p['job.funds_deposit'] || p['job.funds_withdraw']) subs.push(['funds', 'Kasse']);
    if (p['job.set_escalation']) subs.push(['escalation', 'Eskalation']);
    if (arr(d.delegable).length || arr(d.delegations).length) subs.push(['delegation', 'Delegation']);
    if (p['job.manage_contracts']) subs.push(['contracts', 'Verträge']);
    if (p['job.audit_view']) subs.push(['audit', 'Audit']);
    if (!subs.length) { wrap.append(h('div', { class: 'empty rm-parchment', text: 'Keine Leitungsrechte in diesem Beruf.' })); return wrap; }
    if (!S.boss.sub || !subs.find((s) => s[0] === S.boss.sub)) S.boss.sub = subs[0][0];
    wrap.append(h('div', { class: 'subnav' }, subs.map(([id, label]) => h('button', {
      type: 'button', class: S.boss.sub === id ? 'active' : '', text: label, onclick: () => { S.boss.sub = id; render(); },
    }))));
    if (d.viaDepartment) wrap.append(h('p', { class: 'small muted', text: 'Zugriff über die Abteilungsleitung.' }));
    const panel = h('div', { class: 'card rm-parchment' });
    const fn = { members: bossMembers, hire: bossHire, funds: bossFunds, escalation: bossEscalation, delegation: bossDelegation, contracts: bossContracts, audit: bossAudit }[S.boss.sub];
    panel.append(fn(d, p));
    wrap.append(panel);
    return wrap;
  }

  function bossMembers(d, p) {
    const job = d.job;
    const grades = arr(job.grades);
    const members = arr(d.members);
    const week = obj(d.dutyWeek);
    const quota = obj(d.quota).minutesPerWeek || 0;
    const mentorMin = obj(job.mentor).minGrade || 0;
    const byCid = {};
    members.forEach((m) => { byCid[m.cid] = m; });
    const rows = members.map((m) => {
      const actions = h('div', { class: 'row' });
      if (m.status === 'notice' && (p['job.hire'] || p['job.fire'])) {
        actions.append(btn('Wiedereinstellen', () => bossDo(call('bossReinstate', job.key, m.cid), 'Wiedereingestellt.'), 'ghost'));
      } else if (p['job.fire'] || p['job.fire_immediate']) {
        actions.append(btn('Entlassen', async () => {
          let immediate = false;
          const body = h('div', { class: 'col' }, h('p', { text: `${m.name} entlassen? Ohne „fristlos“ beginnt die Kündigungsfrist (${job.noticeDays} Tage).` }),
            p['job.fire_immediate'] ? chk('Fristlos entlassen', false, (v) => { immediate = v; }) : null);
          const ok = await modal('Entlassung', body, [{ label: 'Abbrechen', value: false, cls: 'rm-btn ghost dark' }, { label: 'Entlassen', value: true, cls: 'rm-btn danger', primary: true }]);
          if (ok) bossDo(call('bossFire', job.key, m.cid, immediate), 'Entlassung ausgesprochen.');
        }, 'danger'));
      }
      const gradeCell = p['job.promote']
        ? sel(grades.map((g) => ({ value: g.grade, label: `${g.grade} · ${g.label}` })), m.grade, (v) => bossDo(call('bossSetGrade', job.key, m.cid, Number(v)), 'Rang geändert.'))
        : `${m.grade} · ${(grades.find((g) => g.grade === m.grade) || {}).label || ''}`;
      const mentorCell = (p['job.set_mentor'] && m.probation)
        ? sel([{ value: '', label: '– keiner –' }].concat(members.filter((o) => o.cid !== m.cid && o.grade >= mentorMin).map((o) => ({ value: o.cid, label: o.name }))),
          m.mentorCid || '', (v) => bossDo(call('bossSetMentor', job.key, m.cid, v), 'Mentor gesetzt.'))
        : (m.mentorCid ? (byCid[m.mentorCid] ? byCid[m.mentorCid].name : m.mentorCid) : '–');
      const status = [m.status === 'active' ? badge('aktiv', 'ok') : badge(m.status === 'notice' ? 'Frist' : 'suspendiert', 'err')];
      if (m.probation) status.push(badge('Probe', 'warn'));
      const mins = Number(week[m.cid] || 0);
      return h('tr', {},
        h('td', { text: m.name }), h('td', {}, gradeCell), h('td', {}, status),
        h('td', {}, m.online ? badge(m.onDuty ? 'Im Dienst' : 'Online', m.onDuty ? 'ok' : '') : 'offline'),
        h('td', { text: quota ? `${mins} / ${quota}` : String(mins), class: quota && mins < quota ? 'dirty-flag' : '' }),
        h('td', {}, mentorCell), h('td', {}, actions));
    });
    return h('div', { class: 'col' },
      h('div', { class: 'row between' }, h('h3', { text: `${job.label} – ${members.length}${job.maxMembers ? ' / ' + job.maxMembers : ''} Mitglieder` }),
        quota ? h('span', { class: 'small', text: `Wochenquote: ${quota} Min.` }) : null),
      h('table', { class: 'rm-table' },
        h('tr', {}, ['Name', 'Rang', 'Status', 'Anwesenheit', 'Dienst (Woche, Min.)', 'Mentor', ''].map((t) => h('th', { text: t }))), rows));
  }

  function bossHire(d) {
    const job = d.job;
    const grades = arr(job.grades).filter((g) => d.viaDepartment || g.grade < (d.myGrade || 0));
    const list = S.boss.nearby;
    const choice = {};
    return h('div', { class: 'col' },
      h('h3', { text: 'Personal einstellen' }),
      h('p', { class: 'small', text: `Die Person muss neben dir stehen und das Angebot selbst annehmen. Probezeit: ${job.probationDays} Tage, Kündigungsfrist: ${job.noticeDays} Tage.` }),
      h('div', { class: 'row' }, btn('Personen in der Nähe suchen', async () => {
        const r = await post('nearbyPlayers', { radius: 5 });
        S.boss.nearby = r.ok ? arr(r.data) : [];
        if (!S.boss.nearby.length) setStatus('Niemand in der Nähe.', 'error');
        render();
      })),
      list.length ? h('table', { class: 'rm-table' }, h('tr', {}, ['Person', 'Abstand', 'Rang', ''].map((t) => h('th', { text: t }))),
        list.map((pl) => {
          choice[pl.id] = grades.length ? grades[0].grade : 0;
          return h('tr', {}, h('td', { text: `${pl.name} (#${pl.id})` }), h('td', { text: `${pl.dist} m` }),
            h('td', {}, sel(grades.map((g) => ({ value: g.grade, label: `${g.grade} · ${g.label}` })), choice[pl.id], (v) => { choice[pl.id] = Number(v); })),
            h('td', {}, btn('Angebot senden', async (e) => {
              e.target.disabled = true;
              setStatus(`Angebot an ${pl.name} gesendet – warte auf Antwort …`);
              const r = await act(callT(75000, 'bossHire', job.key, pl.id, choice[pl.id]), `${pl.name} wurde eingestellt.`);
              e.target.disabled = false;
              if (r.ok) { S.boss.nearby = []; await refreshBoss(); render(); }
            })));
        })) : h('p', { class: 'muted small', text: 'Noch keine Suche durchgeführt.' }));
  }

  function bossFunds(d, p) {
    let dep = null;
    let wd = null;
    return h('div', { class: 'col' },
      h('h3', { text: 'Berufskasse' }),
      d.funds !== undefined ? h('div', { class: 'rm-title dark', style: 'font-size:30px', text: money(d.funds) }) : h('p', { class: 'muted', text: 'Kassenstand nicht einsehbar.' }),
      p['job.funds_deposit'] ? h('div', { class: 'row' }, field('Einzahlen ($)', moneyInp(null, (v) => { dep = v; })),
        btn('Einzahlen', () => { if (!dep) return setStatus('Betrag eingeben.', 'error'); bossDo(call('bossFunds', d.job.key, 'deposit', dep), 'Eingezahlt.'); })) : null,
      p['job.funds_withdraw'] ? h('div', { class: 'row' }, field('Entnehmen ($)', moneyInp(null, (v) => { wd = v; })),
        btn('Entnehmen', async () => {
          if (!wd) return setStatus('Betrag eingeben.', 'error');
          const r = await bossDo(call('bossFunds', d.job.key, 'withdraw', wd), 'Entnommen.');
          await withSignoff(r, 'funds_withdraw', wd);
        })) : null,
      h('p', { class: 'small muted', text: 'Entnahmen können je nach Rang eine Gegenzeichnung erfordern und sind auf Höchstbeträge begrenzt.' }));
  }

  function bossEscalation(d) {
    // Stufe 0 ist immer der Normalbetrieb; ein definierter Eintrag fuer 0 liefert nur Bezeichnung und Grundausruestung
    const all = arr(d.job.escalationLevels);
    const base = all.find((lv) => Number(lv.level) === 0);
    const levels = all.filter((lv) => Number(lv.level) > 0);
    const cur = Number(d.escalation) || 0;
    const set = async (lv) => {
      const r = await bossDo(call('setEscalation', d.job.key, lv), `Eskalationsstufe ${lv} gesetzt.`);
      await withSignoff(r, 'escalation', lv);
    };
    return h('div', { class: 'col' },
      h('h3', { text: `Eskalation – aktuell Stufe ${cur}` }),
      h('table', { class: 'rm-table' }, h('tr', {}, ['Stufe', 'Bezeichnung', 'Ausrüstung', ''].map((t) => h('th', { text: t }))),
        h('tr', {}, h('td', { text: '0' }), h('td', { text: base ? base.label : 'Normalbetrieb' }),
          h('td', { class: 'small', text: base ? (arr(base.equipment).join(', ') || '–') : '–' }),
          h('td', {}, cur === 0 ? badge('aktiv', 'ok') : btn('Setzen', () => set(0), 'ghost'))),
        levels.map((lv) => h('tr', {}, h('td', { text: String(lv.level) }), h('td', { text: lv.label }), h('td', { class: 'small', text: arr(lv.equipment).join(', ') || '–' }),
          h('td', {}, cur === lv.level ? badge('aktiv', 'err') : btn('Setzen', () => set(lv.level)))))),
      h('p', { class: 'small muted', text: 'Höhere Stufen schalten zusätzliche Ausrüstung frei und verfallen automatisch nach der eingestellten Zeit.' }));
  }

  function bossDelegation(d) {
    const delegable = arr(d.delegable);
    const form = { target: null, cap: delegable[0] ? delegable[0].key : '', minutes: 30 };
    const nearby = S.boss.delegateNearby;
    if (nearby.length) form.target = nearby[0].id;
    return h('div', { class: 'col' },
      h('h3', { text: 'Rechte zeitweise übertragen' }),
      arr(d.delegations).length ? h('table', { class: 'rm-table' }, h('tr', {}, ['Recht', 'An', 'Läuft ab in', ''].map((t) => h('th', { text: t }))),
        arr(d.delegations).map((x) => h('tr', {}, h('td', { text: x.capability }), h('td', { class: 'mono', text: x.toCid }), h('td', { text: fmtMin(x.expiresIn) }),
          h('td', {}, btn('Entziehen', () => bossDo(call('revokeDelegation', x.id), 'Delegation entzogen.'), 'danger'))))) : h('p', { class: 'muted small', text: 'Keine aktiven Delegationen.' }),
      h('div', { class: 'sep' }),
      delegable.length ? h('div', { class: 'col' },
        h('div', { class: 'row' }, btn('Personen in der Nähe suchen', async () => {
          const r = await post('nearbyPlayers', { radius: 10 });
          S.boss.delegateNearby = r.ok ? arr(r.data) : [];
          if (!S.boss.delegateNearby.length) setStatus('Niemand in der Nähe.', 'error');
          render();
        }, 'ghost')),
        nearby.length ? h('div', { class: 'row' },
          field('Person', sel(nearby.map((n) => ({ value: n.id, label: `${n.name} (#${n.id}, ${n.dist} m)` })), form.target, (v) => { form.target = Number(v); })),
          field('Recht', sel(delegable.map((c) => ({ value: c.key, label: c.label })), form.cap, (v) => { form.cap = v; })),
          field('Minuten', num(form.minutes, (v) => { form.minutes = v; }, { min: 5, max: 240, class: 'rm-input short' })),
          btn('Übertragen', () => bossDo(call('delegate', d.job.key, form.target, form.cap, form.minutes), 'Recht übertragen.'))) : null,
        h('p', { class: 'small muted', text: 'Übertragene Rechte gelten nur im Dienst, können nicht weitergegeben werden und erlöschen automatisch.' }))
        : h('p', { class: 'muted small', text: 'Dein Rang hat keine delegierbaren Rechte.' }));
  }

  function bossContracts(d) {
    const f = { supplierJob: '', title: '', item: '', quantity: 10, reward: 0, penalty: 0, days: 7 };
    const jobs = arr(d.jobsList).sort((a, b) => String(a.label).localeCompare(String(b.label)));
    if (jobs[0]) f.supplierJob = jobs[0].key;
    const contracts = arr(d.contracts);
    return h('div', { class: 'col' },
      h('h3', { text: 'Lieferverträge' }),
      contracts.length ? h('table', { class: 'rm-table' }, h('tr', {}, ['Titel', 'Lieferant → Auftraggeber', 'Ware', 'Lohn / Strafe', 'Fällig', ''].map((t) => h('th', { text: t }))),
        contracts.map((c) => h('tr', {}, h('td', { text: c.title }), h('td', { text: `${c.job_key} → ${c.client_job}` }),
          h('td', { text: `${c.item}: ${c.delivered || 0} / ${c.quantity}` }), h('td', { text: `${money(c.reward)} / ${money(c.penalty)}` }), h('td', { text: fmtDate(c.due) }),
          h('td', {}, c.client_job === d.job.key ? btn('Stornieren', async () => {
            if (await confirmDlg('Vertrag stornieren', `„${c.title}“ stornieren? Die hinterlegte Belohnung geht an die Kasse zurück.`, 'Stornieren', true)) bossDo(call('contractCancel', c.id), 'Vertrag storniert.');
          }, 'danger') : null)))) : h('p', { class: 'muted small', text: 'Keine offenen Verträge.' }),
      h('div', { class: 'sep' }),
      h('h3', { text: 'Neuen Vertrag ausschreiben' }),
      h('div', { class: 'grid3' },
        field('Lieferant (Beruf)', sel(jobs.map((j) => ({ value: j.key, label: j.label })), f.supplierJob, (v) => { f.supplierJob = v; })),
        field('Titel', inp('', (v) => { f.title = v; }, { maxlength: 120 })),
        field('Ware (Item-Schlüssel)', inp('', (v) => { f.item = v.trim().toLowerCase(); }, { maxlength: 64, placeholder: 'z.B. iron_bar' })),
        field('Menge', num(f.quantity, (v) => { f.quantity = v; }, { min: 1 })),
        field('Belohnung ($, wird hinterlegt)', moneyInp(0, (v) => { f.reward = v || 0; })),
        field('Vertragsstrafe ($)', moneyInp(0, (v) => { f.penalty = v || 0; })),
        field('Frist (Tage)', num(f.days, (v) => { f.days = v; }, { min: 1, max: 60 }))),
      h('div', { class: 'row end' }, btn('Ausschreiben', () => bossDo(call('contractCreate', d.job.key, f), 'Vertrag ausgeschrieben.'))));
  }

  function bossAudit(d) {
    const flags = arr(d.flags);
    return h('div', { class: 'col' }, h('h3', { text: 'Audit-Flags' }),
      flags.length ? h('table', { class: 'rm-table' }, h('tr', {}, ['Zeit', 'Person', 'Flag', 'Details', 'Schwere', ''].map((t) => h('th', { text: t }))),
        flags.map((f) => h('tr', {}, h('td', { text: fmtDate(f.ts) }), h('td', { class: 'mono', text: f.cid }), h('td', { text: f.flag }),
          h('td', { class: 'small mono', text: typeof f.details === 'string' ? f.details : JSON.stringify(f.details || '') }),
          h('td', {}, badge(String(f.severity), Number(f.severity) >= 2 ? 'err' : 'warn')),
          h('td', {}, btn('Erledigt', () => bossDo(call('resolveFlag', f.id), 'Flag aufgelöst.'), 'ghost'))))) : h('p', { class: 'muted', text: 'Keine offenen Flags.' }));
  }

  // ---------------------------------------------------------------------------
  // Ansicht: Verwaltung (Admin)
  // ---------------------------------------------------------------------------
  const A = S.admin;
  async function refreshAdminMeta() {
    const r = await call('adminList');
    if (r.ok) A.meta = r.data; else setStatus(reason(r.data), 'error');
  }
  const jobOptions = (withNone, noneLabel) => {
    const list = arr(A.meta && A.meta.jobs).map((j) => ({ value: j.key, label: `${j.label} (${j.key})` }));
    return withNone ? [{ value: '', label: noneLabel || '– keiner –' }].concat(list) : list;
  };
  const zoneOptions = () => arr(A.meta.zones).map((z) => ({ value: z.key, label: z.label || z.key }))
    .concat(arr(A.meta.regions).map((r) => ({ value: r.key, label: `Region: ${r.label}` })));

  function defaultSettings() {
    return {
      inheritCaps: true, jurisdiction: [], dutyZones: [], dutyWeather: { forbid: [] },
      undercover: { enabled: false, minGrade: 0, coverLabel: 'Zivilist', zones: [] },
      escalation: { decayMinutes: 60, levels: [] }, immunity: [], salaryMix: [], probationSalaryFactor: 1,
      dutyQuota: { minutesPerWeek: 0, penalty: 'flag' }, mentor: { required: false, minGrade: 1, radius: 50 }, careerPath: [], multiDuty: false,
    };
  }
  function normDef(def) {
    const d = clone(def);
    const base = defaultSettings();
    const s = Object.assign(base, obj(d.settings));
    s.jurisdiction = arr(s.jurisdiction); s.dutyZones = arr(s.dutyZones); s.immunity = arr(s.immunity);
    s.salaryMix = arr(s.salaryMix); s.careerPath = arr(s.careerPath);
    s.dutyWeather = Object.assign({ forbid: [] }, obj(s.dutyWeather)); s.dutyWeather.forbid = arr(s.dutyWeather.forbid);
    s.undercover = Object.assign(defaultSettings().undercover, obj(s.undercover)); s.undercover.zones = arr(s.undercover.zones);
    s.escalation = Object.assign({ decayMinutes: 60, levels: [] }, obj(s.escalation));
    s.escalation.levels = arr(s.escalation.levels).map((l) => Object.assign({}, l, { equipment: arr(l.equipment) }));
    s.dutyQuota = Object.assign(defaultSettings().dutyQuota, obj(s.dutyQuota));
    s.mentor = Object.assign(defaultSettings().mentor, obj(s.mentor));
    d.settings = s;
    d.grades = arr(d.grades).map((g) => {
      const caps = {};
      for (const [k, v] of Object.entries(obj(g.caps))) caps[k] = normParams(v);
      return Object.assign({}, g, { caps });
    }).sort((a, b) => a.grade - b.grade);
    d.pools = arr(d.pools);
    if (d.department === undefined) d.department = null;
    return d;
  }
  function normParams(p) {
    const out = {};
    for (const [k, v] of Object.entries(obj(p))) {
      if (k === 'zones' || k === 'forbid') out[k] = arr(v);
      else if (k === 'weather') { const w = Object.assign({}, obj(v)); w.forbid = arr(w.forbid); out[k] = w; }
      else out[k] = (Array.isArray(v) && v.length === 0) ? {} : v;
    }
    return out;
  }
  function newDraft(key) {
    return {
      key, label: key, faction: 'civil', department: null, description: '', whitelisted: true, maxMembers: 0, probationDays: 0, noticeDays: 0,
      defaultGrade: 0, active: true, version: 1, pools: [], settings: defaultSettings(),
      grades: [{ grade: 0, label: 'Anwärter', salary: 0, boss: false, caps: {} }],
    };
  }

  function touch() {
    A.dirty = true;
    const f = document.getElementById('dirty-flag');
    if (f) f.textContent = '● ungespeichert';
    scheduleCheck();
  }
  function scheduleCheck() {
    clearTimeout(A.checkTimer);
    A.checkTimer = setTimeout(runCheck, 600);
  }
  async function runCheck() {
    if (!A.draft) return;
    const seq = ++A.checkSeq;
    const r = await call('adminCheck', A.draft);
    if (seq !== A.checkSeq) return;
    if (r.ok) A.conflicts = arr(r.data);
    renderConflicts();
  }
  const hasErrors = () => A.conflicts.some((c) => c.level === 'error');

  async function confirmDiscard() {
    if (!A.dirty) return true;
    const ok = await confirmDlg('Ungespeicherte Änderungen', 'Den aktuellen Entwurf verwerfen?', 'Verwerfen', true);
    if (ok) A.dirty = false;
    return ok;
  }

  async function loadJob(key) {
    const r = await call('adminGetJob', key);
    if (!r.ok) return setStatus(reason(r.data), 'error');
    A.draft = normDef(r.data.def);
    A.isNew = false; A.dirty = false;
    A.versions = arr(r.data.versions);
    A.conflicts = arr(r.data.conflicts);
    A.info = { funds: r.data.funds, memberCount: r.data.memberCount };
    if (!A.draft.grades.find((g) => g.grade === A.grade)) A.grade = A.draft.grades.length ? A.draft.grades[0].grade : 0;
    render();
  }

  async function saveJob() {
    if (!A.draft) return;
    clearTimeout(A.checkTimer);
    await runCheck();
    if (hasErrors()) return setStatus('Speichern blockiert: Bitte zuerst die Fehler beheben.', 'error');
    const comment = (document.getElementById('save-comment') || {}).value || '';
    const r = await call('adminSaveJob', A.draft, comment);
    if (!r.ok) {
      if (r.data === 'conflicts') { A.conflicts = arr(r.extra); renderConflicts(); }
      return setStatus(reason(r.data), 'error');
    }
    A.dirty = false;
    setStatus(`Gespeichert als Version ${r.data.version}.`, 'success');
    await refreshAdminMeta();
    await loadJob(A.draft.key);
  }

  async function deleteJob() {
    const key = A.draft.key;
    const typed = await promptDlg('Beruf löschen', `Alle Mitgliedschaften werden entfernt. Zum Bestätigen „${key}“ eingeben:`, '');
    if (typed === null) return;
    const r = await act(call('adminDeleteJob', key, typed), 'Beruf gelöscht.');
    if (r.ok) { A.draft = null; A.dirty = false; await refreshAdminMeta(); render(); }
  }

  async function newJob() {
    if (!await confirmDiscard()) return;
    const key = await promptDlg('Neuer Beruf', 'Schlüssel (a-z, 0-9, _ und -)', '', { maxlength: 48 });
    if (!key) return;
    const k = key.trim().toLowerCase();
    if (!/^[a-z0-9_-]+$/.test(k) || k === 'unemployed') return setStatus('Ungültiger Schlüssel.', 'error');
    if (arr(A.meta.jobs).find((j) => j.key === k)) return setStatus(reason('job_exists'), 'error');
    A.draft = newDraft(k); A.isNew = true; A.dirty = true; A.versions = []; A.info = {}; A.tab = 'general'; A.grade = 0; A.conflicts = [];
    render();
    scheduleCheck();
  }

  async function fromPreset() {
    if (!await confirmDiscard()) return;
    const presets = arr(A.meta.presets);
    const f = { preset: presets[0] ? presets[0].key : '', key: '', label: '' };
    const body = h('div', { class: 'col' },
      field('Vorlage', sel(presets.map((p) => ({ value: p.key, label: p.label + (p.template ? ' (Grundgerüst)' : '') })), f.preset, (v) => { f.preset = v; })),
      field('Neuer Schlüssel (leer = Schlüssel der Vorlage)', inp('', (v) => { f.key = v.trim().toLowerCase(); }, { maxlength: 48 })),
      field('Bezeichnung (optional)', inp('', (v) => { f.label = v; }, { maxlength: 80 })));
    const ok = await modal('Beruf aus Vorlage', body, [{ label: 'Abbrechen', value: false, cls: 'rm-btn ghost dark' }, { label: 'Anlegen', value: true, cls: 'rm-btn', primary: true }]);
    if (!ok) return;
    const r = await call('adminFromPreset', f.preset, f.key, f.label);
    if (!r.ok) {
      if (r.data === 'conflicts') await modal('Konflikte in der Vorlage', conflictList(r.extra), [{ label: 'OK', value: true, primary: true }]);
      return setStatus(reason(r.data), 'error');
    }
    setStatus('Beruf aus Vorlage angelegt.', 'success');
    await refreshAdminMeta();
    await loadJob(f.key || f.preset);
  }

  function viewAdmin() {
    if (!A.meta) return h('div', { class: 'empty rm-parchment', text: 'Keine Verwaltungsdaten (fehlende Berechtigung?).' });
    const subs = [['jobs', 'Berufe'], ['zones', 'Zonen'], ['departments', 'Abteilungen'], ['matrix', 'Doppeljob-Matrix'], ['activity', 'Aktivitätsregeln'],
      ['members', 'Mitglied setzen'], ['io', 'Import / Export'], ['flags', 'Audit-Flags'], ['check', 'Gesamtprüfung']];
    const nav = h('div', { class: 'subnav' }, subs.map(([id, label]) => h('button', {
      type: 'button', class: A.sub === id ? 'active' : '', text: label,
      onclick: async () => {
        if (A.sub === 'jobs' && id !== 'jobs' && !await confirmDiscard()) return;
        A.sub = id;
        if (id === 'flags') { const r = await call('adminFlags'); A.flags = r.ok ? arr(r.data) : []; }
        if (id === 'check') { const r = await call('adminCheckAll'); A.checkAll = r.ok ? obj(r.data) : {}; }
        render();
      },
    })));
    const fn = { jobs: adminJobs, zones: adminZones, departments: adminDepartments, matrix: adminMatrix, activity: adminActivity, members: adminMembers, io: adminIO, flags: adminFlags, check: adminCheck }[A.sub];
    return h('div', { class: 'col', style: 'height:100%' }, nav, h('div', { class: 'grow', style: 'min-height:0' }, fn()));
  }

  // --- Berufe -------------------------------------------------------------------
  function adminJobs() {
    const side = h('div', { class: 'side rm-parchment' },
      h('div', { class: 'row' }, btn('Neu', newJob), btn('Aus Vorlage', fromPreset, 'ghost dark')),
      h('div', { class: 'sep' }),
      h('ul', { class: 'joblist', role: 'listbox' }, arr(A.meta.jobs).map((j) => h('li', {
        tabindex: '0', role: 'option', class: A.draft && A.draft.key === j.key ? 'active' : '',
        onclick: async () => { if (await confirmDiscard()) loadJob(j.key); },
        onkeydown: async (e) => { if (e.key === 'Enter' && await confirmDiscard()) loadJob(j.key); },
      }, h('span', { text: j.label }), h('span', {}, !j.active ? badge('inaktiv', 'err') : null, badge('v' + j.version))))));
    const main = h('div', { class: 'main rm-parchment', id: 'admin-main' }, A.draft ? editorMain() : h('div', { class: 'empty', text: 'Beruf links auswählen oder neu anlegen.' }));
    const aside = h('div', { class: 'aside rm-parchment', id: 'admin-aside' }, A.draft ? editorAside() : h('div', { class: 'small muted', text: 'Die Live-Prüfung erscheint hier.' }));
    return h('div', { class: 'admin' }, side, main, aside);
  }

  function rerenderMain() {
    const m = document.getElementById('admin-main');
    if (!m) return render();
    const sc = m.scrollTop;
    m.replaceChildren(editorMain());
    m.scrollTop = sc;
  }

  function editorMain() {
    const d = A.draft;
    const tabs = [['general', 'Allgemein'], ['grades', 'Ränge & Rechte'], ['rules', 'Regeln'], ['salary', 'Gehalt'], ['career', 'Karriere'], ['pools', 'Fuhrpark & Tiere'], ['versions', 'Versionen']];
    const head = h('div', { class: 'row between' },
      h('h2', { class: 'rm-caps', style: 'margin:0', text: `${d.label} (${d.key})` }),
      h('div', { class: 'row small' }, A.isNew ? badge('neu', 'warn') : badge('v' + d.version),
        A.info.memberCount !== undefined ? h('span', { text: `${A.info.memberCount} Mitglieder` }) : null,
        A.info.funds !== undefined ? h('span', { text: `Kasse ${money(A.info.funds)}` }) : null,
        h('span', { id: 'dirty-flag', class: 'dirty-flag', text: A.dirty ? '● ungespeichert' : '' })));
    const nav = h('div', { class: 'subnav' }, tabs.map(([id, label]) => h('button', {
      type: 'button', class: A.tab === id ? 'active' : '', text: label, onclick: () => { A.tab = id; rerenderMain(); },
    })));
    const fn = { general: tabGeneral, grades: tabGrades, rules: tabRules, salary: tabSalary, career: tabCareer, pools: tabPools, versions: tabVersions }[A.tab];
    return h('div', { class: 'col' }, head, nav, fn(d));
  }

  function editorAside() {
    return h('div', { class: 'col' },
      h('h3', { class: 'rm-caps', style: 'margin:0', text: 'Live-Prüfung' }),
      h('div', { id: 'conflicts' }, conflictsNode()),
      h('div', { class: 'sep' }),
      field('Änderungsnotiz', h('input', { class: 'rm-input', id: 'save-comment', maxlength: 200, placeholder: 'Was wurde geändert?' })),
      h('div', { class: 'row' }, btn('Speichern', saveJob, '', { id: 'btn-save', disabled: hasErrors() }), btn('Prüfen', runCheck, 'ghost dark')),
      !A.isNew ? h('div', { class: 'row' },
        btn('Export JSON', async () => { const r = await act(call('adminExport', [A.draft.key], 'json')); if (r.ok) showText('Export (JSON)', r.data); }, 'ghost dark'),
        btn('Export YAML', async () => { const r = await act(call('adminExport', [A.draft.key], 'yaml')); if (r.ok) showText('Export (YAML)', r.data); }, 'ghost dark')) : null,
      !A.isNew ? btn('Beruf löschen', deleteJob, 'danger') : btn('Entwurf verwerfen', async () => { if (await confirmDiscard()) { A.draft = null; render(); } }, 'danger'));
  }

  function conflictsNode() {
    const list = A.conflicts;
    const e = list.filter((c) => c.level === 'error').length;
    const w = list.filter((c) => c.level === 'warning').length;
    return h('div', { class: 'col' },
      h('div', { class: 'row' }, badge(`${e} Fehler`, e ? 'err' : 'ok'), badge(`${w} Warnungen`, w ? 'warn' : 'ok')),
      list.length ? conflictList(list) : h('p', { class: 'small', text: 'Keine Konflikte gefunden.' }));
  }
  function renderConflicts() {
    const c = document.getElementById('conflicts');
    if (c) c.replaceChildren(conflictsNode());
    const b = document.getElementById('btn-save');
    if (b) b.disabled = hasErrors();
  }

  function tabGeneral(d) {
    const deps = [{ value: '', label: '– keine –' }].concat(arr(A.meta.departments).map((x) => ({ value: x.key, label: x.label })));
    const factions = Object.entries(obj(A.meta.factions)).map(([k, v]) => ({ value: k, label: v }));
    return h('div', { class: 'col' },
      h('div', { class: 'grid2' },
        field('Schlüssel', A.isNew ? inp(d.key, (v) => { d.key = v.trim().toLowerCase(); touch(); }, { maxlength: 48 }) : h('input', { class: 'rm-input', value: d.key, readonly: true })),
        field('Bezeichnung', inp(d.label, (v) => { d.label = v; touch(); }, { maxlength: 80 })),
        field('Fraktion', sel(factions, d.faction, (v) => { d.faction = v; touch(); })),
        field('Abteilung', sel(deps, d.department || '', (v) => { d.department = v || null; touch(); })),
        field('Max. Mitglieder (0 = unbegrenzt)', num(d.maxMembers, (v) => { d.maxMembers = v || 0; touch(); }, { min: 0, max: 500 })),
        field('Standard-Rang bei Einstellung', sel(d.grades.map((g) => ({ value: g.grade, label: `${g.grade} · ${g.label}` })), d.defaultGrade, (v) => { d.defaultGrade = Number(v); touch(); })),
        field('Probezeit (Tage)', num(d.probationDays, (v) => { d.probationDays = v || 0; touch(); }, { min: 0, max: 90 })),
        field('Kündigungsfrist (Tage)', num(d.noticeDays, (v) => { d.noticeDays = v || 0; touch(); }, { min: 0, max: 60 }))),
      field('Beschreibung', h('textarea', { class: 'rm-input', rows: 3, maxlength: 500, value: d.description || '', oninput: (e) => { d.description = e.target.value; touch(); } })),
      h('div', { class: 'row' },
        chk('Aktiv', d.active, (v) => { d.active = v; touch(); }),
        chk('Nur per Einstellung (Whitelist)', d.whitelisted, (v) => { d.whitelisted = v; touch(); })));
  }

  // --- Raenge & Rechte -------------------------------------------------------------
  function renumber(d) {
    d.grades.forEach((g, i) => { g.grade = i; });
    if (d.defaultGrade > d.grades.length - 1) d.defaultGrade = 0;
  }
  function tabGrades(d) {
    const rows = d.grades.map((g, i) => h('tr', { class: A.grade === g.grade ? 'selected' : '' },
      h('td', { text: String(g.grade) }),
      h('td', {}, inp(g.label, (v) => { g.label = v; touch(); }, { maxlength: 80 })),
      h('td', {}, moneyInp(g.salary, (v) => { g.salary = v || 0; touch(); })),
      h('td', {}, h('input', { type: 'checkbox', checked: g.boss, onchange: (e) => { g.boss = e.target.checked; touch(); } })),
      h('td', {}, btn(`Rechte (${Object.keys(g.caps).length})`, () => { A.grade = g.grade; rerenderMain(); }, A.grade === g.grade ? '' : 'ghost dark')),
      h('td', { class: 'row' },
        btn('↑', () => { if (i > 0) { [d.grades[i - 1], d.grades[i]] = [d.grades[i], d.grades[i - 1]]; renumber(d); A.grade = i - 1; touch(); rerenderMain(); } }, 'ghost dark', { title: 'Nach oben', disabled: i === 0 }),
        btn('↓', () => { if (i < d.grades.length - 1) { [d.grades[i + 1], d.grades[i]] = [d.grades[i], d.grades[i + 1]]; renumber(d); A.grade = i + 1; touch(); rerenderMain(); } }, 'ghost dark', { title: 'Nach unten', disabled: i === d.grades.length - 1 }),
        btn('✕', async () => {
          if (d.grades.length <= 1) return setStatus('Ein Beruf braucht mindestens einen Rang.', 'error');
          if (!await confirmDlg('Rang entfernen', `Rang „${g.label}“ entfernen? Mitglieder mit diesem Rang erzeugen sonst einen Konflikt.`, 'Entfernen', true)) return;
          d.grades.splice(i, 1); renumber(d); A.grade = 0; touch(); rerenderMain();
        }, 'danger', { title: 'Entfernen' }))));
    const g = d.grades.find((x) => x.grade === A.grade) || d.grades[0];
    return h('div', { class: 'col' },
      h('table', { class: 'rm-table grades' },
        h('tr', {}, ['#', 'Bezeichnung', 'Lohn pro Stunde ($)', 'Leitung', 'Rechte', ''].map((t) => h('th', { text: t }))), rows),
      h('div', { class: 'row' }, btn('Rang hinzufügen', () => {
        if (d.grades.length >= 50) return;
        d.grades.push({ grade: d.grades.length, label: `Rang ${d.grades.length}`, salary: 0, boss: false, caps: {} });
        touch(); rerenderMain();
      }, 'ghost dark')),
      g ? capsEditor(d, g) : null);
  }

  function inheritedFor(d, g) {
    const out = {};
    if (!d.settings.inheritCaps) return out;
    for (const lower of d.grades) {
      if (lower.grade >= g.grade) break;
      for (const [cap, params] of Object.entries(lower.caps)) out[cap] = { grade: lower.grade, params };
    }
    return out;
  }

  function capsEditor(d, g) {
    const box = h('div', { class: 'col' });
    const inherited = inheritedFor(d, g);
    const list = h('div', {});
    const draw = () => list.replaceChildren(capGroups(d, g, inherited, draw));
    box.append(h('div', { class: 'sep' }),
      h('div', { class: 'row between' }, h('h3', { class: 'rm-caps', style: 'margin:0', text: `Rechte für Rang ${g.grade} – ${g.label}` }),
        h('input', { class: 'rm-input', placeholder: 'Rechte filtern …', value: A.capFilter, oninput: (e) => { A.capFilter = e.target.value; draw(); } })),
      h('p', { class: 'small muted', text: d.settings.inheritCaps
        ? 'Höhere Ränge erben alle Rechte der niedrigeren. Ein eigener Eintrag auf diesem Rang ersetzt die geerbten Parameter vollständig.'
        : 'Vererbung ist aus: Jeder Rang hat nur die hier gesetzten Rechte.' }),
      list);
    draw();
    return box;
  }

  function capGroups(d, g, inherited, redraw) {
    const caps = obj(A.meta.capabilities);
    const filter = A.capFilter.trim().toLowerCase();
    const groups = {};
    for (const [key, meta] of Object.entries(caps)) {
      if (filter && !key.includes(filter) && !String(meta.label || '').toLowerCase().includes(filter)) continue;
      const cat = meta.category || 'custom';
      (groups[cat] = groups[cat] || []).push([key, meta]);
    }
    const frag = document.createDocumentFragment();
    for (const cat of Object.keys(groups).sort()) {
      const items = groups[cat].sort((a, b) => a[0].localeCompare(b[0]));
      const sec = h('div', { class: 'capcat' }, h('h4', { text: `${CAT_LABEL[cat] || cat} (${items.length})` }));
      for (const [key, meta] of items) {
        const own = Object.prototype.hasOwnProperty.call(g.caps, key);
        const inh = inherited[key];
        const row = h('div', { class: 'caprow' + (own ? ' own' : (inh ? ' inherited' : '')) },
          h('div', { class: 'row' },
            h('input', { type: 'checkbox', checked: own, 'aria-label': meta.label || key, onchange: (e) => {
              if (e.target.checked) g.caps[key] = inh ? clone(inh.params) : {};
              else delete g.caps[key];
              touch(); redraw();
            } }),
            h('span', { text: meta.label || key }),
            badge(RISK_LABEL[meta.risk] || meta.risk || '', 'risk-' + (meta.risk || 'medium')),
            meta.immunity ? badge('Immunität: ' + meta.immunity) : null,
            inh && !own ? badge(`geerbt von Rang ${inh.grade}`) : null,
            inh && own ? badge('überschreibt Vererbung', 'warn') : null,
            h('span', { class: 'key', text: key })));
        if (own) row.append(paramsEditor(key, meta, g.caps[key], d));
        sec.append(row);
      }
      frag.append(sec);
    }
    if (!frag.childNodes.length) frag.append(h('p', { class: 'muted', text: 'Keine Rechte gefunden.' }));
    return frag;
  }

  function paramsEditor(capKey, meta, p, d) {
    const defs = Object.assign({}, obj(meta.params), obj(A.meta.commonParams));
    const box = h('div', { class: 'params' });
    const setOrDel = (k, v) => { if (v === null || v === undefined || v === '' || (Array.isArray(v) && !v.length)) delete p[k]; else p[k] = v; touch(); };
    const order = Object.keys(obj(meta.params)).concat(Object.keys(obj(A.meta.commonParams)).filter((k) => !obj(meta.params)[k]));
    for (const k of order) {
      const def = defs[k];
      if (!def) continue;
      let ctl;
      switch (def.type) {
        case 'bool':
          ctl = chk('', p[k] === true, (v) => setOrDel(k, v ? true : null));
          break;
        case 'int':
        case 'num':
          ctl = num(p[k], (v) => setOrDel(k, v === null || Number.isNaN(v) ? null : (def.type === 'int' ? Math.round(v) : v)),
            { min: def.min, max: def.max, step: def.type === 'int' ? '1' : 'any' });
          break;
        case 'key':
          ctl = k === 'signoff_job'
            ? sel(jobOptions(true, '– derselbe Beruf –'), p[k] || '', (v) => setOrDel(k, v || null))
            : inp(p[k] || '', (v) => setOrDel(k, v.trim().toLowerCase() || null), { maxlength: 64 });
          break;
        case 'zones':
          ctl = chips(zoneOptions(), p[k], (v) => setOrDel(k, v));
          break;
        case 'weather': {
          const w = Object.assign({ forbid: [] }, obj(p[k]));
          const commit = () => {
            const out = {};
            if (arr(w.forbid).length) out.forbid = arr(w.forbid);
            if (typeof w.minTemp === 'number') out.minTemp = w.minTemp;
            if (typeof w.maxTemp === 'number') out.maxTemp = w.maxTemp;
            setOrDel(k, Object.keys(out).length ? out : null);
          };
          ctl = h('div', { class: 'col' },
            chips(WEATHER.map((x) => ({ value: x, label: x })), w.forbid, (v) => { w.forbid = v; commit(); }),
            h('div', { class: 'row' },
              field('Min. °C', num(w.minTemp, (v) => { if (v === null) delete w.minTemp; else w.minTemp = v; commit(); }, { min: -40, max: 60 })),
              field('Max. °C', num(w.maxTemp, (v) => { if (v === null) delete w.maxTemp; else w.maxTemp = v; commit(); }, { min: -40, max: 60 }))));
          break;
        }
        case 'hours': {
          const hr = Object.assign({}, obj(p[k]));
          const commit = () => setOrDel(k, (typeof hr.from === 'number' && typeof hr.to === 'number') ? { from: hr.from, to: hr.to } : null);
          ctl = h('div', { class: 'row' },
            field('Von (Std.)', num(hr.from, (v) => { hr.from = v; commit(); }, { min: 0, max: 23, class: 'rm-input short' })),
            field('Bis (Std.)', num(hr.to, (v) => { hr.to = v; commit(); }, { min: 0, max: 23, class: 'rm-input short' })));
          break;
        }
        case 'quota': {
          const q = Object.assign({ per: 'day' }, obj(p[k]));
          const commit = () => setOrDel(k, typeof q.count === 'number' && q.count > 0 ? { count: Math.round(q.count), per: q.per } : null);
          ctl = h('div', { class: 'row' },
            num(q.count, (v) => { q.count = v; commit(); }, { min: 0, max: 1000, class: 'rm-input short', placeholder: 'Anzahl' }),
            sel([{ value: 'hour', label: 'pro Stunde' }, { value: 'day', label: 'pro Tag' }, { value: 'week', label: 'pro Woche' }], q.per, (v) => { q.per = v; commit(); }));
          break;
        }
        case 'skill': {
          const diffs = arr(A.meta.skillDifficulties);
          ctl = sel([{ value: '', label: '– kein Skill-Check –' }].concat(diffs.map((x) => ({ value: x, label: x }))), obj(p[k]).difficulty || '',
            (v) => setOrDel(k, v ? { difficulty: v } : null));
          break;
        }
        default:
          ctl = inp(typeof p[k] === 'string' ? p[k] : '', (v) => setOrDel(k, v || null));
      }
      box.append(h('div', { class: 'prow' }, h('span', { text: def.label || k, title: k }), ctl));
    }
    return box;
  }

  // --- Regeln ----------------------------------------------------------------------
  function tabRules(d) {
    const s = d.settings;
    const zones = zoneOptions();
    const imm = Object.entries(obj(A.meta.immunity)).map(([k, v]) => ({ value: k, label: v }));
    const levels = s.escalation.levels;
    return h('div', { class: 'col' },
      h('div', { class: 'row' },
        chk('Rechte vererben', s.inheritCaps, (v) => { s.inheritCaps = v; touch(); }),
        chk('Gleichzeitiger Dienst in mehreren Berufen', s.multiDuty, (v) => { s.multiDuty = v; touch(); })),
      h('h4', { class: 'rm-caps', text: 'Zuständigkeitsgebiet (leer = überall)' }), chips(zones, s.jurisdiction, (v) => { s.jurisdiction = v; touch(); }),
      h('h4', { class: 'rm-caps', text: 'Dienstantritt nur in (leer = überall)' }), chips(zones, s.dutyZones, (v) => { s.dutyZones = v; touch(); }),
      h('h4', { class: 'rm-caps', text: 'Kein Dienst bei Wetter' }), chips(WEATHER.map((x) => ({ value: x, label: x })), s.dutyWeather.forbid, (v) => { s.dutyWeather.forbid = v; touch(); }),
      h('div', { class: 'sep' }),
      h('h4', { class: 'rm-caps', text: 'Undercover' }),
      h('div', { class: 'row' },
        chk('Erlaubt', s.undercover.enabled, (v) => { s.undercover.enabled = v; touch(); }),
        field('Ab Rang', num(s.undercover.minGrade, (v) => { s.undercover.minGrade = v || 0; touch(); }, { min: 0, max: 50, class: 'rm-input short' })),
        field('Tarn-Bezeichnung', inp(s.undercover.coverLabel, (v) => { s.undercover.coverLabel = v; touch(); }, { maxlength: 48 }))),
      h('div', { class: 'small', text: 'Nur in Zonen (leer = überall):' }), chips(zones, s.undercover.zones, (v) => { s.undercover.zones = v; touch(); }),
      h('div', { class: 'sep' }),
      h('h4', { class: 'rm-caps', text: 'Immunität der Mitglieder (im Dienst)' }), chips(imm, s.immunity, (v) => { s.immunity = v; touch(); }),
      h('div', { class: 'sep' }),
      h('div', { class: 'grid3' },
        field('Dienstquote (Min./Woche, 0 = aus)', num(s.dutyQuota.minutesPerWeek, (v) => { s.dutyQuota.minutesPerWeek = v || 0; touch(); }, { min: 0, max: 10080 })),
        field('Bei verfehlter Quote', sel([{ value: 'flag', label: 'Audit-Flag' }, { value: 'warn', label: 'Verwarnen' }, { value: 'suspend', label: 'Suspendieren' }],
          s.dutyQuota.penalty, (v) => { s.dutyQuota.penalty = v; touch(); })),
        h('div', {}),
        chk('Mentor in Probezeit Pflicht', s.mentor.required, (v) => { s.mentor.required = v; touch(); }),
        field('Mentor ab Rang', num(s.mentor.minGrade, (v) => { s.mentor.minGrade = v || 0; touch(); }, { min: 0, max: 50 })),
        field('Mentor-Reichweite (m)', num(s.mentor.radius, (v) => { s.mentor.radius = v || 50; touch(); }, { min: 1, max: 1000 }))),
      h('div', { class: 'sep' }),
      h('h4', { class: 'rm-caps', text: 'Eskalationsstufen' }),
      field('Automatischer Verfall nach (Min., 0 = nie)', num(s.escalation.decayMinutes, (v) => { s.escalation.decayMinutes = v || 0; touch(); }, { min: 0, max: 1440 })),
      h('table', { class: 'rm-table' }, h('tr', {}, ['Stufe', 'Bezeichnung', 'Ausrüstung (Item-Schlüssel, Komma-getrennt)', ''].map((t) => h('th', { text: t }))),
        levels.map((lv, i) => h('tr', {},
          h('td', {}, num(lv.level, (v) => { lv.level = v || 1; touch(); }, { min: 1, max: 5, class: 'rm-input short' })),
          h('td', {}, inp(lv.label, (v) => { lv.label = v; touch(); }, { maxlength: 48 })),
          h('td', {}, inp(arr(lv.equipment).join(', '), (v) => { lv.equipment = v.split(',').map((x) => x.trim().toLowerCase()).filter(Boolean); touch(); })),
          h('td', {}, btn('✕', () => { levels.splice(i, 1); touch(); rerenderMain(); }, 'danger'))))),
      h('div', { class: 'row' }, btn('Stufe hinzufügen', () => {
        if (levels.length >= 5) return;
        levels.push({ level: levels.length + 1, label: `Stufe ${levels.length + 1}`, equipment: [] });
        touch(); rerenderMain();
      }, 'ghost dark')));
  }

  // --- Gehalt ----------------------------------------------------------------------
  function tabSalary(d) {
    const s = d.settings;
    const sources = [{ value: 'job_account', label: 'Berufskasse' }, { value: 'mint', label: 'Geld aus dem Nichts (Staatsdruckerei)' }]
      .concat(Object.entries(obj(A.meta.cities)).map(([k, c]) => ({ value: 'treasury:' + k, label: `Stadtkasse ${c.label || k}` })));
    const sum = s.salaryMix.reduce((a, b) => a + (Number(b.share) || 0), 0);
    return h('div', { class: 'col' },
      h('p', { class: 'small', text: 'Der Stundenlohn je Rang wird unter „Ränge & Rechte“ festgelegt. Hier wird bestimmt, aus welchen Quellen er bezahlt wird. Leer = komplett aus der Berufskasse.' }),
      field('Lohnfaktor in der Probezeit (0 – 1)', num(s.probationSalaryFactor, (v) => { s.probationSalaryFactor = v === null ? 1 : v; touch(); }, { min: 0, max: 1, step: '0.05' })),
      h('table', { class: 'rm-table' }, h('tr', {}, ['Quelle', 'Anteil (%)', ''].map((t) => h('th', { text: t }))),
        s.salaryMix.map((m, i) => h('tr', {},
          h('td', {}, sel(sources, m.source, (v) => { m.source = v; touch(); })),
          h('td', {}, num(m.share, (v) => { m.share = Math.round(v || 0); touch(); rerenderMain(); }, { min: 0, max: 100, class: 'rm-input short' })),
          h('td', {}, btn('✕', () => { s.salaryMix.splice(i, 1); touch(); rerenderMain(); }, 'danger'))))),
      h('div', { class: 'row between' },
        btn('Quelle hinzufügen', () => { s.salaryMix.push({ source: 'job_account', share: Math.max(0, 100 - sum) }); touch(); rerenderMain(); }, 'ghost dark'),
        s.salaryMix.length ? badge(`Summe: ${sum} %`, sum === 100 ? 'ok' : 'err') : null));
  }

  // --- Karriere --------------------------------------------------------------------
  function tabCareer(d) {
    const cp = d.settings.careerPath;
    const gopts = d.grades.map((g) => ({ value: g.grade, label: `${g.grade} · ${g.label}` }));
    return h('div', { class: 'col' },
      h('p', { class: 'small', text: 'Voraussetzungen für Beförderungen. Ohne passenden Schritt ist eine Beförderung nur mit „Karrierepfad übergehen“ möglich, sofern Schritte definiert sind.' }),
      h('table', { class: 'rm-table' }, h('tr', {}, ['Von', 'Nach', 'Min. Tage im Rang', 'Min. Dienststunden', 'Lizenz', 'Mentor-OK', ''].map((t) => h('th', { text: t }))),
        cp.map((st, i) => h('tr', {},
          h('td', {}, sel(gopts, st.from, (v) => { st.from = Number(v); touch(); })),
          h('td', {}, sel(gopts, st.to, (v) => { st.to = Number(v); touch(); })),
          h('td', {}, num(st.minDays, (v) => { st.minDays = v || 0; touch(); }, { min: 0, max: 365, class: 'rm-input short' })),
          h('td', {}, num(st.minDutyHours, (v) => { st.minDutyHours = v || 0; touch(); }, { min: 0, max: 2000, class: 'rm-input short' })),
          h('td', {}, inp(st.license || '', (v) => { st.license = v.trim().toLowerCase() || null; touch(); }, { maxlength: 48, placeholder: 'optional' })),
          h('td', {}, h('input', { type: 'checkbox', checked: st.mentorApproval, onchange: (e) => { st.mentorApproval = e.target.checked; touch(); } })),
          h('td', {}, btn('✕', () => { cp.splice(i, 1); touch(); rerenderMain(); }, 'danger'))))),
      btn('Schritt hinzufügen', () => {
        const last = cp.length ? cp[cp.length - 1].to : 0;
        cp.push({ from: last, to: Math.min(last + 1, d.grades.length - 1), minDays: 0, minDutyHours: 0, license: null, mentorApproval: false });
        touch(); rerenderMain();
      }, 'ghost dark'));
  }

  // --- Pools -----------------------------------------------------------------------
  function tabPools(d) {
    const types = [{ value: 'vehicle', label: 'Fahrzeug' }, { value: 'animal', label: 'Tier' }, { value: 'boat', label: 'Boot' }];
    return h('div', { class: 'col' },
      h('p', { class: 'small', text: 'Dienstfahrzeuge, -pferde und -boote, die Module (z.B. Ställe, Dampfschiffe) für diesen Beruf ausgeben dürfen.' }),
      h('table', { class: 'rm-table' }, h('tr', {}, ['Art', 'Modell', 'Bezeichnung', 'Ab Rang', 'Max. gleichzeitig', ''].map((t) => h('th', { text: t }))),
        d.pools.map((p, i) => h('tr', {},
          h('td', {}, sel(types, p.type, (v) => { p.type = v; touch(); })),
          h('td', {}, inp(p.model, (v) => { p.model = v.trim(); touch(); }, { maxlength: 64 })),
          h('td', {}, inp(p.label, (v) => { p.label = v; touch(); }, { maxlength: 80 })),
          h('td', {}, num(p.minGrade, (v) => { p.minGrade = v || 0; touch(); }, { min: 0, max: 50, class: 'rm-input short' })),
          h('td', {}, num(p.maxOut, (v) => { p.maxOut = v || 1; touch(); }, { min: 0, max: 20, class: 'rm-input short' })),
          h('td', {}, btn('✕', () => { d.pools.splice(i, 1); touch(); rerenderMain(); }, 'danger'))))),
      btn('Eintrag hinzufügen', () => { d.pools.push({ type: 'animal', model: 'a_c_horse_morgan_bay', label: 'Dienstpferd', minGrade: 0, maxOut: 1 }); touch(); rerenderMain(); }, 'ghost dark'));
  }

  // --- Versionen -------------------------------------------------------------------
  function tabVersions(d) {
    if (A.isNew) return h('p', { class: 'muted', text: 'Noch nicht gespeichert.' });
    return h('div', { class: 'col' },
      h('table', { class: 'rm-table' }, h('tr', {}, ['Version', 'Von', 'Notiz', 'Datum', ''].map((t) => h('th', { text: t }))),
        A.versions.map((v) => h('tr', {},
          h('td', { text: 'v' + v.version }), h('td', { class: 'mono', text: v.changed_by }), h('td', { text: v.comment || '' }), h('td', { text: fmtDate(v.ts) }),
          h('td', {}, v.version === d.version ? badge('aktuell', 'ok') : btn('Wiederherstellen', async () => {
            if (!await confirmDlg('Rollback', `Version ${v.version} als neue Version wiederherstellen?`, 'Wiederherstellen')) return;
            const r = await call('adminRollback', d.key, v.version);
            if (!r.ok) {
              if (r.data === 'conflicts') await modal('Rollback blockiert', conflictList(r.extra), [{ label: 'OK', value: true, primary: true }]);
              return setStatus(reason(r.data), 'error');
            }
            setStatus(`Wiederhergestellt als Version ${r.data}.`, 'success');
            await refreshAdminMeta(); await loadJob(d.key);
          }, 'ghost dark'))))));
  }

  // --- Zonen -----------------------------------------------------------------------
  function adminZones() {
    const zones = arr(A.meta.zones);
    if (!A.zoneForm) A.zoneForm = { key: '', label: '', type: 'circle', center: { x: 0, y: 0, z: 0 }, radius: 50, points: [], minZ: -500, maxZ: 2000 };
    const f = A.zoneForm;
    const saveZone = async () => {
      const payload = { key: f.key, label: f.label, type: f.type };
      if (f.type === 'circle') { payload.center = f.center; payload.radius = f.radius; } else { payload.points = f.points; payload.minZ = f.minZ; payload.maxZ = f.maxZ; }
      const r = await act(call('adminSaveZone', payload), 'Zone gespeichert.');
      if (r.ok) { A.zoneForm = null; await refreshAdminMeta(); render(); }
    };
    const myPos = async () => { const r = await post('myCoords'); return r.ok ? r.data : null; };
    const formNode = h('div', { class: 'col' },
      h('h3', { class: 'rm-caps', text: f.key && zones.find((z) => z.key === f.key) ? `Zone bearbeiten: ${f.key}` : 'Neue Zone' }),
      h('div', { class: 'grid3' },
        field('Schlüssel', inp(f.key, (v) => { f.key = v.trim().toLowerCase(); }, { maxlength: 48 })),
        field('Bezeichnung', inp(f.label, (v) => { f.label = v; }, { maxlength: 80 })),
        field('Form', sel([{ value: 'circle', label: 'Kreis' }, { value: 'poly', label: 'Polygon' }], f.type, (v) => { f.type = v; render(); }))),
      f.type === 'circle' ? h('div', { class: 'row' },
        field('X', num(f.center.x, (v) => { f.center.x = v || 0; }, { step: 'any' })),
        field('Y', num(f.center.y, (v) => { f.center.y = v || 0; }, { step: 'any' })),
        field('Z', num(f.center.z, (v) => { f.center.z = v || 0; }, { step: 'any' })),
        field('Radius (m)', num(f.radius, (v) => { f.radius = v || 50; }, { min: 1, max: 5000 })),
        btn('Meine Position', async () => { const c = await myPos(); if (c) { f.center = c; render(); } }, 'ghost dark'))
        : h('div', { class: 'col' },
          h('table', { class: 'rm-table' }, h('tr', {}, ['#', 'X', 'Y', ''].map((t) => h('th', { text: t }))),
            f.points.map((pt, i) => h('tr', {}, h('td', { text: String(i + 1) }),
              h('td', {}, num(pt.x, (v) => { pt.x = v || 0; }, { step: 'any' })), h('td', {}, num(pt.y, (v) => { pt.y = v || 0; }, { step: 'any' })),
              h('td', {}, btn('✕', () => { f.points.splice(i, 1); render(); }, 'danger'))))),
          h('div', { class: 'row' },
            btn('Punkt an meiner Position', async () => { const c = await myPos(); if (c) { f.points.push({ x: c.x, y: c.y }); render(); } }, 'ghost dark'),
            field('Min. Z', num(f.minZ, (v) => { f.minZ = v ?? -500; }, { step: 'any' })),
            field('Max. Z', num(f.maxZ, (v) => { f.maxZ = v ?? 2000; }, { step: 'any' })))),
      h('div', { class: 'row end' },
        btn('Formular leeren', () => { A.zoneForm = null; render(); }, 'ghost dark'),
        f.type === 'circle' ? btn('Kreis hier anlegen (Server-Position)', async () => {
          const r = await act(call('adminZoneHere', f.key, f.label, f.radius), 'Zone an deiner Position gespeichert.');
          if (r.ok) { A.zoneForm = null; await refreshAdminMeta(); render(); }
        }, 'ghost dark') : null,
        btn('Speichern', saveZone)));
    return h('div', { class: 'admin wide' }, h('div', { class: 'main rm-parchment' },
      h('table', { class: 'rm-table' }, h('tr', {}, ['Schlüssel', 'Bezeichnung', 'Form', 'Details', ''].map((t) => h('th', { text: t }))),
        zones.map((z) => h('tr', {}, h('td', { class: 'mono', text: z.key }), h('td', { text: z.label }), h('td', { text: z.type === 'poly' ? 'Polygon' : 'Kreis' }),
          h('td', { class: 'small', text: z.type === 'poly' ? `${arr(z.points).length} Punkte` : `(${Math.round(obj(z.center).x)}, ${Math.round(obj(z.center).y)}) r=${z.radius} m` }),
          h('td', { class: 'row' },
            btn('Bearbeiten', () => { const c = clone(z); c.points = arr(c.points); c.center = Object.assign({ x: 0, y: 0, z: 0 }, obj(c.center)); A.zoneForm = c; render(); }, 'ghost dark'),
            btn('Löschen', async () => {
              if (!await confirmDlg('Zone löschen', `Zone „${z.key}“ löschen? Berufe, die sie nutzen, erhalten einen Konflikt.`, 'Löschen', true)) return;
              const r = await act(call('adminDeleteZone', z.key), 'Zone gelöscht.');
              if (r.ok) { await refreshAdminMeta(); render(); }
            }, 'danger'))))),
      h('p', { class: 'small muted', text: 'Regionen (Bundesstaaten) aus rm_core_bridge stehen automatisch als „region:<name>“ zur Verfügung.' }),
      h('div', { class: 'sep' }), formNode));
  }

  // --- Abteilungen -------------------------------------------------------------------
  function adminDepartments() {
    const depts = arr(A.meta.departments);
    if (!A.deptForm) A.deptForm = { key: '', label: '', parent: '', headJob: '', description: '' };
    const f = A.deptForm;
    return h('div', { class: 'admin wide' }, h('div', { class: 'main rm-parchment' },
      h('p', { class: 'small', text: 'Abteilungen bündeln Berufe. Wer im Leitungsberuf einer Abteilung das Recht „Abteilung leiten“ hat, verwaltet alle Berufe darunter (auch in Unterabteilungen).' }),
      h('table', { class: 'rm-table' }, h('tr', {}, ['Schlüssel', 'Bezeichnung', 'Übergeordnet', 'Leitungsberuf', ''].map((t) => h('th', { text: t }))),
        depts.map((x) => h('tr', {}, h('td', { class: 'mono', text: x.key }), h('td', { text: x.label }), h('td', { text: x.parent || '–' }), h('td', { text: x.headJob || '–' }),
          h('td', { class: 'row' },
            btn('Bearbeiten', () => { A.deptForm = Object.assign({ parent: '', headJob: '', description: '' }, clone(x)); render(); }, 'ghost dark'),
            btn('Löschen', async () => {
              if (!await confirmDlg('Abteilung löschen', `Abteilung „${x.key}“ löschen?`, 'Löschen', true)) return;
              const r = await act(call('adminDeleteDepartment', x.key), 'Abteilung gelöscht.');
              if (r.ok) { await refreshAdminMeta(); render(); }
            }, 'danger'))))),
      h('div', { class: 'sep' }),
      h('div', { class: 'grid3' },
        field('Schlüssel', inp(f.key, (v) => { f.key = v.trim().toLowerCase(); }, { maxlength: 48 })),
        field('Bezeichnung', inp(f.label, (v) => { f.label = v; }, { maxlength: 80 })),
        field('Übergeordnet', sel([{ value: '', label: '– keine –' }].concat(depts.filter((x) => x.key !== f.key).map((x) => ({ value: x.key, label: x.label }))), f.parent || '', (v) => { f.parent = v; })),
        field('Leitungsberuf', sel(jobOptions(true), f.headJob || '', (v) => { f.headJob = v; })),
        field('Beschreibung', inp(f.description || '', (v) => { f.description = v; }, { maxlength: 255 }))),
      h('div', { class: 'row end' },
        btn('Formular leeren', () => { A.deptForm = null; render(); }, 'ghost dark'),
        btn('Speichern', async () => {
          const r = await act(call('adminSaveDepartment', f), 'Abteilung gespeichert.');
          if (r.ok) { A.deptForm = null; await refreshAdminMeta(); render(); }
        }))));
  }

  // --- Matrix ------------------------------------------------------------------------
  function adminMatrix() {
    const rules = [{ value: 'allow', label: 'Erlaubt (auch gleichzeitig im Dienst)' }, { value: 'allow_offduty', label: 'Erlaubt, aber nur ein Dienst zur Zeit' },
      { value: 'deny', label: 'Verboten' }, { value: 'default', label: 'Standard (Fraktionsregel)' }];
    const ruleLabel = (r) => (rules.find((x) => x.value === r) || {}).label || r;
    const f = A.matrixForm;
    const opts = jobOptions(false);
    if (!f.a && opts[0]) f.a = opts[0].value;
    if (!f.b && opts[1]) f.b = opts[1].value;
    return h('div', { class: 'admin wide' }, h('div', { class: 'main rm-parchment' },
      h('p', { class: 'small', text: 'Regelt, welche Berufe eine Person gleichzeitig ausüben darf. Paar-Regeln haben Vorrang vor Fraktionsregeln (Konfiguration) und dem Standard.' }),
      h('table', { class: 'rm-table' }, h('tr', {}, ['Beruf A', 'Beruf B', 'Regel', ''].map((t) => h('th', { text: t }))),
        arr(A.meta.matrix).map((m) => h('tr', {}, h('td', { text: m.a }), h('td', { text: m.b }), h('td', {}, badge(ruleLabel(m.rule), m.rule === 'deny' ? 'err' : 'ok')),
          h('td', {}, btn('Entfernen', async () => {
            const r = await act(call('adminSaveMatrix', m.a, m.b, 'default'), 'Regel entfernt.');
            if (r.ok) { await refreshAdminMeta(); render(); }
          }, 'danger'))))),
      h('div', { class: 'sep' }),
      h('div', { class: 'row' },
        field('Beruf A', sel(opts, f.a, (v) => { f.a = v; })), field('Beruf B', sel(opts, f.b, (v) => { f.b = v; })),
        field('Regel', sel(rules, f.rule, (v) => { f.rule = v; })),
        btn('Speichern', async () => {
          const r = await act(call('adminSaveMatrix', f.a, f.b, f.rule), 'Regel gespeichert.');
          if (r.ok) { await refreshAdminMeta(); render(); }
        }))));
  }

  // --- Aktivitaetsregeln ---------------------------------------------------------------
  function adminActivity() {
    const list = arr(A.meta.activity);
    if (!A.activityForm) A.activityForm = { key: '', label: '', requiredType: 'faction', requiredValue: 'law', minOnDuty: 2, ratio: 0 };
    const f = A.activityForm;
    const factions = Object.entries(obj(A.meta.factions)).map(([k, v]) => ({ value: k, label: v }));
    return h('div', { class: 'admin wide' }, h('div', { class: 'main rm-parchment' },
      h('p', { class: 'small', text: 'Rivalitäts-Quoten: Eine Aktivität (z.B. Banküberfall) ist nur möglich, wenn genug Gegenspieler im Dienst sind – absolut (Mindestzahl) und/oder im Verhältnis zur Zahl der Beteiligten.' }),
      h('table', { class: 'rm-table' }, h('tr', {}, ['Schlüssel', 'Bezeichnung', 'Benötigt', 'Min. im Dienst', 'Verhältnis', ''].map((t) => h('th', { text: t }))),
        list.map((r) => h('tr', {}, h('td', { class: 'mono', text: r.key }), h('td', { text: r.label }), h('td', { text: `${r.requiredType === 'job' ? 'Beruf' : 'Fraktion'}: ${r.requiredValue}` }),
          h('td', { text: String(r.minOnDuty) }), h('td', { text: r.ratio ? `${r.ratio} je Beteiligtem` : '–' }),
          h('td', { class: 'row' },
            btn('Bearbeiten', () => { A.activityForm = clone(r); render(); }, 'ghost dark'),
            btn('Deaktivieren', async () => {
              const res = await act(call('adminDeleteActivity', r.key), 'Regel deaktiviert.');
              if (res.ok) { await refreshAdminMeta(); render(); }
            }, 'danger'))))),
      h('div', { class: 'sep' }),
      h('div', { class: 'grid3' },
        field('Schlüssel (Aktivität)', inp(f.key, (v) => { f.key = v.trim().toLowerCase(); }, { maxlength: 48, placeholder: 'z.B. bank_robbery' })),
        field('Bezeichnung', inp(f.label, (v) => { f.label = v; }, { maxlength: 80 })),
        field('Gegenseite', sel([{ value: 'faction', label: 'Fraktion' }, { value: 'job', label: 'Beruf' }], f.requiredType, (v) => {
          f.requiredType = v; f.requiredValue = v === 'job' ? (jobOptions(false)[0] || {}).value || '' : 'law'; render();
        })),
        field('Wert', sel(f.requiredType === 'job' ? jobOptions(false) : factions, f.requiredValue, (v) => { f.requiredValue = v; })),
        field('Mindestens im Dienst', num(f.minOnDuty, (v) => { f.minOnDuty = v || 0; }, { min: 0, max: 100 })),
        field('Gegenspieler je Beteiligtem (0 = aus)', num(f.ratio, (v) => { f.ratio = v || 0; }, { min: 0, max: 100, step: '0.1' }))),
      h('div', { class: 'row end' },
        btn('Formular leeren', () => { A.activityForm = null; render(); }, 'ghost dark'),
        btn('Speichern', async () => {
          const r = await act(call('adminSaveActivity', f), 'Regel gespeichert.');
          if (r.ok) { A.activityForm = null; await refreshAdminMeta(); render(); }
        }))));
  }

  // --- Mitglied setzen ---------------------------------------------------------------
  function adminMembers() {
    const f = A.memberForm;
    const opts = [{ value: 'unemployed', label: '– Aus allen Berufen entlassen –' }].concat(jobOptions(false));
    if (!f.job) f.job = opts[1] ? opts[1].value : 'unemployed';
    return h('div', { class: 'admin wide' }, h('div', { class: 'main rm-parchment' },
      h('p', { class: 'small', text: 'Setzt einen Beruf direkt (ohne Angebot, ohne Karrierepfad). Wird vollständig protokolliert. Ziel: Server-ID eines Spielers oder Charakter-ID (auch offline).' }),
      h('div', { class: 'row' },
        field('Ziel (Server-ID oder Charakter-ID)', inp(f.target, (v) => { f.target = v.trim(); }, { maxlength: 64 })),
        field('Beruf', sel(opts, f.job, (v) => { f.job = v; })),
        field('Rang', num(f.grade, (v) => { f.grade = v || 0; }, { min: 0, max: 50, class: 'rm-input short' })),
        btn('Setzen', async () => {
          if (!f.target) return setStatus('Ziel angeben.', 'error');
          const target = /^\d+$/.test(f.target) && Number(f.target) < 65536 ? Number(f.target) : f.target;
          await act(call('adminSetMember', target, f.job, f.grade), 'Beruf gesetzt.');
        }))));
  }

  // --- Import / Export ---------------------------------------------------------------
  function adminIO() {
    const jobs = arr(A.meta.jobs);
    const fmt = [{ value: 'json', label: 'JSON' }, { value: 'yaml', label: 'YAML' }];
    const out = h('textarea', { class: 'rm-textarea', readonly: true, value: A.exportText, placeholder: 'Export erscheint hier …' });
    const inTa = h('textarea', { class: 'rm-textarea', value: A.importText, placeholder: 'JSON oder YAML hier einfügen …', oninput: (e) => { A.importText = e.target.value; } });
    const report = A.importReport;
    return h('div', { class: 'admin wide' }, h('div', { class: 'main rm-parchment' },
      h('div', { class: 'grid2' },
        h('div', { class: 'col' },
          h('h3', { class: 'rm-caps', text: 'Export' }),
          chips(jobs.map((j) => ({ value: j.key, label: j.label })), Object.keys(A.exportSel).filter((k) => A.exportSel[k]), (v) => { A.exportSel = {}; v.forEach((k) => { A.exportSel[k] = true; }); }),
          h('div', { class: 'row' },
            sel(fmt, A.exportFormat, (v) => { A.exportFormat = v; }),
            btn('Auswahl exportieren', async () => {
              const keys = Object.keys(A.exportSel).filter((k) => A.exportSel[k]);
              if (!keys.length) return setStatus('Mindestens einen Beruf wählen.', 'error');
              const r = await act(call('adminExport', keys, A.exportFormat));
              if (r.ok) { A.exportText = r.data; render(); }
            }),
            btn('Alles exportieren', async () => {
              const r = await act(call('adminExport', 'all', A.exportFormat));
              if (r.ok) { A.exportText = r.data; render(); }
            }, 'ghost dark'),
            btn('Kopieren', () => copyFrom(out), 'ghost dark')),
          out),
        h('div', { class: 'col' },
          h('h3', { class: 'rm-caps', text: 'Import' }),
          h('div', { class: 'row' },
            sel(fmt, A.importFormat, (v) => { A.importFormat = v; }),
            chk('Bestehende überschreiben', A.importOverwrite, (v) => { A.importOverwrite = v; }),
            chk('Nur prüfen (Probelauf)', A.importDry, (v) => { A.importDry = v; })),
          inTa,
          h('div', { class: 'row' }, btn('Importieren', async () => {
            if (!A.importText.trim()) return setStatus('Kein Text zum Importieren.', 'error');
            if (!A.importDry && A.importOverwrite && !await confirmDlg('Import', 'Bestehende Berufe werden überschrieben (neue Version). Fortfahren?', 'Importieren', true)) return;
            const r = await call('adminImport', A.importText, A.importFormat, A.importOverwrite, A.importDry);
            A.importReport = arr(r.data);
            if (r.ok && !A.importDry) { setStatus('Import abgeschlossen.', 'success'); await refreshAdminMeta(); }
            else if (!r.ok) setStatus('Import fehlgeschlagen.', 'error');
            render();
          })),
          report ? h('div', { class: 'report' }, report.map((x) => h('div', { class: 'conflict ' + (x.level || 'info') },
            h('div', { text: (x.job ? `[${x.job}] ` : '') + (x.message || '') + (x.warnings ? ` (${x.warnings} Warnungen)` : '') }),
            x.conflicts ? conflictList(x.conflicts) : null))) : null))));
  }

  // --- Flags / Gesamtpruefung -----------------------------------------------------------
  function adminFlags() {
    const flags = arr(A.flags);
    return h('div', { class: 'admin wide' }, h('div', { class: 'main rm-parchment' },
      h('div', { class: 'row between' }, h('h3', { class: 'rm-caps', text: `Offene Audit-Flags (${flags.length})` }),
        btn('Aktualisieren', async () => { const r = await call('adminFlags'); A.flags = r.ok ? arr(r.data) : []; render(); }, 'ghost dark')),
      flags.length ? h('table', { class: 'rm-table' }, h('tr', {}, ['Zeit', 'Beruf', 'Person', 'Flag', 'Details', 'Schwere', ''].map((t) => h('th', { text: t }))),
        flags.map((f) => h('tr', {}, h('td', { text: fmtDate(f.ts) }), h('td', { text: f.job_key }), h('td', { class: 'mono', text: f.cid }), h('td', { text: f.flag }),
          h('td', { class: 'small mono', text: typeof f.details === 'string' ? f.details : JSON.stringify(f.details || '') }),
          h('td', {}, badge(String(f.severity), Number(f.severity) >= 2 ? 'err' : 'warn')),
          h('td', {}, btn('Erledigt', async () => {
            const r = await act(call('adminResolveFlag', f.id), 'Flag aufgelöst.');
            if (r.ok) { A.flags = A.flags.filter((x) => x.id !== f.id); render(); }
          }, 'ghost dark'))))) : h('p', { class: 'muted', text: 'Keine offenen Flags.' })));
  }

  function adminCheck() {
    const rep = obj(A.checkAll);
    const keys = Object.keys(rep).sort();
    return h('div', { class: 'admin wide' }, h('div', { class: 'main rm-parchment' },
      h('div', { class: 'row between' }, h('h3', { class: 'rm-caps', text: 'Gesamtprüfung aller Berufe' }),
        btn('Erneut prüfen', async () => { const r = await call('adminCheckAll'); A.checkAll = r.ok ? obj(r.data) : {}; render(); }, 'ghost dark')),
      keys.length ? keys.map((k) => h('div', { class: 'col' }, h('h4', { class: 'rm-caps', text: k === '_matrix' ? 'Doppeljob-Matrix' : k }), conflictList(rep[k])))
        : h('p', { text: 'Keine Konflikte in den gespeicherten Berufen.' })));
  }

  // ---------------------------------------------------------------------------
  // Einstellungs-Angebot
  // ---------------------------------------------------------------------------
  function showHire(offer, timeoutSec) {
    const o = offer || {};
    $('hire-body').replaceChildren(
      h('p', { text: `${o.from || 'Jemand'} bietet dir eine Anstellung an:` }),
      h('dl', {},
        h('dt', { text: 'Beruf' }), h('dd', { text: o.job || '' }),
        h('dt', { text: 'Rang' }), h('dd', { text: o.grade || '' }),
        h('dt', { text: 'Lohn' }), h('dd', { text: `${money(o.salary)} pro Stunde im Dienst` }),
        h('dt', { text: 'Probezeit' }), h('dd', { text: `${o.probationDays || 0} Tage` }),
        h('dt', { text: 'Kündigungsfrist' }), h('dd', { text: `${o.noticeDays || 0} Tage` })),
      h('p', { class: 'small muted', text: 'Mit der Annahme unterschreibst du den Arbeitsvertrag.' }));
    const bar = $('hire-bar');
    bar.style.transition = 'none';
    bar.style.transform = 'scaleX(1)';
    void bar.offsetWidth;
    bar.style.transition = `transform ${Math.max(5, Number(timeoutSec) || 60)}s linear`;
    bar.style.transform = 'scaleX(0)';
    $('hire').classList.remove('rm-hidden');
    setTimeout(() => $('hire-decline').focus(), 0);
  }
  const hireVisible = () => !$('hire').classList.contains('rm-hidden');
  function hideHire() { $('hire').classList.add('rm-hidden'); }
  function hireAnswer(accept) {
    if (!hireVisible()) return;
    hideHire();
    post('hireAnswer', { accept: !!accept });
  }
  $('hire-accept').addEventListener('click', () => hireAnswer(true));
  $('hire-decline').addEventListener('click', () => hireAnswer(false));

  // ---------------------------------------------------------------------------
  // Skill-Check
  // ---------------------------------------------------------------------------
  const SK = { active: false, seq: [], idx: 0, keys: [], timer: null, windowMs: 1500 };
  function startSkill(d) {
    SK.active = true;
    SK.seq = arr(d && d.sequence).map((x) => String(x).toUpperCase());
    SK.idx = 0;
    SK.keys = [];
    SK.windowMs = Math.min(5000, Math.max(300, Number(d && d.windowMs) || 1500));
    $('skill-progress').replaceChildren(...SK.seq.map(() => h('span')));
    $('skill-key').className = 'skill-key rm-title';
    $('skill').classList.remove('rm-hidden');
    nextSkillKey();
  }
  function nextSkillKey() {
    clearTimeout(SK.timer);
    if (SK.idx >= SK.seq.length) return finishSkill(true);
    $('skill-key').textContent = SK.seq[SK.idx];
    const bar = $('skill-bar');
    bar.style.transition = 'none';
    bar.style.transform = 'scaleX(1)';
    void bar.offsetWidth;
    bar.style.transition = `transform ${SK.windowMs}ms linear`;
    bar.style.transform = 'scaleX(0)';
    SK.timer = setTimeout(() => finishSkill(false), SK.windowMs);
  }
  function handleSkillKey(e) {
    e.preventDefault();
    if (e.repeat) return;
    if (e.key === 'Escape') return finishSkill(false);
    const k = String(e.key || '').toUpperCase();
    if (!/^[A-Z]$/.test(k)) return;
    SK.keys.push(k);
    if (k !== SK.seq[SK.idx]) return finishSkill(false);
    const dot = $('skill-progress').children[SK.idx];
    if (dot) dot.classList.add('done');
    SK.idx += 1;
    nextSkillKey();
  }
  function finishSkill(success) {
    if (!SK.active) return;
    SK.active = false;
    clearTimeout(SK.timer);
    const el = $('skill-key');
    el.textContent = success ? '✔' : '✘';
    el.className = 'skill-key rm-title ' + (success ? 'ok' : 'fail');
    post('skillResult', { keys: SK.keys });
    setTimeout(() => { if (!SK.active) $('skill').classList.add('rm-hidden'); }, 700);
  }
  function abortSkill() {
    SK.active = false;
    clearTimeout(SK.timer);
    $('skill').classList.add('rm-hidden');
  }

  // ---------------------------------------------------------------------------
  // Tastatur & Nachrichten
  // ---------------------------------------------------------------------------
  document.addEventListener('keydown', (e) => {
    if (SK.active) return handleSkillKey(e);
    if (hireVisible()) {
      if (e.key === 'Escape' || (e.key === 'Backspace' && !isTyping(e))) { e.preventDefault(); hireAnswer(false); } else if ((e.key === 'j' || e.key === 'J') && !isTyping(e)) { e.preventDefault(); hireAnswer(true); }
      return;
    }
    if (S.modalOpen) {
      if (e.key === 'Escape') { e.preventDefault(); closeModal(null); } else if (e.key === 'Enter' && e.target && e.target.tagName === 'INPUT') {
        const p = $('modal-buttons').querySelector('[data-primary]');
        if (p) { e.preventDefault(); p.click(); }
      }
      return;
    }
    if (!S.open) return;
    const typing = isTyping(e);
    if (e.key === 'Escape' || (e.key === 'Backspace' && !typing)) { e.preventDefault(); closeApp(); return; }
    if ((e.ctrlKey || e.metaKey) && String(e.key).toLowerCase() === 's') {
      e.preventDefault();
      if (S.view === 'admin' && A.sub === 'jobs' && A.draft) saveJob();
      return;
    }
    if (!typing && !e.ctrlKey && !e.altKey && /^[1-4]$/.test(e.key)) {
      const t = visibleTabs()[Number(e.key) - 1];
      if (t) { e.preventDefault(); switchView(t.id); }
    }
  });

  $('btn-close').addEventListener('click', () => closeApp());

  window.addEventListener('message', (ev) => {
    const m = ev.data || {};
    switch (m.action) {
      case 'open':
        if (m.view === 'jobcreator') openApp(m.data);
        break;
      case 'close':
        hideApp();
        break;
      case 'state':
        S.state = m.data;
        if (S.open && S.view === 'jobs') refreshJobs().then(() => { if (S.view === 'jobs') render(); });
        break;
      case 'signoffNew':
        if (m.data && !S.signoffs.find((s) => s.id === m.data.id)) {
          S.signoffs.push(Object.assign({}, m.data, { _at: Date.now() }));
          if (S.open) { if (S.view === 'signoff') render(); else renderTabs(); }
        }
        break;
      case 'signoffClosed':
        S.signoffs = S.signoffs.filter((s) => s.id !== m.data);
        if (S.open) { if (S.view === 'signoff') render(); else renderTabs(); }
        break;
      case 'hireOffer':
        showHire(m.data, m.timeoutSec);
        break;
      case 'hireOfferClose':
        hideHire();
        break;
      case 'skillCheck':
        startSkill(m.data);
        break;
      case 'skillCheckClose':
        if (SK.active) abortSkill();
        break;
      default:
        break;
    }
  });
})();
