// Nimmt das Spielbild auf, laedt es laufend zum Server hoch und liefert das Livebild.

const CHUNK_MS = 4000; // so viel geht bei einem Absturz hoechstens verloren
const MAX_CHUNK = 2 * 1024 * 1024;
const TUNNEL_LIMITS = { recording: { bitrate: 250000 }, live: { fps: 0.5, quality: 0.35 } }; // siehe link.js

const logo = new Image();
logo.src = 'logo.png';

/** z.B. "2028-09-06 23:41:47 +0200" */
function timestamp() {
    const now = new Date();
    const pad = (n) => String(n).padStart(2, '0');
    const offset = -now.getTimezoneOffset();
    const zone = `${offset < 0 ? '-' : '+'}${pad(Math.floor(Math.abs(offset) / 60))}${pad(Math.abs(offset) % 60)}`;
    return `${now.getFullYear()}-${pad(now.getMonth() + 1)}-${pad(now.getDate())} `
        + `${pad(now.getHours())}:${pad(now.getMinutes())}:${pad(now.getSeconds())} ${zone}`;
}

/** z.B. "LSPD - Sergeant Müller, Max" */
const officerLine = ({ short, rank, name }) => `${rank ? `${short} - ${rank}` : short} ${name}`;

/** Zeichnet das Spielbild (ohne UI) auf ein WebGL-Canvas. */
class GameView {
    constructor(width, height) {
        this.canvas = document.createElement('canvas');
        this.canvas.width = width;
        this.canvas.height = height;
        const gl = this.gl = this.canvas.getContext('webgl2', { alpha: false, antialias: false, depth: false });
        if (!gl) throw new Error('WebGL2 ist nicht verfuegbar');

        // Neuere FiveM-Clients stellen das Spielbild ueber diese Konstante bereit,
        // aeltere ueber eine feste Abfolge von Textur-Einstellungen (wie screenshot-basic).
        // Beide liefern das Bild gegensaetzlich gespiegelt.
        const modern = gl.CFX_BIND_GAME_VIEW !== undefined;

        gl.bindTexture(gl.TEXTURE_2D, gl.createTexture());
        gl.texImage2D(gl.TEXTURE_2D, 0, gl.RGBA, 1, 1, 0, gl.RGBA, gl.UNSIGNED_BYTE, new Uint8Array([0, 0, 255, 255]));
        const set = (name, value) => gl.texParameterf(gl.TEXTURE_2D, name, value);
        set(gl.TEXTURE_MAG_FILTER, gl.LINEAR);
        set(gl.TEXTURE_MIN_FILTER, gl.LINEAR);
        set(gl.TEXTURE_WRAP_S, gl.CLAMP_TO_EDGE);
        if (modern) {
            set(gl.TEXTURE_WRAP_T, gl.CFX_BIND_GAME_VIEW);
        } else {
            set(gl.TEXTURE_WRAP_T, gl.CLAMP_TO_EDGE);
            set(gl.TEXTURE_WRAP_T, gl.MIRRORED_REPEAT);
            set(gl.TEXTURE_WRAP_T, gl.REPEAT);
        }
        set(gl.TEXTURE_WRAP_T, gl.CLAMP_TO_EDGE);

        const program = gl.createProgram();
        const shader = (type, source) => {
            const s = gl.createShader(type);
            gl.shaderSource(s, source);
            gl.compileShader(s);
            gl.attachShader(program, s);
        };
        shader(gl.VERTEX_SHADER, `
            attribute vec2 position;
            varying vec2 uv;
            void main() {
                uv = position * 0.5 + 0.5;
                ${modern ? 'uv.y = 1.0 - uv.y;' : ''}
                gl_Position = vec4(position, 0.0, 1.0);
            }`);
        shader(gl.FRAGMENT_SHADER, `
            precision mediump float;
            varying vec2 uv;
            uniform sampler2D game;
            void main() { gl_FragColor = vec4(texture2D(game, uv).rgb, 1.0); }`);
        gl.linkProgram(program);
        gl.useProgram(program);

        gl.bindBuffer(gl.ARRAY_BUFFER, gl.createBuffer());
        gl.bufferData(gl.ARRAY_BUFFER, new Float32Array([-1, -1, 1, -1, -1, 1, 1, 1]), gl.STATIC_DRAW);
        const position = gl.getAttribLocation(program, 'position');
        gl.enableVertexAttribArray(position);
        gl.vertexAttribPointer(position, 2, gl.FLOAT, false, 0, 0);
        gl.viewport(0, 0, width, height);
    }

