const $ = (id) => document.getElementById(id);
const resource = typeof GetParentResourceName === 'function' ? GetParentResourceName() : 'matris_bodycam';

const callback = (name, data = {}) => fetch(`https://${resource}/${name}`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify(data),
}).catch(() => {});

function clock(totalSeconds) {
    const pad = (n) => String(n).padStart(2, '0');
    const s = Math.max(0, Math.floor(totalSeconds));
    const hours = Math.floor(s / 3600);
    return `${hours ? `${hours}:` : ''}${pad(Math.floor(s / 60) % 60)}:${pad(s % 60)}`;
}

// ---------------------------------------------------------------------------
// Toene (im Browser erzeugt, keine Audiodateien noetig)
// ---------------------------------------------------------------------------

let audio;
function beep(notes, volume) {
    audio = audio || new AudioContext();
    audio.resume();
    let at = audio.currentTime + 0.02;
    for (const [frequency, seconds] of notes) {
        const tone = audio.createOscillator();
        const gain = audio.createGain();
        tone.type = 'square';
        tone.frequency.value = frequency;
        gain.gain.setValueAtTime(volume * 0.4, at);
        gain.gain.setTargetAtTime(0, at + seconds * 0.8, 0.02);
        tone.connect(gain).connect(audio.destination);
        tone.start(at);
        tone.stop(at + seconds);
        at += seconds;
    }
}

const SOUNDS = {
    panic: Array(4).fill([[1150, 0.16], [780, 0.16]]).flat(),
    location: [[880, 0.09], [1180, 0.12]],
    start: [[1000, 0.09], [1000, 0.09]],
    stop: [[1000, 0.09], [700, 0.14]],
};

// ---------------------------------------------------------------------------
// Meldungen
// ---------------------------------------------------------------------------

function element(tag, className, text) {
    const node = document.createElement(tag);
    if (className) node.className = className;
    if (text) node.textContent = text; // nie innerHTML: Namen kommen von Spielern
    return node;
}

function toast({ text, kind }) {
    const node = element('div', `toast ${kind}`, text);
    $('toasts').append(node);
    setTimeout(() => node.remove(), 5000);
}

function alertCard({ kind, name, short, color, street, volume }) {
    const node = element('div', `alert ${kind}`);
    node.style.setProperty('--accent', color);
    const who = element('div');
    who.append(element('span', 'unit', short), ` ${name}`);
    node.append(element('strong', '', kind === 'panic' ? 'PANIKBUTTON' : 'Standort gesendet'), who);
    if (street) node.append(element('div', 'street', street));
    $('alerts').prepend(node);
    setTimeout(() => node.remove(), kind === 'panic' ? 12000 : 7000);
    beep(SOUNDS[kind], volume);
}

// ---------------------------------------------------------------------------
// Bodycam
// ---------------------------------------------------------------------------

let recorder = null;
let hudTimer = null;

function recordStart(options) {
    recordStop();
    try {
        recorder = new BodycamRecorder(options);
    } catch (error) {
        console.error('[bodycam]', error);
        toast({ text: 'Bodycam kann auf diesem PC nicht aufnehmen.', kind: 'error' });
        return;
    }
    const started = Date.now();
    const tick = () => { $('hud-time').textContent = clock((Date.now() - started) / 1000); };
    $('hud-unit').textContent = options.short;
    $('hud-name').textContent = options.name;
    $('hud').hidden = false;
    tick();
    hudTimer = setInterval(tick, 1000);
    beep(SOUNDS.start, 0.2);
}

function recordStop() {
    if (!recorder) return;
    recorder.stop();
    recorder = null;
    clearInterval(hudTimer);
    $('hud').hidden = true;
    beep(SOUNDS.stop, 0.2);
}

// ---------------------------------------------------------------------------
// Terminal
// ---------------------------------------------------------------------------

const terminal = { open: false, api: '', cams: [], selected: null, token: null };

function screen(text) { $('screen-text').textContent = text; }

function renderCams() {
    const now = Date.now();
    $('cam-count').textContent = terminal.cams.length;
    $('cam-list').replaceChildren(...terminal.cams.map((cam) => {
        const button = element('button');
        button.type = 'button';
        button.setAttribute('aria-pressed', cam.id === terminal.selected);
        const time = element('span', 'cam-time', clock((now - cam.startedAt) / 1000));
        time.dataset.started = cam.startedAt;
        button.append(element('span', 'cam-name', cam.name), time);
        button.onclick = () => selectCam(cam.id);
        const item = element('li');
        item.append(button);
        return item;
    }));
}

function setCams(cams) {
    // leere Lua-Tabellen kommen als Objekt an
    const list = Array.isArray(cams) ? cams : [];
    terminal.cams = list.map((cam) => ({ ...cam, startedAt: Date.now() - cam.seconds * 1000 }));

    if (terminal.selected && !terminal.cams.some((cam) => cam.id === terminal.selected)) {
        clearFeed();
        screen('Diese Bodycam wurde beendet.');
    } else if (!terminal.selected) {
        screen(terminal.cams.length ? 'Wähle links eine Bodycam aus.' : 'Zurzeit ist keine Bodycam aktiv.');
    }
    renderCams();
}

function clearFeed() {
    terminal.selected = null;
    terminal.token = null;
    $('feed').hidden = true;
    $('feed').removeAttribute('src');
}

function selectCam(id) {
    if (id === terminal.selected) return;
    clearFeed();
    terminal.selected = id;
    screen('Verbindung wird aufgebaut…');
    renderCams();
    callback('watch', { id });
}

async function watch({ id, token }) {
    if (!terminal.open || id !== terminal.selected) return;
    terminal.token = token;
    let seen = 0;

    while (terminal.token === token) {
        try {
            const response = await fetch(`${terminal.api}/live/${token}/${seen}`);
            if (terminal.token !== token) return;

            if (response.status === 200) {
                const body = await response.text();
                if (terminal.token !== token) return;
                const split = body.indexOf('|');
                seen = Number(body.slice(0, split));
                $('feed').src = body.slice(split + 1);
                $('feed').hidden = false;
                screen('');
            } else if (response.status === 204) {
                screen('Warte auf Bild…');
            } else if (response.status === 410) {
                return; // Bodycam beendet, die neue Liste kommt vom Server
            } else {
                await sleep(500);
            }
        } catch (_) {
            screen('Keine Verbindung zum Server. Neuer Versuch…');
            await sleep(2000);
        }
    }
}

function terminalOpen({ api, label, color, cams }) {
    terminal.open = true;
    terminal.api = api;
    clearFeed();
    $('terminal').style.setProperty('--accent', color);
    $('terminal-label').textContent = label;
    $('terminal').hidden = false;
    setCams(cams);
}

function terminalClose() {
    terminal.open = false;
    clearFeed();
    $('terminal').hidden = true;
}

setInterval(() => {
    if (!terminal.open) return;
    for (const node of document.querySelectorAll('.cam-time')) {
        node.textContent = clock((Date.now() - node.dataset.started) / 1000);
    }
}, 1000);

$('terminal-close').onclick = () => callback('close');
window.addEventListener('keydown', (event) => {
    if (event.key === 'Escape' && terminal.open) callback('close');
});

// ---------------------------------------------------------------------------

const handlers = {
    toast,
    alert: alertCard,
    recordStart,
    recordStop,
    recordLive: ({ active }) => recorder?.setLive(active),
    terminalOpen,
    terminalList: ({ cams }) => setCams(cams),
    terminalWatch: watch,
    terminalClose,
};

window.addEventListener('message', ({ data }) => handlers[data?.action]?.(data));
