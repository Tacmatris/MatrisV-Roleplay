/* Verbindung zu Lua.
   T.api(aktion, daten)    -> Server (server/router.lua), immer { ok, ... }
   T.client(aktion, daten) -> Client-Skript (client/bridge.lua)
   Im Browser antwortet nichts, dann gilt jede Aktion als gelungen (Prototyp). */
(() => {
  const post = async (endpoint, body) => {
    try {
      const r = await fetch(`https://${window.GetParentResourceName()}/${endpoint}`, { method: 'POST', headers: { 'Content-Type': 'application/json; charset=UTF-8' }, body: JSON.stringify(body) });
      return await r.json();
    } catch { return { ok: false, message: 'Keine Antwort vom Server. Versuch es gleich noch einmal.' }; }
  };
  T.api = async (action, payload = {}) => {
    if (!T.inGame) return { ok: true, demo: true };
    const r = await post('request', { action, payload });
    // Modul noch nicht an ESX angebunden: im Demo-Modus nur lokal ausführen
    if (r.code === 'not_connected') return T.config.demo ? { ok: true, demo: true } : { ok: false, message: 'Diese Funktion ist noch nicht mit dem Server verbunden.' };
    return r;
  };
  T.client = async (action, payload = {}) => T.inGame ? post('client', { action, payload }) : { ok: true, demo: true };
  // Aktion ausführen und Fehler direkt anzeigen. Gibt null zurück, wenn sie fehlschlug.
  T.run = async (action, payload, done) => {
    const r = await T.api(action, payload);
    if (!r.ok) { T.toast(r.message || 'Das hat nicht geklappt.', 'bad'); return null; }
    if (done) T.toast(done);
    return r;
  };
  T.waypoint = (x, y, label) => { T.client('waypoint', { x, y }); T.data.waypoint = { x, y, label }; T.emit('waypoint'); T.toast(`Wegpunkt gesetzt: ${label}`, 'nav'); };
})();