    draw() { this.gl.drawArrays(this.gl.TRIANGLE_STRIP, 0, 4); }

    destroy() { this.gl.getExtension('WEBGL_lose_context')?.loseContext(); }
}

class BodycamRecorder {
    constructor(options) {
        this.options = options;
        this.running = true;
        this.part = 0;
        this.uploads = Promise.resolve();
        this.failedPart = 0;

        const { height, fps } = options.recording;
        const even = (n) => Math.round(n / 2) * 2;
        const ratio = window.innerWidth / window.innerHeight;
        this.canvas = document.createElement('canvas');
        this.canvas.height = even(height);
        this.canvas.width = even(height * ratio);
        this.context = this.canvas.getContext('2d', { alpha: false });

        this.liveCanvas = document.createElement('canvas');
        this.liveCanvas.height = options.live.height;
        this.liveCanvas.width = Math.round(options.live.height * ratio);

        this.view = new GameView(this.canvas.width, this.canvas.height);
        this.draw();
        this.timer = setInterval(() => this.draw(), 1000 / fps);
        this.stream = this.canvas.captureStream(fps);
        if (link.tunnel) this.slowDown();
        this.startPart();
    }

    /** Ueber die Spielverbindung passt nur ein kleineres Video. */
    slowDown() {
        const { recording, live } = this.options;
        this.slow = true;
        this.options = {
            ...this.options,
            recording: { ...recording, bitrate: Math.min(recording.bitrate, TUNNEL_LIMITS.recording.bitrate) },
            live: { ...live, ...TUNNEL_LIMITS.live },
        };
        if (this.currentPart) this.rotate(this.currentPart);
    }

    draw() {
        const { canvas, context: c, options } = this;
        this.view.draw();
        c.drawImage(this.view.canvas, 0, 0);

        // gleiche Angaben wie in der Anzeige des Spielers, fest ins Video geschrieben
        const size = Math.round(canvas.height / 28);
        const lines = ['AVION BODYCAM', officerLine(options).toUpperCase(), timestamp()];
        if (logo.naturalWidth) c.drawImage(logo, size * 0.8, size * 0.8, size * 3.6, size * 3.6);
        c.font = `600 ${size}px "Bodycam Mono", Consolas, monospace`;
        c.textBaseline = 'top';
        c.shadowColor = '#000';
        c.shadowBlur = 4;
        c.fillStyle = '#fff';
        lines.forEach((line, i) => c.fillText(line, size * 5, size * (0.8 + i * 1.25)));
        c.shadowBlur = 0;
    }

