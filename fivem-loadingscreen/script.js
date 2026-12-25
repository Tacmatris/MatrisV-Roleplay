/* =========================================================
   KONFIGURATION
========================================================= */

// Bilder der Diashow (Dateien in den Ordner "images/" legen)
const IMAGES = [
    'images/1.jpg',
    'images/2.jpg',
    'images/3.jpg',
    // weitere Bilder hier hinzufügen, z. B.:
    // 'images/4.png',
];

// Intro-Video: wird in dieser Reihenfolge versucht (erstes, das der
// Browser abspielen kann, gewinnt)
const VIDEO_SOURCES = [
    { url: 'video/intro.webm', type: 'video/webm',
      codecs: 'video/webm; codecs="vp9, opus"' },
    { url: 'video/intro.mp4',  type: 'video/mp4',
      codecs: 'video/mp4; codecs="avc1.64001f, mp4a.40.2"' },
];

// Musikdatei
const MUSIC_URL = 'audio/music.mp3';

// Wie lange jedes Bild sichtbar bleibt (ms)
const SLIDE_DURATION = 6000;

// Lautstärke der Hintergrundmusik (0.0 - 1.0)
const MUSIC_VOLUME = 0.25;

// Wie sanft die Musik eingeblendet / am Ende ausgeblendet wird (ms)
const MUSIC_FADE_IN = 1500;
const MUSIC_FADE_OUT = 600;

// Lautstärke des Intro-Videos (0.0 - 1.0)
const VIDEO_VOLUME = 1.0;

// Sicherheitshinweis: wie lange er VOLLSTÄNDIG sichtbar bleibt (ms)
const DISCLAIMER_DURATION = 2000;

// Mindestzeit, die Musik + Diashow nach dem Sicherheitshinweis laufen, bevor
// der Ladebildschirm schließen darf - auch wenn das Spiel schon geladen ist (ms)
const MIN_SLIDESHOW_TIME = 12000;

// Dauer der Überblendungen (ms) - muss zu den CSS-Transitions passen
const VIDEO_FADE_MS = 600;       // #video-screen
const DISCLAIMER_FADE_MS = 1000; // #intro-screen

// Zeitlimits fürs Video (ms)
const MEDIA_LOAD_TIMEOUT = 8000;   // Datei komplett in den Speicher laden
const VIDEO_START_TIMEOUT = 6000;  // bis das Bild wirklich läuft
const VIDEO_TOTAL_TIMEOUT = 25000; // Obergrenze für das gesamte Intro-Video
const VIDEO_END_BUFFER = 2500;     // Puffer über die echte Videolänge hinaus


/* =========================================================
   DEBUG-ANZEIGE
   Mit der Taste "D" ein-/ausblenden. Zeigt, was Video und Musik
   gerade machen - hilfreich, falls im Spiel etwas nicht klappt.
========================================================= */
const debugBox = document.createElement('pre');
debugBox.id = 'debug-log';
document.body.appendChild(debugBox);

function log(msg) {
    const t = (performance.now() / 1000).toFixed(1).padStart(5);
    debugBox.textContent += `[${t}s] ${msg}\n`;
    debugBox.scrollTop = debugBox.scrollHeight;
    if (window.console) console.log('[loadingscreen]', msg);
}

window.addEventListener('error', (e) => log('JS-FEHLER: ' + e.message));
window.addEventListener('unhandledrejection', (e) =>
    log('PROMISE-FEHLER: ' + (e.reason && e.reason.message || e.reason)));


/* =========================================================
   MEDIEN VOLLSTÄNDIG LADEN
   FiveMs interner Browser kann Dateien teils nur "am Stück" liefern
   (ohne Teil-Abrufe / Range-Requests). Direktes Streaming bricht dann
   ab oder startet gar nicht - das war die Ursache für Schwarzbild und
   plötzlich endende Musik. Darum wird jede Datei erst komplett in den
   Speicher geladen und dann aus dem Speicher abgespielt.
========================================================= */
function fetchBuffer(url, timeoutMs) {
    return new Promise((resolve, reject) => {
        let finished = false;
        const done = (fn, v) => { if (!finished) { finished = true; clearTimeout(timer); fn(v); } };
        const timer = setTimeout(() => done(reject, new Error('Zeitüberschreitung')), timeoutMs);

        // 1) XHR (funktioniert auch mit Spezial-Schemas, wo fetch scheitert)
        const viaFetch = () => {
            if (typeof fetch !== 'function') return done(reject, new Error('kein fetch'));
            fetch(url)
                .then((r) => { if (!r.ok) throw new Error('HTTP ' + r.status); return r.arrayBuffer(); })
                .then((buf) => done(resolve, buf))
                .catch((e) => done(reject, e));
        };

        try {
            const xhr = new XMLHttpRequest();
            xhr.open('GET', url, true);
            xhr.responseType = 'arraybuffer';
            xhr.onload = () => {
                if ((xhr.status === 200 || xhr.status === 0) && xhr.response && xhr.response.byteLength) {
                    done(resolve, xhr.response);
                } else {
                    viaFetch();
                }
            };
            xhr.onerror = viaFetch;
            xhr.send();
        } catch (e) {
            viaFetch();
        }
    });
}

