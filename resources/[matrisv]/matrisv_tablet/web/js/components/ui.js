/* Wiederverwendbare Bausteine. Alle geben sicheres HTML zurück. */
(() => {
  const I = T.icon, D = T.data$;
  const AV = ['#2b6f8f', '#8a4a7d', '#a3542a', '#3c7148', '#5a57b0', '#a03c4a', '#6b6a2f', '#4d6470'];
  const U = T.ui = {
    page: ({ title, actions, sub, body, flush, scroll = 'body' }) => html`<div class="pane"><header class="nav"><h1>${title}</h1><div class="acts">${actions}</div></header>${sub && html`<div class="sub-nav">${sub}</div>`}<div class="body ${flush ? 'flush' : ''}" data-scroll="${scroll}">${body}</div></div>`,
    // Liste links, Inhalt rechts. Im schmalen Fenster nacheinander mit Zurück-Knopf.
    split: ({ title, sideActions, sideSub, side, main, mainTitle, mainActions, mainSub, open, back = 'sel', flush, stack, over, key = '' }) => html`<div class="app ${stack ? 'stack' : over ? 'over' : ''} ${open ? 'has-detail' : 'no-detail'}">
      <aside class="pane side"><header class="nav"><h1>${title}</h1><div class="acts">${sideActions}</div></header>${sideSub && html`<div class="sub-nav">${sideSub}</div>`}<div class="body" data-scroll="side">${side}</div></aside>
      <div class="pane main"><header class="nav"><button class="back" data-set="${back}" data-val="" aria-label="Zurück">${I('ui:caret-left')}</button><h1>${mainTitle}</h1><div class="acts">${mainActions}</div></header>${mainSub && html`<div class="sub-nav">${mainSub}</div>`}<div class="body ${flush ? 'flush' : ''}" data-scroll="main${key}">${main}</div></div></div>`,
    group: (title, rows, foot, extra) => html`<section class="group">${title && html`<h3>${title}${extra}</h3>`}<div class="list">${rows}</div>${foot && html`<p class="foot">${foot}</p>`}</section>`,
    // act/set macht aus der Zeile einen Knopf
    row: ({ icon, tint, lead, title, sub, val, strong, chev, sel, data, right }) => {
      const tag = data ? 'button' : 'div';
      return html`<${T.raw(tag)} class="row ${sel ? 'sel' : ''}"${D(data)}>${icon && html`<i class="sq" style="--tint:${tint || '#59636e'}">${I(icon)}</i>`}${lead}<span class="t"><span>${title}</span>${sub && html`<small>${sub}</small>`}</span>${val != null && html`<span class="val ${strong ? 'strong' : ''}">${val}</span>`}${right}${chev && I('ui:caret-right', 'chev')}</${T.raw(tag)}>`;
    },
    sw: (on, data, label) => html`<button class="sw ${on ? 'on' : ''}" role="switch" aria-checked="${on ? 'true' : 'false'}" aria-label="${label}"${D(data)}></button>`,
    seg: (key, opts, value) => html`<div class="seg" role="tablist">${opts.map(([v, l]) => html`<button role="tab" aria-selected="${String(v) === String(value) ? 'true' : 'false'}" class="${String(v) === String(value) ? 'on' : ''}" data-set="${key}" data-val="${v}">${l}</button>`)}</div>`,
    btn: (label, data, { kind = '', icon, dis, type = 'button' } = {}) => html`<button type="${type}" class="btn ${kind}"${D(data)}${dis ? T.raw(' disabled') : ''}>${icon && I(icon)}${label}</button>`,
    ibtn: (icon, label, data, kind = '') => html`<button type="button" class="btn icon ${kind}" aria-label="${label}" title="${label}"${D(data)}>${I(icon)}</button>`,
    search: (name, value, ph) => html`<label class="search">${I('ui:magnifying-glass')}<input class="inp" name="${name}" value="${value || ''}" placeholder="${ph}" data-input="$q" autocomplete="off"></label>`,
    field: (label, name, { value = '', type = 'text', ph = '', full, opts, area, req, max = 120, extra = '' } = {}) => html`<label class="field ${full ? 'full' : ''}"><span>${label}</span>${opts ? html`<select name="${name}">${opts.map(o => { const [v, l] = Array.isArray(o) ? o : [o, o]; return html`<option value="${v}"${String(v) === String(value) ? T.raw(' selected') : ''}>${l}</option>`; })}</select>` : area ? html`<textarea name="${name}" placeholder="${ph}" maxlength="4000"${req ? T.raw(' required') : ''}>${value}</textarea>` : html`<input name="${name}" type="${type}" value="${value}" placeholder="${ph}" maxlength="${max}" autocomplete="off"${req ? T.raw(' required') : ''}${T.raw(extra)}>`}</label>`,
    chip: (text, tone = '', icon) => html`<span class="chip ${tone}">${icon && I(icon)}${text}</span>`,
    plate: p => html`<span class="plate">${p}</span>`,
    avatar: name => { const h = [...name].reduce((a, c) => (a * 31 + c.charCodeAt(0)) >>> 0, 7); return html`<span class="av" style="--c:${AV[h % AV.length]}">${name.split(' ').map(w => w[0]).slice(0, 2).join('')}</span>`; },
    meter: (v, tone) => html`<div class="meter ${tone || (v < 20 ? 'bad' : v < 45 ? 'warn' : 'good')}"><i style="width:${T.clamp(v, 0, 100)}%"></i></div>`,
    stats: list => html`<div class="stats">${list.map(([l, v, s, tone]) => html`<div class="stat"><span>${l}</span><b class="${tone || ''}">${v}</b>${s && html`<small>${s}</small>`}</div>`)}</div>`,
    // cols: [Überschrift, rechtsbündig?]
    table: (cols, rows, empty = 'Keine Einträge') => html`<div class="tbl-wrap"><table class="tbl"><thead><tr>${cols.map(([l, r]) => html`<th class="${r ? 'r' : ''}">${l}</th>`)}</tr></thead><tbody>${rows.length ? rows.map(r => html`<tr${D(r.data)}>${(r.cells || r).map((v, i) => html`<td class="${cols[i][1] ? 'r' : ''}">${v}</td>`)}</tr>`) : html`<tr><td colspan="${cols.length}" class="muted">${empty}</td></tr>`}</tbody></table></div>`,
    // Personen in der Nähe. data bekommt die ID der Person dazu.
    people: (data, { skip = [], sel, text = 'Geh näher heran und versuch es noch einmal.' } = {}) => { const l = T.data.nearby.filter(n => !skip.includes(n.name)); return html`<div class="list">${l.length ? l.map(n => U.row({ lead: U.avatar(n.name), title: n.name, sub: `${String(n.dist).replace('.', ',')} m entfernt`, chev: sel == null, sel: String(sel) === String(n.id), data: { ...data, id: n.id } })) : U.empty('user', 'Niemand in der Nähe', text)}</div>`; },
    // Auswahl "wer" für Formulare
    person: (label, name, opts = {}) => U.field(label, name, { ...opts, opts: [...(opts.first || []), ...T.data.nearby.map(n => [n.id, `${n.name}, ${String(n.dist).replace('.', ',')} m entfernt`])] }),
    check: (label, name, sub, on) => html`<label class="row opt"><input type="checkbox" class="chk" name="${name}" value="1"${on ? T.raw(' checked') : ''}><span class="t">${label}${sub && html`<small>${sub}</small>`}</span></label>`,
    empty: (icon, title, text, btn) => html`<div class="empty">${I(icon)}<strong>${title}</strong><p>${text}</p>${btn}</div>`,
    appIcon: def => def.id === 'calendar' ? html`<i class="app-ic cal"><span>${new Date().toLocaleDateString('de-DE', { weekday: 'long' })}</span><b>${new Date().getDate()}</b></i>` : html`<i class="app-ic" style="--tint:${def.tint}">${def.img ? html`<img src="${T.safeUrl(def.img)}" alt="">` : I(def.icon)}</i>`,
  };
  // Suchfelder schreiben immer in den Zustand unter ihrem Namen
  const call = T.View.prototype.call;
  T.View.prototype.call = function (name, data, el, ev) { if (name === '$q') return this.set({ [el.name]: el.value }); return call.call(this, name, data, el, ev); };

  T.toast = (msg, kind = 'ok') => {
    const box = T.$('#toasts'), e = T.el(html`${I(kind === 'bad' ? 'warning-circle' : kind === 'nav' ? 'map-pin' : 'check-circle')}<span>${msg}</span>`, 'div', 'toast is-' + kind);
    box.append(e); while (box.children.length > 2) box.firstChild.remove();
    if (kind === 'bad') T.sound.error();
    setTimeout(() => e.remove(), 3200);
  };
})();
