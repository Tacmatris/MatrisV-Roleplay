// Videos annehmen, zwischenspeichern und zu Discord schicken + Livebild weiterreichen.
//
// Das laeuft in JavaScript, weil PerformHttpRequest in Lua Binaerdaten beim ersten
// Null-Byte abschneidet und Videos damit kaputt bei Discord ankommen wuerden.
//
// Spieler sprechen diese Schnittstelle nur mit einem zufaelligen Token an, das
// server/main.lua nach der Job-Pruefung ausgibt.

const fs = require('fs');
const path = require('path');
const http = require('http');
const https = require('https');
const crypto = require('crypto');

const RESOURCE = GetCurrentResourceName();
const ROOT = path.resolve(GetResourcePath(RESOURCE), 'recordings');

const MB = 1024 * 1024;
const MAX_CHUNK = 3 * MB; // FXServer kappt Anfragen ab 5 MB
const MAX_FRAME = 300 * 1024;
const FRAME_PATTERN = /^data:image\/(webp|jpeg);base64,[A-Za-z0-9+/]+=*$/;
const WEBM_MAGIC = Buffer.from([0x1a, 0x45, 0xdf, 0xa3]);
const LIVE_WAIT_MS = 8000;

const recordings = new Map(); // id -> recording
const uploadTokens = new Map(); // token -> recording
const watchers = new Map(); // token -> { faction, waiter }, ein Eintrag pro offenem Terminal
let frameSeq = 0; // zaehlt alle Livebilder durch, damit ein Terminal nur neue abholt

const log = (text) => console.log(`[${RESOURCE}] ${text}`);
const newToken = () => crypto.randomBytes(24).toString('hex');
const partFile = (dir, part) => path.join(dir, `${String(part).padStart(3, '0')}.webm`);

function writeMeta(recording) {
    fs.writeFileSync(path.join(recording.dir, 'meta.json'), JSON.stringify(recording.meta));
}

// ---------------------------------------------------------------------------
// Schnittstelle fuer server/main.lua
// ---------------------------------------------------------------------------

exports('openRecording', (id, meta, limits) => {
    try {
        const token = newToken();
        const dir = path.join(ROOT, `${meta.started}_${id}_${token.slice(0, 6)}`);
        fs.mkdirSync(dir, { recursive: true });

        const recording = {
            id, token, dir, meta: { ...meta, durations: {} }, limits,
            openedAt: Date.now(),
            lastActivity: Date.now(),
            part: 0, partSize: 0, totalSize: 0,
            closingGrace: 0, // > 0, sobald die Bodycam aus ist
            frame: null, frameSeq: 0,
        };
        writeMeta(recording);
        recordings.set(id, recording);
        uploadTokens.set(token, recording);
        return token;
    } catch (error) {
        log(`Aufnahme-Ordner konnte nicht angelegt werden: ${error.message}`);
        return null;
    }
});

exports('closeRecording', (id, reason) => {
    const recording = recordings.get(id);
    if (!recording || recording.closingGrace) return;

    recording.meta.ended = Math.floor(Date.now() / 1000);
    recording.meta.reason = reason;
    recording.lastActivity = Date.now();
    // Der Spieler laedt noch die letzten Sekunden hoch. Ist er weg, kommt nichts mehr.
    recording.closingGrace = reason === 'disconnect' ? 5000 : 60000;
    recording.frame = null;
});

const isWatched = (faction) => [...watchers.values()].some((watcher) => watcher.faction === faction);

exports('watch', (faction) => {
    const token = newToken();
    watchers.set(token, { faction, waiter: null });
    return token;
});

exports('unwatch', (token) => {
    const watcher = watchers.get(token);
    if (!watcher) return;
    watchers.delete(token);
    if (watcher.waiter) watcher.waiter(410, '');
    if (isWatched(watcher.faction)) return;
    for (const recording of recordings.values()) {
        if (recording.meta.faction === watcher.faction) recording.frame = null;
    }
});

// Beendete Aufnahmen abschliessen, wenn der Spieler sich nicht mehr meldet
setInterval(() => {
    for (const recording of recordings.values()) {
        if (recording.closingGrace && Date.now() - recording.lastActivity > recording.closingGrace) {
            finalize(recording);
        }
    }
}, 2000);

// ---------------------------------------------------------------------------
// HTTP: http://server:port/matris_bodycam/...
// ---------------------------------------------------------------------------

function reply(res, status, body = '') {
    res.writeHead(status, {
        'Content-Type': 'text/plain; charset=utf-8',
        'Access-Control-Allow-Origin': '*',
        'Cache-Control': 'no-store',
    });
    res.send(body);
}