// Lädt eine Datei komplett und gibt eine Speicher-URL zurück.
// Schlägt das fehl, wird null geliefert (dann wird direkt abgespielt).
async function loadAsBlobUrl(url, mime, timeoutMs) {
    try {
        const buf = await fetchBuffer(url, timeoutMs);
        if (!buf || !buf.byteLength) throw new Error('Datei leer');
        log(`geladen: ${url} (${(buf.byteLength / 1024).toFixed(0)} KB)`);
        return URL.createObjectURL(new Blob([buf], { type: mime }));
    } catch (e) {
        log(`Speicher-Laden fehlgeschlagen (${url}): ${e && e.message} -> spiele direkt ab`);
        return null;
    }
}

// Musik schon jetzt im Hintergrund laden, damit sie später sofort bereit ist
const musicBlobPromise = loadAsBlobUrl(MUSIC_URL, 'audio/mpeg', 15000);


/* =========================================================
   ABLAUF
   1) Intro-Video (mittig, mit Ton)
   2) Sicherheitshinweis (2 Sekunden)
   3) Sicherheitshinweis blendet aus -> Musik + Diashow starten
========================================================= */

const videoScreen = document.getElementById('video-screen');
const introVideo = document.getElementById('intro-video');
const introScreen = document.getElementById('intro-screen');
const slideshow = document.getElementById('slideshow');
const music = document.getElementById('bg-music');

let sequenceDone = false;   // Video + Hinweis + Mindestzeit Diashow durch
let gameReady = false;      // FiveM meldet: Spiel ist fertig geladen
let closing = false;

/* ---------- 1) VIDEO ---------- */

// Spielt genau eine URL ab.
// true  = Video lief (bis zum Ende oder bis zu einem Fehler mitten drin)
// false = Video konnte gar nicht gestartet werden
function playVideoUrl(url, label) {
    return new Promise((resolve) => {
        let started = false;
        let done = false;
        let startTimer = null;
        let endTimer = null;

        const finish = (result, why) => {
            if (done) return;
            done = true;
            clearTimeout(startTimer);
            clearTimeout(endTimer);
            introVideo.onended = introVideo.onerror = introVideo.onplaying = null;
            log(`Video ${label}: ${why}`);
            resolve(result);
        };

        introVideo.onended = () => finish(true, 'zu Ende');
        introVideo.onerror = () => {
            const c = introVideo.error ? introVideo.error.code : '?';
            const m = introVideo.error ? introVideo.error.message : '';
            finish(started, `Fehler (Code ${c}) ${m}`);
        };
        introVideo.onplaying = () => {
            if (started) return;
            started = true;
            clearTimeout(startTimer);
            const d = introVideo.duration;
            const wait = (isFinite(d) ? d * 1000 : 15000) + VIDEO_END_BUFFER;
            endTimer = setTimeout(() => finish(true, 'Zeitlimit erreicht'), wait);
            log('Video läuft (muted=' + introVideo.muted + ')');
        };

        startTimer = setTimeout(
            () => finish(false, 'startet nicht (Zeitlimit)'),
            VIDEO_START_TIMEOUT
        );

        introVideo.volume = VIDEO_VOLUME;
        introVideo.muted = false;
        introVideo.src = url;
        introVideo.load();

        const p = introVideo.play();
        if (p !== undefined) {
            p.catch((err) => {
                if (done) return;
                log('play() mit Ton abgelehnt: ' + (err && err.name));
                // Autoplay mit Ton blockiert: stumm starten, bei erster
                // Eingabe Ton einschalten
                introVideo.muted = true;
                introVideo.play().catch((err2) =>
                    finish(false, 'play() abgelehnt: ' + (err2 && err2.name)));

                const unmute = () => { introVideo.muted = false; };
                window.addEventListener('keydown', unmute, { once: true });
                window.addEventListener('pointerdown', unmute, { once: true });
            });
        }
    });
}

// Eine Videoquelle: erst aus dem Speicher, dann direkt.
async function attemptVideo(src) {
    const blobUrl = await loadAsBlobUrl(src.url, src.type, MEDIA_LOAD_TIMEOUT);
    if (blobUrl && await playVideoUrl(blobUrl, src.url + ' (Speicher)')) return true;
    return await playVideoUrl(src.url, src.url + ' (direkt)');
}

