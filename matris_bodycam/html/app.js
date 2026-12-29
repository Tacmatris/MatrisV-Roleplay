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
    panic: [[1150, 0.12]],
    start: [[1000, 0.09], [1000, 0.09]],
    stop: [[1000, 0.09], [700, 0.14]],
};

// ---------------------------------------------------------------------------
// Meldungen (Panik und Standort laufen als native GTA-Nachrichten, siehe client/main.lua)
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
        report(`Aufnahme nicht moeglich: ${error.message}`);
        toast({ text: 'Bodycam kann auf diesem PC nicht aufnehmen.', kind: 'error' });
        return;
    }
    const tick = () => { $('hud-time').textContent = timestamp(); };
    $('hud-officer').textContent = officerLine(options);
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

// enlarged = id der gross gezeigten Bodycam, 0 = alle nebeneinander
const terminal = { open: false, api: '', token: null, fps: 4, enlarged: 0, seen: 0, offline: false, request: null };
const tiles = new Map(); // id -> { node, image, status, time, startedAt, lastFrame }

function createTile(cam) {
    const tile = {
        node: element('button', 'cam'),
        image: element('img'),
        status: element('span', 'cam-status'),
        time: element('span', 'cam-time'),
        startedAt: Date.now() - cam.seconds * 1000,
        lastFrame: 0,
    };
    tile.node.type = 'button';
    tile.image.alt = '';
    tile.image.hidden = true;
    const view = element('span', 'cam-view');
    view.append(tile.image, tile.status);
    const caption = element('span', 'cam-caption');
    caption.append(element('span', 'cam-name', cam.name), tile.time);
    tile.node.append(view, caption);
    tile.node.onclick = () => enlarge(terminal.enlarged ? 0 : cam.id);
    return tile;
}

function updateTile(tile) {
    const waiting = Date.now() - tile.lastFrame > (link.tunnel ? 12000 : 5000);
    tile.time.textContent = clock((Date.now() - tile.startedAt) / 1000);
    tile.status.hidden = !waiting;
    tile.status.textContent = terminal.offline ? 'Keine Verbindung zum Server' : 'Warte auf Bild…';
}

function layout() {
    for (const [id, tile] of tiles) tile.node.hidden = terminal.enlarged !== 0 && terminal.enlarged !== id;
    const visible = terminal.enlarged ? 1 : tiles.size;
    $('cams').style.setProperty('--columns', Math.min(4, Math.ceil(Math.sqrt(visible))) || 1);
    $('cam-count').textContent = tiles.size;
    $('no-cams').hidden = tiles.size > 0;
    $('terminal-back').hidden = !terminal.enlarged;
}

function enlarge(id) {
    terminal.enlarged = id;
    terminal.seen = 0; // die anderen Bilder wurden solange nicht abgeholt
    terminal.request?.abort(); // wartet evtl. noch auf ein Bild der alten Ansicht
    layout();
}

function setCams(cams) {
    // leere Lua-Tabellen kommen als Objekt an
    const list = Array.isArray(cams) ? cams : [];

    for (const [id, tile] of tiles) {
        if (list.some((cam) => cam.id === id)) continue;
        tile.node.remove();
        tiles.delete(id);
        if (terminal.enlarged === id) {
            enlarge(0);
            toast({ text: 'Diese Bodycam wurde beendet.', kind: 'info' });
        }
    }
    for (const cam of list) {
        if (tiles.has(cam.id)) continue;
        const tile = createTile(cam);
        tiles.set(cam.id, tile);
        updateTile(tile);
        $('cams').append(tile.node);
    }
    layout();
}

/** Holt die Bilder aller Bodycams gemeinsam ab, damit das Anfrage-Limit von FiveM reicht. */
async function receiveFrames(token) {
    while (terminal.token === token) {
        const started = performance.now();
        const only = terminal.enlarged;
        const request = terminal.request = new AbortController();
        try {
            const response = await link.request(terminal.api, `/live/${token}/${terminal.seen}/${only}`, { signal: request.signal });
            const body = response.status === 200 ? JSON.parse(await response.text()) : null;
            if (terminal.token !== token || response.status === 410) return;
            terminal.offline = false;

            if (body) {
                for (const [id, frame] of Object.entries(body.frames)) {
                    const tile = tiles.get(Number(id));
                    if (!tile) continue;
                    tile.image.src = frame;
                    tile.image.hidden = false;
                    tile.lastFrame = Date.now();
                    updateTile(tile);
                }
                if (terminal.enlarged === only) terminal.seen = body.seq;
            } else if (response.status !== 204) {
                await sleep(1500);
            }
        } catch (_) {
            if (request.signal.aborted) continue;
            terminal.offline = true;
            await sleep(2000);
        }
        // viele Bodycams gleichzeitig: seltener abholen, damit die Leitung nicht ueberlaeuft
        const pause = Math.max(link.tunnel ? 1000 : 1000 / terminal.fps, only ? 0 : tiles.size * 60);
        await sleep(Math.max(0, pause - (performance.now() - started)));
    }
}

function terminalOpen({ api, token, fps, label, color, cams }) {
    terminalClose();
    Object.assign(terminal, { open: true, api, token, fps });
    $('terminal').style.setProperty('--accent', color);
    $('terminal-label').textContent = label;
    $('terminal').hidden = false;
    setCams(cams);
    receiveFrames(token);
}

function terminalClose() {
    terminal.request?.abort();
    Object.assign(terminal, { open: false, token: null, enlarged: 0, seen: 0, offline: false });
    tiles.clear();
    $('cams').replaceChildren();
    $('terminal').hidden = true;
}

setInterval(() => { for (const tile of tiles.values()) updateTile(tile); }, 1000);

const ALERT_TEXTS = {
    panic: (name) => `PANIK: ${name} ist in Gefahr, bestätige mit [E] um ihm zu helfen`,
    location: (name) => `Meldung 10-28: ${name} hat seinen Standort durchgegeben, bestätige mit [E] um hinzufahren`,
};

function terminalAlert({ kind, name }) {
    const bar = $('terminal-alert');
    bar.hidden = !kind;
    bar.className = kind || '';
    bar.textContent = kind ? ALERT_TEXTS[kind](name) : '';
}

$('terminal-back').onclick = () => enlarge(0);
$('terminal-close').onclick = () => callback('close');
window.addEventListener('keydown', (event) => {
    if (!terminal.open) return;
    if (event.key === 'Escape') {
        if (terminal.enlarged) enlarge(0);
        else callback('close');
    }
    if (event.key.toLowerCase() === 'e' && !event.repeat && !$('terminal-alert').hidden) callback('confirmAlert');
});

// ---------------------------------------------------------------------------

const handlers = {
    connect: ({ api }) => link.check(api),
    tunnelReply: (reply) => link.receive(reply),
    toast,
    beep: ({ volume }) => beep(SOUNDS.panic, volume),
    recordStart,
    recordStop,
    recordLive: ({ active }) => recorder?.setLive(active),
    terminalOpen,
    terminalList: ({ cams }) => setCams(cams),
    terminalAlert,
    terminalClose,
};

window.addEventListener('message', ({ data }) => handlers[data?.action]?.(data));
