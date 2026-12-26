/* Verbindung zu Lua.
   T.api(aktion, daten)    -> Server (server/router.lua), immer { ok, ... }
   T.client(aktion, daten) -> Client-Skript (client/bridge.lua)
   Im Browser antwortet demo/server.js. Schickt der Server Daten mit, übernimmt T.run sie sofort. */
(() => {
  const post = async (endpoint, body) => {
    try {
      const r = await fetch(`https://${window.GetParentResourceName()}/${endpoint}`, { method: 'POST', headers: { 'Content-Type': 'application/json; charset=UTF-8' }, body: JSON.stringify(body) });
      return T.tidy(await r.json());
    } catch { return { ok: false, message: 'Keine Antwort vom Server. Versuch es gleich noch einmal.' }; }
  };
  T.post = post;
  T.api = async (action, payload = {}) => {
    if (!T.inGame) return { ok: true, demo: true, ...(T.demo?.[action]?.(payload) || {}) };
    const r = await post('request', { action, payload });
    if (r.code === 'not_connected') return { ok: false, message: 'Diese Funktion gibt es auf diesem Server nicht.' };
    return r;
  };
  T.client = async (action, payload = {}) => T.inGame ? post('client', { action, payload }) : { ok: true, demo: true };
  // Aktion ausführen und Fehler direkt anzeigen. Gibt null zurück, wenn sie fehlschlug.
  T.run = async (action, payload, done) => {
    const r = await T.api(action, payload);
    if (!r.ok) { T.toast(r.message || 'Das hat nicht geklappt.', 'bad'); return null; }
    if (r.data) T.mergeData(r.data);
    if (done) T.toast(done);
    return r;
  };
  T.waypoint = (x, y, label) => { T.client('waypoint', { x, y }); T.data.waypoint = { x, y, label }; T.emit('waypoint'); T.toast(`Wegpunkt gesetzt: ${label}`, 'nav'); };
})();
