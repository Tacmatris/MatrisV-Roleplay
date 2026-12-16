/* NX-Coinshop: Charakter-Slot per Tebex-Transaktions-ID freischalten (Overlay für um-multicharacter) */
(function () {
    'use strict';

    let lastUiPayload = null;
    let showTimer = null;
    let busy = false;
    let root, button, dialog, input, status, submit, storeLink;

    const resourceName = typeof GetParentResourceName === 'function' ? GetParentResourceName() : 'um-multicharacter';

    function build() {
        root = document.createElement('div');
        root.id = 'nx-slots';
        root.innerHTML = `
            <button type="button" class="nx-slots-open" hidden>+ Charakter-Slot freischalten</button>
            <div class="nx-slots-overlay" hidden>
                <section class="nx-slots-dialog" role="dialog" aria-modal="true" aria-labelledby="nxSlotsTitle">
                    <h2 id="nxSlotsTitle">Charakter-Slot freischalten</h2>
                    <p>Gib die Tebex-Transaktions-ID aus deiner Kaufbestätigung ein (z.&nbsp;B. <code>tbx-1a2b3c4d5e6f7-a1b2c3</code>). Jede ID kann nur einmal eingelöst werden.</p>
                    <input type="text" maxlength="64" placeholder="tbx-xxxxxxxxxxxxx-xxxxxx" autocomplete="off" spellcheck="false">
                    <small class="nx-slots-status" aria-live="polite"></small>
                    <div class="nx-slots-actions">
                        <button type="button" class="nx-slots-store" hidden>Im Store kaufen</button>
                        <span></span>
                        <button type="button" class="nx-slots-cancel">Abbrechen</button>
                        <button type="button" class="nx-slots-submit">Einlösen</button>
                    </div>
                </section>
            </div>`;
        document.body.appendChild(root);
        button = root.querySelector('.nx-slots-open');
        dialog = root.querySelector('.nx-slots-overlay');
        input = root.querySelector('input');
        status = root.querySelector('.nx-slots-status');
        submit = root.querySelector('.nx-slots-submit');
        storeLink = root.querySelector('.nx-slots-store');

        button.addEventListener('click', open);
        root.querySelector('.nx-slots-cancel').addEventListener('click', close);
        submit.addEventListener('click', redeem);
        storeLink.addEventListener('click', () => {
            const url = lastUiPayload?.pagesList?.Store?.URL;
            if (typeof url === 'string' && /^https:\/\//.test(url) && window.invokeNative) window.invokeNative('openUrl', url);
        });
        input.addEventListener('keydown', event => {
            event.stopPropagation();
            if (event.key === 'Enter') redeem();
            if (event.key === 'Escape') close();
        });
        // Tastatureingaben nicht an das Multicharacter-Menü weiterreichen
        dialog.addEventListener('keyup', event => event.stopPropagation());
    }

    function setStatus(text, kind) {
        status.textContent = text || '';
        status.className = `nx-slots-status${kind ? ` is-${kind}` : ''}`;
    }

    function open() {
        input.value = '';
        setStatus('');
        storeLink.hidden = !lastUiPayload?.pagesList?.Store?.URL;
        dialog.hidden = false;
        input.focus();
    }

    function close() {
        if (busy) return;
        dialog.hidden = true;
    }

    function redeem() {
        if (busy) return;
        const code = input.value.trim().toLowerCase();
        if (!/^tbx-[a-z0-9]+-[a-z0-9]+$/.test(code)) {
            setStatus('Format: tbx-xxxxxxxxxxxxx-xxxxxx', 'error');
            return;
        }
        busy = true;
        submit.disabled = true;
        setStatus('Wird bei Tebex geprüft …');
        fetch(`https://${resourceName}/nxRedeemSlot`, {
            method: 'POST',
            headers: { 'Content-Type': 'application/json; charset=UTF-8' },
            body: JSON.stringify({ code })
        })
            .then(response => response.json())
            .catch(() => ({ ok: false, message: 'Verbindung zum Server fehlgeschlagen.' }))
            .then(result => {
                busy = false;
                submit.disabled = false;
                setStatus(result?.message || 'Unbekannte Antwort.', result?.ok ? 'success' : 'error');
                if (result?.ok && typeof result.totalSlots === 'number') {
                    setTimeout(() => {
                        dialog.hidden = true;
                        refreshSlots(result.totalSlots);
                    }, 2200);
                }
            });
    }

    // Lädt das Menü mit der neuen Slot-Anzahl neu (gleiche Daten wie vom Client, nur totalSlots angepasst)
    function refreshSlots(totalSlots) {
        if (!lastUiPayload) return;
        const payload = Object.assign({}, lastUiPayload, { totalSlots });
        window.postMessage(Object.assign({}, payload, { ui: false }), '*');
        setTimeout(() => window.postMessage(payload, '*'), 50);
    }

    window.addEventListener('message', event => {
        const data = event.data;
        if (!data || typeof data !== 'object' || !('ui' in data)) return;
        clearTimeout(showTimer);
        if (data.ui) {
            lastUiPayload = data;
            button.hidden = true;
            // Die Multicharacter-Oberfläche zeigt zuerst 5 Sekunden einen Ladebildschirm
            showTimer = setTimeout(() => { button.hidden = false; }, 5200);
        } else {
            button.hidden = true;
            dialog.hidden = true;
        }
    });

    if (document.readyState === 'loading') document.addEventListener('DOMContentLoaded', build);
    else build();
})();