async function runIntroVideo() {
    if (!videoScreen || !introVideo) return;

    for (const src of VIDEO_SOURCES) {
        const can = introVideo.canPlayType(src.codecs);
        log(`canPlayType ${src.url}: "${can || 'nein'}"`);
        if (!can) continue;                  // Codec nicht unterstützt
        if (await attemptVideo(src)) return; // abgespielt
    }
    log('Kein Video abspielbar - überspringe Intro');
}

async function initVideoScreen() {
    try {
        // Obergrenze: das Intro darf nie endlos hängen
        await Promise.race([
            runIntroVideo(),
            new Promise((r) => setTimeout(() => { log('Video-Gesamtzeitlimit'); r(); }, VIDEO_TOTAL_TIMEOUT)),
        ]);
    } catch (e) {
        log('Video-Ablauf Fehler: ' + e.message);
    }

    if (!videoScreen) {
        initDisclaimer();
        return;
    }

    videoScreen.classList.add('fade-out');
    setTimeout(() => {
        videoScreen.style.display = 'none';
        try { introVideo.pause(); } catch (e) {}
        initDisclaimer();
    }, VIDEO_FADE_MS);
}

/* ---------- 2) SICHERHEITSHINWEIS ---------- */
function initDisclaimer() {
    if (!introScreen) {
        startMainContent();
        return;
    }

    setTimeout(() => {
        // Hinweis blendet aus -> genau jetzt starten Musik + Diashow
        introScreen.classList.add('fade-out');
        startMainContent();

        setTimeout(() => {
            introScreen.style.display = 'none';
        }, DISCLAIMER_FADE_MS);
    }, DISCLAIMER_DURATION);
}

/* ---------- 3) MUSIK + DIASHOW ---------- */
function startMainContent() {
    startSlideshow();
    startMusic();

    // Ladebildschirm darf erst nach MIN_SLIDESHOW_TIME schließen, damit
    // Musik + Diashow nicht sofort wieder abgeschnitten werden
    setTimeout(() => {
        sequenceDone = true;
        tryClose();
    }, MIN_SLIDESHOW_TIME);
}


/* =========================================================
   DIASHOW
   Wird erst durch startMainContent() gestartet.
========================================================= */
let currentSlideIndex = 0;
let slideElements = [];
let slideTimer = null;

function buildSlideshow() {
    IMAGES.forEach((imgPath) => {
        const slide = document.createElement('div');
        slide.className = 'slide';
        slide.style.backgroundImage = `url('${imgPath}')`;
        slideshow.appendChild(slide);
        slideElements.push(slide);
    });
}

function startSlideshow() {
    if (slideElements.length === 0) return;

    slideElements[0].classList.add('active');

    if (slideElements.length > 1 && slideTimer === null) {
        slideTimer = setInterval(nextSlide, SLIDE_DURATION);
    }
}

function nextSlide() {
    slideElements[currentSlideIndex].classList.remove('active');
    currentSlideIndex = (currentSlideIndex + 1) % slideElements.length;
    slideElements[currentSlideIndex].classList.add('active');
}


/* =========================================================
   MUSIK
========================================================= */
let musicStarted = false; // SPACE wirkt erst, wenn die Musik freigegeben ist
let userPaused = false;   // Spieler hat die Musik selbst pausiert
let musicFadeTimer = null;
let musicSrcReady = false;

function fadeMusicIn() {
    clearInterval(musicFadeTimer);
    const steps = 30;
    const stepMs = MUSIC_FADE_IN / steps;
    let i = 0;
    music.volume = 0;
    musicFadeTimer = setInterval(() => {
        i++;
        music.volume = Math.min(MUSIC_VOLUME, MUSIC_VOLUME * (i / steps));
        if (i >= steps) clearInterval(musicFadeTimer);
    }, stepMs);
}

async function startMusic() {
    musicStarted = true;
    music.loop = true;
    music.volume = 0;

    // Komplett aus dem Speicher abspielen (siehe oben), notfalls direkt
    const blobUrl = await Promise.race([
        musicBlobPromise,
        new Promise((r) => setTimeout(() => r(null), 3000)),
    ]);
    if (blobUrl) {
        music.src = blobUrl;
        music.load();
    } else {
        music.src = MUSIC_URL;
        music.load();
    }
    musicSrcReady = true;

    music.play().then(fadeMusicIn).catch((err) => {
        log('Musik play() abgelehnt: ' + (err && err.name));
        music.volume = MUSIC_VOLUME; // Spieler kann per SPACE starten
    });
}