function handleRequest(req, res) {
    const [, action, token, a, b, c] = req.path.split('/');

    if (req.method === 'GET' && action === 'ping') return reply(res, 200, 'bodycam');
    if (req.method === 'GET' && action === 'live') return handleLive(res, token, Number(a), Number(b) || 0);
    if (req.method !== 'POST') return reply(res, 404);

    const recording = uploadTokens.get(token);
    if (!recording) return reply(res, 403);

    if (action === 'upload') {
        req.setDataHandler((data) => handleUpload(res, recording, Number(a), Number(b), Number(c), Buffer.from(data)), 'binary');
    } else if (action === 'frame') {
        req.setDataHandler((data) => handleFrame(res, recording, data));
    } else if (action === 'done') {
        // nur gueltig, wenn der Server die Bodycam wirklich beendet hat
        if (!recording.closingGrace) return reply(res, 409);
        reply(res, 200);
        finalize(recording);
    } else {
        reply(res, 404);
    }
}

SetHttpHandler(handleRequest);

// Dasselbe ueber die Spielverbindung, wenn der HTTP-Port fuer einen Spieler nicht erreichbar ist.
// Auch hier zaehlt nur das Token.
onNet('matris_bodycam:tunnel', (id, method, route, body) => {
    const player = source;
    if (typeof route !== 'string' || typeof body !== 'string') return;
    let status = 200;
    handleRequest({
        method,
        path: route,
        setDataHandler: (handler, mode) => handler(mode === 'binary' ? Buffer.from(body, 'base64') : body),
    }, {
        writeHead: (code) => { status = code; },
        send: (text) => {
            if (text.length > 2000) TriggerLatentClientEvent('matris_bodycam:tunnelReply', player, 250000, id, status, text);
            else emitNet('matris_bodycam:tunnelReply', player, id, status, text);
        },
    });
});

function handleUpload(res, recording, part, offset, duration, data) {
    if (recording.finalized) return reply(res, 403);
    if (![part, offset, duration].every((n) => Number.isSafeInteger(n) && n >= 0)) return reply(res, 400);
    if (data.length === 0 || data.length > MAX_CHUNK) return reply(res, 413);

    // Antwort ging verloren und der Spieler schickt dasselbe Stueck nochmal
    if (part === recording.part && offset + data.length === recording.partSize) return reply(res, 200);

    const isNewPart = part > recording.part && offset === 0;
    if (!isNewPart && !(part === recording.part && offset === recording.partSize)) return reply(res, 409);
    if (isNewPart && !data.subarray(0, 4).equals(WEBM_MAGIC)) return reply(res, 400);

    // Ein manipulierter Client darf weder die Festplatte noch Discord fluten
    const seconds = (Date.now() - recording.openedAt) / 1000;
    const { bitrate, maxPartMB } = recording.limits;
    const sizeBudget = (seconds + 60) * (bitrate / 8) * 3;
    const partBudget = sizeBudget / (maxPartMB * MB) + 5;
    const partSize = (isNewPart ? 0 : recording.partSize) + data.length;
    if (part > partBudget
        || partSize > maxPartMB * MB
        || recording.totalSize + data.length > sizeBudget) return reply(res, 413);

    try {
        fs.appendFileSync(partFile(recording.dir, part), data);
        recording.meta.durations[part] = Math.min(duration, seconds * 1000 + 5000);
        writeMeta(recording);
    } catch (error) {
        log(`Video konnte nicht gespeichert werden: ${error.message}`);
        return reply(res, 500);
    }

    recording.part = part;
    recording.partSize = partSize;
    recording.totalSize += data.length;
    recording.lastActivity = Date.now();
    reply(res, 200);
}

function handleFrame(res, recording, frame) {
    const { faction } = recording.meta;
    if (recording.closingGrace || !isWatched(faction)) return reply(res, 204);
    if (typeof frame !== 'string' || frame.length > MAX_FRAME || !FRAME_PATTERN.test(frame)) return reply(res, 400);

    recording.frame = frame;
    recording.frameSeq = ++frameSeq;
    for (const watcher of watchers.values()) {
        if (watcher.waiter && watcher.faction === faction && (!watcher.only || watcher.only === recording.id)) {
            watcher.waiter(200, newFrames(watcher, watcher.seen));
        }
    }
    reply(res, 204);
}