    // Jeder Teil ist ein eigenstaendig abspielbares Video. Ein neuer beginnt,
    // bevor der alte zu gross fuer Discord wird.
    startPart() {
        const part = { number: ++this.part, size: 0, started: performance.now(), rotated: false };
        const { bitrate, maxPartMB } = this.options.recording;
        const limit = maxPartMB * 1024 * 1024 - 64 * 1024; // Reserve fuer den Discord-Text

        const type = ['video/webm;codecs=vp8', 'video/webm'].find((t) => MediaRecorder.isTypeSupported(t));
        const recorder = new MediaRecorder(this.stream, { mimeType: type, videoBitsPerSecond: bitrate });
        this.recorder = recorder;

        recorder.ondataavailable = ({ data }) => {
            if (!data.size) return;
            const duration = Math.round(performance.now() - part.started);
            for (let at = 0; at < data.size; at += MAX_CHUNK) {
                this.queueUpload(part.number, part.size + at, duration, data.slice(at, at + MAX_CHUNK));
            }
            part.size += data.size;

            const reserve = Math.max(data.size, bitrate / 8 * (CHUNK_MS / 1000)) * 2.5;
            if (part.size + reserve > limit) this.rotate(part);
        };
        recorder.onerror = ({ error }) => report(`Aufnahmefehler: ${error?.message || 'unbekannt'}`);
        setTimeout(() => {
            if (this.running && this.currentPart === part && !part.size) report('Die Aufnahme liefert keine Bilddaten.');
        }, CHUNK_MS * 3);
        recorder.onstop = () => {
            if (this.running) return;
            this.uploads = this.uploads.then(() => this.sendDone());
        };
        recorder.start(CHUNK_MS);
        this.currentPart = part;
    }

    rotate(part) {
        if (!this.running || part.rotated) return;
        part.rotated = true;
        this.recorder.stop();
        this.startPart();
    }

    queueUpload(part, offset, duration, blob) {
        this.uploads = this.uploads.then(async () => {
            if (this.failedPart === part) return; // Luecke im Video, der Rest waere unbrauchbar
            await link.check(this.options.api);
            if (link.tunnel && !this.slow) this.slowDown();
            for (let attempt = 1; attempt <= 6; attempt++) {
                try {
                    const status = (await this.post(`upload`, `/${part}/${offset}/${duration}`, blob)).status;
                    if (status === 200) return;
                    if (status !== 429 && link.tunnel) break;
                    if (status !== 429 && attempt >= 2) link.useTunnel(`Upload abgelehnt (HTTP ${status})`);
                } catch (_) { // Netzwerkfehler: nochmal versuchen
                    if (attempt >= 2) link.useTunnel('Upload per HTTP abgebrochen');
                }
                if (link.tunnel && !this.slow) this.slowDown();
                await sleep(attempt * 1000);
            }
            this.failedPart = part;
            report(`Upload von Teil ${part} fehlgeschlagen.`);
            if (this.currentPart.number === part) this.rotate(this.currentPart);
        });
    }

    /** Klappt es nicht, schliesst der Server die Aufnahme nach einer Minute selbst ab. */
    async sendDone() {
        for (let attempt = 1; attempt <= 6; attempt++) {
            try {
                const { status } = await this.post('done');
                if (status !== 429 && status < 500) return;
            } catch (_) { /* Netzwerkfehler: nochmal versuchen */ }
            await sleep(attempt * 1000);
        }
    }

    post(action, suffix = '', body = '') {
        return link.request(this.options.api, `/${action}/${this.options.token}${suffix}`, { method: 'POST', body });
    }

    setLive(active) {
        if (this.live === active) return;
        this.live = active;
        if (active && !this.liveLoop) this.liveLoop = this.sendFrames().finally(() => { this.liveLoop = null; });
    }

    async sendFrames() {
        const context = this.liveCanvas.getContext('2d', { alpha: false });
        while (this.running && this.live) {
            const started = performance.now();
            const { fps, quality } = this.options.live;
            context.drawImage(this.canvas, 0, 0, this.liveCanvas.width, this.liveCanvas.height);
            try {
                // erst nach der Antwort kommt das naechste Bild, so staut sich nichts
                const { status } = await this.post('frame', '', this.liveCanvas.toDataURL('image/webp', quality));
                if (status === 429) await sleep(3000); // Limit erreicht: das Video geht vor
            } catch (_) {
                await sleep(1000);
            }
            await sleep(Math.max(0, 1000 / fps - (performance.now() - started)));
        }
    }

    stop() {
        if (!this.running) return;
        this.running = false;
        clearInterval(this.timer);
        this.recorder.stop(); // laedt den Rest hoch und meldet danach "done"
        this.stream.getTracks().forEach((track) => track.stop());
        this.view.destroy();
    }
}
