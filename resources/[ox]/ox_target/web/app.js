/* ox_target (RedM) :: NUI
   Alle Texte werden per textContent gesetzt (kein innerHTML mit Spielerdaten). */
(() => {
    'use strict';

    const RES = typeof GetParentResourceName === 'function' ? GetParentResourceName() : 'ox_target';
    const $ = (id) => document.getElementById(id);
    const root = $('root'), eye = $('eye'), panel = $('panel'), list = $('list'), hint = $('hint');

    const ICON_RE = /^[a-z0-9 -]{1,80}$/i;
    const COLOR_RE = /^(#[0-9a-f]{3,8}|rgba?\([\d\s.,%]+\)|hsla?\([\d\s.,%deg]+\)|[a-z]{3,20})$/i;
    const HINT_FOCUS = '↑ ↓ · 1–9 · Eingabe = Wählen · ESC = Schließen';

    const state = {
        shown: false, focused: false,
        options: [], back: false, backLabel: 'Zurück',
        sel: 0, busy: false, idleHint: 'Linksklick: Auswahl',
    };

    function post(name, body) {
        return fetch(`https://${RES}/${name}`, {
            method: 'POST',
            headers: { 'Content-Type': 'application/json; charset=UTF-8' },
            body: JSON.stringify(body || {}),
        }).catch(() => {});
    }

    function el(tag, cls, text) {
        const e = document.createElement(tag);
        if (cls) e.className = cls;
        if (text !== undefined) e.textContent = text;
        return e;
    }

    /** Eintraege inklusive "Zurueck" in Anzeigereihenfolge */
    function entries() {
        const out = state.options.map((o) => ({ kind: 'opt', o }));
        if (state.back) out.push({ kind: 'back' });
        return out;
    }

    function render() {
        list.textContent = '';
        const all = entries();
        if (!state.shown || all.length === 0) {
            panel.classList.add('hidden');
            return;
        }
        panel.classList.remove('hidden');
        if (state.sel >= all.length) state.sel = all.length - 1;
        if (state.sel < 0) state.sel = 0;

        all.forEach((entry, i) => {
            const li = el('li', 'item');
            li.setAttribute('role', 'option');
            li.dataset.index = String(i);
            const num = el('span', 'num', i < 9 ? String(i + 1) : '·');
            li.appendChild(num);

            if (entry.kind === 'back') {
                li.classList.add('back');
                li.appendChild(el('span', 'chev', '‹'));
                li.appendChild(el('span', 'label', state.backLabel));
            } else {
                const o = entry.o;
                const icon = el('i', 'icon');
                if (typeof o.icon === 'string' && ICON_RE.test(o.icon)) {
                    icon.className = 'icon ' + o.icon;
                } else {
                    icon.classList.add('fallback');
                }
                if (typeof o.iconColor === 'string' && COLOR_RE.test(o.iconColor)) icon.style.color = o.iconColor;
                li.appendChild(icon);
                li.appendChild(el('span', 'label', String(o.label ?? '')));
                if (o.submenu) li.appendChild(el('span', 'chev', '›'));
            }
            if (state.focused && i === state.sel) li.classList.add('sel');
            if (state.busy) li.classList.add('busy');
            li.addEventListener('mouseenter', () => {
                if (!state.focused) return;
                state.sel = i;
                markSel();
            });
            li.addEventListener('click', (ev) => {
                ev.preventDefault();
                if (state.focused) choose(i);
            });
            list.appendChild(li);
        });
        hint.textContent = state.focused ? HINT_FOCUS : state.idleHint;
    }

    function markSel() {
        list.querySelectorAll('.item').forEach((li, i) => li.classList.toggle('sel', state.focused && i === state.sel));
    }

    function choose(i) {
        if (state.busy) return;
        const entry = entries()[i];
        if (!entry) return;
        state.busy = true;
        // Sperre gegen Doppelklick; wird durch neue Optionen oder nach kurzer Zeit geloest
        setTimeout(() => { state.busy = false; }, 350);
        if (entry.kind === 'back') {
            post('back');
        } else {
            post('select', { id: entry.o.id });
        }
    }

    function close() {
        if (!state.shown) return;
        post('close');
    }

    function reset() {
        state.shown = false; state.focused = false;
        state.options = []; state.back = false; state.sel = 0; state.busy = false;
        root.classList.add('hidden'); root.classList.remove('focus');
        root.setAttribute('aria-hidden', 'true');
        eye.classList.remove('on');
        render();
    }

    window.addEventListener('message', (ev) => {
        const d = ev.data;
        if (!d || typeof d.action !== 'string') return;
        switch (d.action) {
            case 'show':
                state.shown = true;
                if (typeof d.hint === 'string') state.idleHint = d.hint;
                root.classList.remove('hidden');
                root.setAttribute('aria-hidden', 'false');
                render();
                break;
            case 'hide':
                reset();
                break;
            case 'eye':
                eye.classList.toggle('on', d.state === true);
                break;
            case 'options': {
                const prevLen = state.options.length;
                state.options = Array.isArray(d.options) ? d.options.filter((o) => o && Number.isFinite(o.id)) : [];
                state.back = d.back === true;
                if (typeof d.backLabel === 'string') state.backLabel = d.backLabel;
                if (state.options.length !== prevLen) state.sel = 0;
                state.busy = false;
                render();
                break;
            }
            case 'focus':
                state.focused = d.state === true;
                root.classList.toggle('focus', state.focused);
                state.sel = 0;
                render();
                break;
        }
    });

    function typing(t) {
        return t && (t.tagName === 'INPUT' || t.tagName === 'TEXTAREA' || t.isContentEditable);
    }

    window.addEventListener('keydown', (ev) => {
        if (!state.shown || !state.focused || typing(ev.target)) return;
        const all = entries();
        const k = ev.key;
        if (k === 'Escape') { ev.preventDefault(); close(); return; }
        if (k === 'Backspace') {
            ev.preventDefault();
            if (state.back) post('back'); else close();
            return;
        }
        if (all.length === 0) return;
        if (k === 'ArrowDown' || k === 's' || k === 'S' || k === 'Tab') {
            ev.preventDefault();
            state.sel = (state.sel + 1) % all.length; markSel();
        } else if (k === 'ArrowUp' || k === 'w' || k === 'W') {
            ev.preventDefault();
            state.sel = (state.sel - 1 + all.length) % all.length; markSel();
        } else if (k === 'Enter' || k === ' ') {
            ev.preventDefault();
            choose(state.sel);
        } else if (/^[1-9]$/.test(k)) {
            const i = Number(k) - 1;
            if (i < all.length) { ev.preventDefault(); state.sel = i; markSel(); choose(i); }
        }
    });

    // Rechtsklick schliesst, Kontextmenue unterdruecken
    window.addEventListener('contextmenu', (ev) => {
        ev.preventDefault();
        if (state.focused) close();
    });
    // Klick ins Leere schliesst nicht (vermeidet versehentliches Schliessen), nur ESC / Rechtsklick
})();