/** Alle neuen Bilder der Fraktion in einer Antwort, oder '' wenn es keine gibt. */
function newFrames({ faction, only }, seen) {
    const frames = {};
    for (const { id, meta, frame, frameSeq: seq } of recordings.values()) {
        if (frame && meta.faction === faction && seq > seen && (!only || only === id)) frames[id] = frame;
    }
    return Object.keys(frames).length ? JSON.stringify({ seq: frameSeq, frames }) : '';
}

// Antwortet sofort, wenn es neuere Bilder gibt, sonst sobald eins ankommt.
// only = nur diese Bodycam (Grossansicht), 0 = alle
function handleLive(res, token, seen, only) {
    const watcher = watchers.get(token);
    if (!watcher) return reply(res, 410);
    if (watcher.waiter) watcher.waiter(204, '');

    watcher.only = only;
    watcher.seen = seen;
    const body = newFrames(watcher, seen);
    if (body) return reply(res, 200, body);

    const timer = setTimeout(() => watcher.waiter(204, ''), LIVE_WAIT_MS);
    watcher.waiter = (status, text) => {
        clearTimeout(timer);
        watcher.waiter = null;
        reply(res, status, text);
    };
}

// ---------------------------------------------------------------------------
// Archivierung bei Discord
// ---------------------------------------------------------------------------

let archiveQueue = Promise.resolve();

function finalize(recording) {
    if (recording.finalized) return;
    recording.finalized = true;
    recordings.delete(recording.id);
    uploadTokens.delete(recording.token);
    writeMeta(recording);
    queueArchive(recording.dir, recording.meta, true);
}

let webhooks = {}; // aus config_webhooks.lua: { police = 'https://...', default = '...' }
exports('setWebhooks', (list) => { webhooks = list; });

// Eintraege in der server.cfg gelten weiter, wenn in config_webhooks.lua nichts steht
function webhookFor(faction) {
    return webhooks[faction] || webhooks.default || GetConvar(`matris_bodycam_webhook_${faction}`, '') || GetConvar('matris_bodycam_webhook', '');
}

function queueArchive(dir, meta, notifyPlayer) {
    const webhook = webhookFor(meta.faction);

    archiveQueue = archiveQueue.then(async () => {
        let ok = false;
        try {
            ok = await archive(dir, meta, webhook);
            log(`Aufnahme von ${meta.name} (${meta.short}) liegt bei Discord.`);
        } catch (error) {
            log(`Video von ${meta.name} (${meta.short}) nicht archiviert: ${error.message}`);
            log(`Es liegt weiter in ${dir} und wird beim naechsten Start der Resource erneut gesendet.`);
        }
        // Events nach Node-I/O nur ueber einen FiveM-Timer ausloesen, sonst fehlt der Resource-Kontext
        if (notifyPlayer) setTimeout(() => emit('matris_bodycam:archived', meta.player, ok), 0);
    });
}

async function archive(dir, meta, webhook) {
    const files = fs.readdirSync(dir).filter((name) => /^\d+\.webm$/.test(name)).sort();
    if (files.length === 0 && !meta.sent) {
        removeDir(dir);
        throw new Error('Es kam kein Video vom Spieler an. Meldungen des Spielers stehen weiter oben oder in seiner F8-Konsole.');
    }
    if (files.length > 0 && !webhook) {
        throw new Error(`Kein Webhook gesetzt. Bitte in config_webhooks.lua bei ${meta.faction} eintragen`);
    }

    // sent wird mitgespeichert, damit nach einem Neustart nichts doppelt gesendet wird
    meta.sent = meta.sent || 0;
    const total = meta.sent + files.length;
    for (const name of files) {
        const file = path.join(dir, name);
        const duration = (meta.durations || {})[parseInt(name, 10)] || 0;
        const video = setWebmDuration(fs.readFileSync(file), duration);
        await sendToDiscord(webhook, buildMessage(meta, meta.sent + 1, total), video);
        meta.sent++;
        fs.unlinkSync(file);
        fs.writeFileSync(path.join(dir, 'meta.json'), JSON.stringify(meta));
    }

    removeDir(dir);
    return true;
}

function removeDir(dir) {
    for (const name of fs.readdirSync(dir)) fs.unlinkSync(path.join(dir, name));
    fs.rmdirSync(dir);
}

const END_REASONS = {
    manual: 'Vom Träger beendet',
    job: 'Job gewechselt oder außer Dienst',
    item: 'Bodycam abgegeben',
    limit: 'Maximale Dauer erreicht',
    disconnect: 'Verbindung getrennt',
};