window.addEventListener('keydown', (e) => {
    if (e.code === 'KeyD') {
        debugBox.classList.toggle('visible');
        return;
    }

    if (e.code !== 'Space') return;
    e.preventDefault();

    // Während Video/Hinweis soll die Musik nicht dazwischenfunken
    if (!musicStarted || !musicSrcReady) return;

    clearInterval(musicFadeTimer);
    music.volume = MUSIC_VOLUME;

    if (music.paused) {
        userPaused = false;
        music.play();
    } else {
        userPaused = true;
        music.pause();
    }
});

// Musik-Ereignisse im Debug-Log festhalten
['playing', 'pause', 'ended', 'stalled', 'waiting', 'error', 'emptied'].forEach((ev) => {
    music.addEventListener(ev, () => {
        const err = music.error ? ` (Fehlercode ${music.error.code})` : '';
        log(`Musik: ${ev}${err} t=${music.currentTime.toFixed(1)}`);
    });
});

// Wächter: Bricht die Musik von selbst ab (Fehler, Ende ohne Loop,
// Browser-/CEF-Eigenheit), wird sie sofort wieder gestartet - außer der
// Spieler hat sie per SPACE selbst pausiert oder der Screen schließt gerade.
music.addEventListener('ended', () => {
    if (!closing && !userPaused) {
        music.currentTime = 0;
        music.play().catch(() => {});
    }
});
setInterval(() => {
    if (!musicStarted || !musicSrcReady || closing || userPaused) return;

    if (music.error) {
        // Wiedergabe kaputt gegangen -> Quelle neu laden und weiterspielen
        log('Musik: Fehler erkannt, lade neu');
        const t = music.currentTime;
        music.load();
        music.currentTime = t;
        music.volume = MUSIC_VOLUME;
        music.play().catch(() => {});
    } else if (music.paused) {
        music.play().catch(() => {});
    }
}, 1500);


/* =========================================================
   LADEBALKEN - FiveM Events
========================================================= */
const progressBarFill = document.getElementById('progress-bar-fill');
const loadingPercent = document.getElementById('loading-percent');
const loadingStatus = document.getElementById('loading-status');

function setProgress(percent) {
    percent = Math.max(0, Math.min(100, Math.round(percent)));
    progressBarFill.style.width = percent + '%';
    loadingPercent.textContent = percent + '%';
}

window.addEventListener('message', (event) => {
    const data = event.data;
    if (!data || !data.eventName) return;

    switch (data.eventName) {
        case 'loadProgress':
            if (typeof data.loadFraction === 'number') {
                setProgress(data.loadFraction * 100);
            }
            break;

        case 'onYouConnect':
        case 'loadStage':
            if (data.message) loadingStatus.textContent = data.message;
            break;

        case 'startLoadScreenFade':
            setProgress(100);
            loadingStatus.textContent = 'Starting...';
            break;

        // Kommt von client.lua, sobald der Spieler vollständig geladen ist
        case 'shutdownLoadingScreen':
            log('Spiel ist geladen (shutdownLoadingScreen)');
            setProgress(100);
            loadingStatus.textContent = 'Starting...';
            gameReady = true;
            tryClose();
            break;
    }
});

// Der Ladebildschirm wird erst geschlossen, wenn das Spiel fertig geladen
// ist UND Video + Sicherheitshinweis + Mindestzeit der Diashow durch sind.
function tryClose() {
    if (closing || !gameReady || !sequenceDone) return;
    closing = true;
    log('Ladebildschirm wird geschlossen');

    // Musik sanft ausblenden statt hart abschneiden
    clearInterval(musicFadeTimer);
    const startVol = music.volume;
    const fadeSteps = 12;
    let fi = 0;
    const fadeOut = setInterval(() => {
        fi++;
        music.volume = Math.max(0, startVol * (1 - fi / fadeSteps));
        if (fi >= fadeSteps) clearInterval(fadeOut);
    }, MUSIC_FADE_OUT / fadeSteps);

    document.body.style.transition = 'opacity 0.6s ease-out';
    document.body.style.opacity = '0';

    setTimeout(() => {
        if (typeof GetParentResourceName === 'function') {
            fetch(`https://${GetParentResourceName()}/loadScreenReady`, {
                method: 'POST',
                headers: { 'Content-Type': 'application/json' },
                body: JSON.stringify({})
            }).catch(() => {});
        }
    }, 600);
}


/* =========================================================
   START
========================================================= */
log('Start. Video-Element: ' + (introVideo ? 'ok' : 'FEHLT'));
buildSlideshow();   // Bilder vorladen, aber noch NICHT anzeigen/starten
initVideoScreen();  // 1) Video -> 2) Hinweis -> 3) Musik + Diashow
