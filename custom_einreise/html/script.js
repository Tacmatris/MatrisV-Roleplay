// custom_einreise – Audio-NUI (Fallschirm-Musik mit Fade-in / Fade-out) und Ladebildschirm

const resourceName = typeof GetParentResourceName === 'function' ? GetParentResourceName() : 'custom_einreise';

let audio = null;
let fadeTimer = null;
let targetVolume = 0.35;

const clamp = (value, min, max) => Math.min(max, Math.max(min, value));

function report(state, extra) {
    fetch(`https://${resourceName}/audioState`, {
        method: 'POST',
        headers: { 'Content-Type': 'application/json; charset=UTF-8' },
        body: JSON.stringify(Object.assign({ state }, extra || {})),
    }).catch(() => {});
}

function clearFade() {
    if (fadeTimer !== null) {
        clearInterval(fadeTimer);
        fadeTimer = null;
    }
}

// Lautstärke linear von "from" nach "to" über "duration" ms ändern
function fade(from, to, duration, done) {
    clearFade();
    if (!audio) return;
    if (!duration || duration <= 0) {
        audio.volume = clamp(to, 0, 1);
        if (done) done();
        return;
    }
    const start = performance.now();
    audio.volume = clamp(from, 0, 1);
    fadeTimer = setInterval(() => {
        if (!audio) {
            clearFade();
            return;
        }
        const t = clamp((performance.now() - start) / duration, 0, 1);
        audio.volume = clamp(from + (to - from) * t, 0, 1);
        if (t >= 1) {
            clearFade();
            if (done) done();
        }
    }, 50);
}

function stop() {
    clearFade();
    if (!audio) return;
    audio.pause();
    audio.removeAttribute('src');
    audio.load();
    audio = null;
}

function play(data) {
    stop();
    targetVolume = clamp(Number(data.volume ?? 0.35), 0, 1);
    const fadeIn = Number(data.fadeIn ?? 0);

    audio = new Audio(data.file);
    audio.loop = data.loop === true;
    audio.volume = fadeIn > 0 ? 0 : targetVolume;

    audio.addEventListener('ended', () => {
        report('ended');
        stop();
    });
    audio.addEventListener('error', () => {
        report('error', { file: data.file });
        stop();
    });

    const current = audio;
    audio.play()
        .then(() => {
            if (audio !== current) return;
            report('playing', { file: data.file });
            if (fadeIn > 0) fade(0, targetVolume, fadeIn);
        })
        .catch((err) => {
            report('error', { file: data.file, message: String(err) });
            if (audio === current) stop();
        });
}

function fadeOut(duration) {
    if (!audio) return;
    fade(audio.volume, 0, Number(duration ?? 3000), () => {
        stop();
        report('stopped');
    });
}

// Ladebildschirm mit Fortschrittsbalken über "duration" ms
function setLoading(data) {
    const root = document.getElementById('loading');
    if (!root) return;
    const fill = root.querySelector('.fill');
    if (!data.show) {
        root.classList.remove('visible');
        return;
    }
    root.querySelector('.title').textContent = data.title || '';
    root.querySelector('.text').textContent = data.text || '';
    const duration = Math.max(0, Number(data.duration ?? 10000));
    fill.style.transition = 'none';
    fill.style.width = '0%';
    void fill.offsetWidth; // Neustart der Animation erzwingen
    fill.style.transition = `width ${duration}ms linear`;
    fill.style.width = '100%';
    root.classList.add('visible');
}

// Namens-Einblendung (Rundtour)
function setCaption(data) {
    const root = document.getElementById('caption');
    if (!root) return;
    if (!data.show) {
        root.classList.remove('visible');
        return;
    }
    root.querySelector('.title').textContent = data.title || '';
    const sub = root.querySelector('.sub');
    sub.textContent = data.sub || '';
    sub.style.display = data.sub ? 'block' : 'none';
    root.classList.remove('visible');
    void root.offsetWidth; // Einblend-Animation neu starten
    root.classList.add('visible');
}

window.addEventListener('message', (event) => {
    const data = event.data || {};
    switch (data.action) {
        case 'play':
            play(data);
            break;
        case 'fadeOut':
            fadeOut(data.duration);
            break;
        case 'setVolume':
            targetVolume = clamp(Number(data.volume ?? targetVolume), 0, 1);
            if (audio) fade(audio.volume, targetVolume, Number(data.duration ?? 500));
            break;
        case 'stop':
            stop();
            break;
        case 'loading':
            setLoading(data);
            break;
        case 'caption':
            setCaption(data);
            break;
        default:
            break;
    }
});