function buildMessage(meta, part, total) {
    const ended = meta.ended || meta.started;
    const minutes = Math.floor((ended - meta.started) / 60);
    const seconds = (ended - meta.started) % 60;
    const suffix = total > 1 ? `_teil${part}` : '';
    const safeName = meta.name.normalize('NFKD').replace(/[\u0300-\u036f]/g, '').replace(/[^A-Za-z0-9]+/g, '_').replace(/^_+|_+$/g, '') || 'unbekannt';

    return {
        filename: `bodycam_${meta.faction}_${safeName}_${meta.started}${suffix}.webm`,
        payload: {
            username: `Bodycam ${meta.short}`,
            allowed_mentions: { parse: [] },
            embeds: [{
                title: total > 1 ? `Bodycam-Aufnahme · Teil ${part}/${total}` : 'Bodycam-Aufnahme',
                color: parseInt(meta.color.replace('#', ''), 16),
                fields: [
                    { name: 'Name', value: meta.name.slice(0, 200), inline: true },
                    { name: 'Fraktion', value: meta.label, inline: true },
                    { name: 'Dauer', value: `${minutes}:${String(seconds).padStart(2, '0')} min`, inline: true },
                    { name: 'Beginn', value: `<t:${meta.started}:F>`, inline: true },
                    { name: 'Ende', value: END_REASONS[meta.reason] || 'Server-Neustart', inline: true },
                ],
            }],
        },
    };
}

const sleep = (ms) => new Promise((resolve) => setTimeout(resolve, ms));

async function sendToDiscord(webhook, message, video) {
    const boundary = `----bodycam${crypto.randomBytes(12).toString('hex')}`;
    const body = Buffer.concat([
        Buffer.from(
            `--${boundary}\r\nContent-Disposition: form-data; name="payload_json"\r\nContent-Type: application/json\r\n\r\n`
            + `${JSON.stringify(message.payload)}\r\n`
            + `--${boundary}\r\nContent-Disposition: form-data; name="files[0]"; filename="${message.filename}"\r\nContent-Type: video/webm\r\n\r\n`),
        video,
        Buffer.from(`\r\n--${boundary}--\r\n`),
    ]);

    let lastError;
    for (let attempt = 1; attempt <= 5; attempt++) {
        try {
            const { status, text } = await discord('POST', webhook, body, `multipart/form-data; boundary=${boundary}`);
            if (status >= 200 && status < 300) return;

            // Foren-Kanaele verlangen einen Titel fuer den neuen Beitrag
            if (status === 400 && text.includes('220001') && !message.payload.thread_name) {
                message.payload.thread_name = message.filename.replace('.webm', '');
                return sendToDiscord(webhook, message, video);
            }

            lastError = new Error(`Discord antwortet mit HTTP ${status}: ${text.slice(0, 200)}`);
            if (status === 413) {
                lastError.message += ' (Video zu gross, Config.Recording.maxPartMB verkleinern)';
                throw Object.assign(lastError, { permanent: true });
            }
            if (status === 429) {
                let wait = 5;
                try { wait = Number(JSON.parse(text).retry_after) || wait; } catch (_) { /* kein JSON */ }
                await sleep(wait * 1000 + 250);
                continue;
            }
            if (status < 500) throw Object.assign(lastError, { permanent: true });
        } catch (error) {
            if (error.permanent) throw error;
            lastError = error;
        }
        await sleep(attempt * 2000);
    }
    throw lastError;
}

function discord(method, target, body = '', contentType = 'application/json') {
    return new Promise((resolve, reject) => {
        const url = new URL(target);
        if (method === 'POST') url.searchParams.set('wait', 'true');
        const request = (url.protocol === 'http:' ? http : https).request(url, {
            method,
            headers: { 'Content-Type': contentType, 'Content-Length': Buffer.byteLength(body) },
            timeout: 60000,
        }, (response) => {
            const chunks = [];
            response.on('data', (chunk) => chunks.push(chunk));
            response.on('end', () => resolve({ status: response.statusCode, text: Buffer.concat(chunks).toString() }));
            response.on('error', reject);
        });
        request.on('timeout', () => request.destroy(new Error('Discord antwortet nicht')));
        request.on('error', reject);
        request.end(body);
    });
}

// ---------------------------------------------------------------------------
// Webhooks pruefen: beim Start (ohne Nachricht) und mit "bodycamtest" in der Serverkonsole
// ---------------------------------------------------------------------------

