// Versand an Discord.
//
// PerformHttpRequest schneidet den Inhalt beim ersten Null-Byte ab (FiveM übergibt ihn als
// C-Text ohne Länge) und bricht nach 5 Sekunden ab. Bilder kommen damit nie an, deshalb
// verschickt Node sie. Die Bilder bleiben bis hierher Base64, weil Binärdaten den Weg von
// Lua nach JavaScript nicht unbeschädigt überstehen.

const https = require('https');

const TIMEOUT = 60000;

/**
 * @param {string} url
 * @param {string} payload Nachricht als JSON
 * @param {{name: string, mime: string, data: string}[]} files data ist Base64
 * @param {(status: number, text: string) => void} cb status 0: keine Antwort, text nennt den Grund
 */
function send(url, payload, files, cb) {
    let finished = false;
    const finish = (status, text) => {
        if (finished) return;
        finished = true;
        setImmediate(() => cb(status, text)); // zurück in den Takt der Resource
    };

    try {
        const boundary = `----photomode${Date.now()}${Math.random().toString(36).slice(2)}`;
        const parts = [Buffer.from(
            `--${boundary}\r\nContent-Disposition: form-data; name="payload_json"\r\n` +
            `Content-Type: application/json\r\n\r\n${payload}\r\n`)];
        Object.values(files || {}).forEach((file, i) => parts.push(
            Buffer.from(
                `--${boundary}\r\nContent-Disposition: form-data; name="files[${i}]"; filename="${file.name}"\r\n` +
                `Content-Type: ${file.mime}\r\n\r\n`),
            Buffer.from(file.data, 'base64'),
            Buffer.from('\r\n')));
        parts.push(Buffer.from(`--${boundary}--\r\n`));
        const body = Buffer.concat(parts);

        const request = https.request(url, {
            method: 'POST',
            agent: false,
            headers: {
                'Content-Type': `multipart/form-data; boundary=${boundary}`,
                'Content-Length': body.length,
                'User-Agent': 'FiveM-Photomode/1.0',
            },
        }, (response) => {
            const chunks = [];
            response.on('data', (chunk) => chunks.push(chunk));
            response.on('end', () => finish(response.statusCode, Buffer.concat(chunks).toString('utf8')));
            response.on('error', (error) => finish(0, error.message));
        });
        const timer = setTimeout(() => request.destroy(new Error('keine Antwort nach 60 Sekunden')), TIMEOUT);
        request.on('close', () => clearTimeout(timer));
        request.on('error', (error) => finish(0, error.code || error.message));
        request.end(body);
    } catch (error) {
        finish(0, error.message);
    }
}

global.exports('sendDiscord', send);
