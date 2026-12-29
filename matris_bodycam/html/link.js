// Verbindung zum Server. Normal per HTTP. Ist der HTTP-Port fuer den Spieler nicht
// erreichbar, laeuft alles ueber die Spielverbindung ("Tunnel", siehe client/main.lua).
// Die ist viel langsamer, deshalb sind Video und Livebild dann kleiner.

const sleep = (ms) => new Promise((resolve) => setTimeout(resolve, ms));

const link = {
    tunnel: false,
    checking: null,
    lastId: 0,
    waiting: new Map(), // id -> resolve
    queue: Promise.resolve(),

    /** Prueft einmal, ob der Server per HTTP antwortet. */
    check(api) {
        this.checking = this.checking || (async () => {
            for (let attempt = 1; attempt <= 3; attempt++) {
                try {
                    const response = await fetch(`${api}/ping`, { signal: AbortSignal.timeout(4000) });
                    if (response.status === 429 || (await response.text()) === 'bodycam') return;
                } catch (_) { /* nicht erreichbar */ }
                await sleep(500);
            }
            this.useTunnel('Server per HTTP nicht erreichbar');
        })();
        return this.checking;
    },

    useTunnel(reason) {
        if (this.tunnel) return;
        this.tunnel = true;
        report(`${reason}. Uebertragung laeuft jetzt ueber die Spielverbindung.`);
    },

    /** @returns {Promise<{status: number, text: () => Promise<string>}>} */
    async request(api, path, { method = 'GET', body = '', signal } = {}) {
        await this.check(api);
        if (!this.tunnel) {
            // als ArrayBuffer/Text ohne eigene Header: so entsteht keine Preflight-Anfrage
            const data = body instanceof Blob ? await body.arrayBuffer() : body;
            return fetch(api + path, method === 'GET' ? { signal } : { method, body: data, signal });
        }
        if (method === 'GET') return this.send(method, path, '', signal);

        // nacheinander, damit das Paket-Limit von FiveM nie erreicht wird
        const data = body instanceof Blob ? await toBase64(body) : body;
        const result = this.queue.then(() => this.send(method, path, data, signal));
        this.queue = result.catch(() => {});
        return result;
    },

    send(method, path, body, signal) {
        const id = ++this.lastId;
        return new Promise((resolve, reject) => {
            const finish = (action, value) => {
                clearTimeout(timer);
                this.waiting.delete(id);
                action(value);
            };
            const timer = setTimeout(() => finish(reject, new Error('Keine Antwort')), 30000 + body.length / 20);
            signal?.addEventListener('abort', () => finish(reject, new Error('Abgebrochen')), { once: true });
            this.waiting.set(id, (reply) => finish(resolve, reply));
            callback('tunnel', { id, method, path, body });
        });
    },

    receive({ id, status, body }) {
        this.waiting.get(id)?.({ status, text: async () => body });
    },
};

async function toBase64(blob) {
    const reader = new FileReader();
    await new Promise((resolve, reject) => {
        reader.onload = resolve;
        reader.onerror = reject;
        reader.readAsDataURL(blob);
    });
    return reader.result.slice(reader.result.indexOf(',') + 1);
}

/** Probleme landen in der F8-Konsole und in der Serverkonsole. */
function report(text) {
    console.error(`[bodycam] ${text}`);
    callback('problem', { text });
}