function explain(status, text) {
    if (status === 401 || status === 404) return 'Diesen Webhook gibt es nicht (mehr). Bitte in Discord neu erstellen und die URL komplett kopieren.';
    if (status === 429) return 'Discord bremst gerade (zu viele Anfragen). Spaeter nochmal versuchen.';
    return `Discord antwortet mit HTTP ${status}: ${text.slice(0, 200)}`;
}

async function checkWebhook(faction, sendMessage) {
    const webhook = webhookFor(faction);
    if (!webhook) {
        log(`^3${faction}: Kein Webhook. Aufnahmen bleiben auf dem Server liegen, bis einer in config_webhooks.lua steht.^0`);
        return;
    }
    try {
        const send = (extra) => discord('POST', webhook, JSON.stringify({ content: `Bodycam-Test (${faction}): Der Webhook funktioniert.`, ...extra }));
        let { status, text } = await (sendMessage ? send() : discord('GET', webhook));
        if (status === 400 && text.includes('220001')) ({ status, text } = await send({ thread_name: 'Bodycam-Test' }));
        if (status >= 200 && status < 300) log(`^2${faction}: Webhook in Ordnung${sendMessage ? ', Testnachricht gesendet' : ''}.^0`);
        else log(`^1${faction}: ${explain(status, text)}^0`);
    } catch (error) {
        log(error.code === 'ERR_INVALID_URL'
            ? `^1${faction}: Der Webhook ist keine gueltige Adresse.^0`
            : `^1${faction}: Der Server erreicht Discord nicht (${error.code || error.message}). Firewall oder DNS des Servers pruefen.^0`);
    }
}

let knownFactions = [];
exports('checkWebhooks', async (factions) => {
    knownFactions = factions;
    for (const faction of factions) await checkWebhook(faction, false);
});

RegisterCommand('bodycamtest', async (player, args) => {
    if (player > 0) return; // nur in der Serverkonsole
    for (const faction of args[0] ? [args[0]] : knownFactions) await checkWebhook(faction, true);
}, true);

// ---------------------------------------------------------------------------
// WebM: Der Recorder im Browser schreibt keine Laenge in die Datei. Ohne sie
// zeigen Player keine Dauer an. Hier wird sie im Info-Block nachgetragen.
// ---------------------------------------------------------------------------

function setWebmDuration(file, durationMs) {
    const start = file.subarray(0, 4096).indexOf(Buffer.from([0x15, 0x49, 0xa9, 0x66]));
    if (!durationMs || start < 0) return file;

    const sizeAt = start + 4;
    const sizeLength = Math.clz32(file[sizeAt]) - 23; // Laenge steckt in den fuehrenden Null-Bits
    if (sizeLength < 1 || sizeLength > 4) return file;
    let size = file[sizeAt] & (0xff >> sizeLength);
    for (let i = 1; i < sizeLength; i++) size = size * 256 + file[sizeAt + i];

    const infoAt = sizeAt + sizeLength;
    const info = file.subarray(infoAt, infoAt + size);

    const value = Buffer.alloc(8);
    value.writeDoubleBE(durationMs); // Einheit ist 1 ms, der Standard bei WebM

    const existing = info.indexOf(Buffer.from([0x44, 0x89, 0x88]));
    if (existing >= 0) {
        value.copy(info, existing + 3);
        return file;
    }

    const newInfo = Buffer.concat([info, Buffer.from([0x44, 0x89, 0x88]), value]);
    const newSize = Buffer.alloc(4);
    newSize.writeUInt32BE(0x10000000 + newInfo.length);
    return Buffer.concat([file.subarray(0, sizeAt), newSize, newInfo, file.subarray(infoAt + size)]);
}

// ---------------------------------------------------------------------------
// Nach einem Neustart: liegengebliebene Aufnahmen nachreichen
// ---------------------------------------------------------------------------

setTimeout(() => {
    if (!fs.existsSync(ROOT)) return;
    const active = new Set([...recordings.values()].map((recording) => recording.dir));

    for (const name of fs.readdirSync(ROOT)) {
        const dir = path.join(ROOT, name);
        if (active.has(dir)) continue;
        try {
            const meta = JSON.parse(fs.readFileSync(path.join(dir, 'meta.json'), 'utf8'));
            if (!meta.ended) meta.ended = Math.floor(fs.statSync(path.join(dir, 'meta.json')).mtimeMs / 1000);
            log(`Reiche Aufnahme von ${meta.name} (${meta.short}) nach.`);
            queueArchive(dir, meta, false);
        } catch (error) {
            log(`Ordner ${dir} ist beschaedigt und wird uebersprungen: ${error.message}`);
        }
    }
}, 5000);
