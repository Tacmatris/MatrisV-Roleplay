(() => {
  const $ = (id) => document.getElementById(id);
  const body = document.body;
  if (new URLSearchParams(location.search).has('screen')) body.classList.add('screen');

  const cfg = { redline: 0.9, maxRpm: 8000 };
  const target = { rpm: 0, speed: 0, angle: 6 };
  const shown = { rpm: 0, speed: 0, angle: 6 };
  let running = false;

  function buildDial() {
    const from = cfg.redline * 1000;
    $('redline').style.strokeDasharray = `0 ${from} ${1000 - from} 1000`;
    const path = $('rev'), len = path.getTotalLength(), steps = Math.round(cfg.maxRpm / 1000);
    $('ticks').textContent = '';
    for (let i = 0; i <= steps; i++) {
      const p = path.getPointAtLength((len * i) / steps);
      // Zahlen von der Kontur aus Richtung Mitte einruecken
      const dx = 320 - p.x, dy = 165 - p.y, d = Math.hypot(dx, dy);
      const t = document.createElementNS('http://www.w3.org/2000/svg', 'text');
      t.setAttribute('x', p.x + (dx / d) * 22);
      t.setAttribute('y', p.y + (dy / d) * 22);
      t.textContent = i;
      $('ticks').append(t);
    }
  }

  function paint() {
    $('rev').style.strokeDasharray = `${shown.rpm * 1000} 1000`;
    $('speed').textContent = Math.round(shown.speed);
    $('wing').style.transform = `rotate(${-shown.angle}deg)`; // Nase links, Hinterkante rechts
    body.classList.toggle('over', shown.rpm >= cfg.redline);
  }

  // rAF laeuft nur, solange sich Werte bewegen
  function frame() {
    let moving = false;
    for (const k in target) {
      const d = target[k] - shown[k];
      if (Math.abs(d) < (k === 'rpm' ? 0.001 : 0.05)) shown[k] = target[k];
      else { shown[k] += d * 0.35; moving = true; }
    }
    paint();
    running = moving;
    if (moving) requestAnimationFrame(frame);
  }
  const wake = () => { if (!running) { running = true; requestAnimationFrame(frame); } };

  const bar = (el, pct, cls) => {
    el.style.strokeDasharray = `${Math.max(0, Math.min(100, pct))} 100`;
    el.setAttribute('class', `g-fill ${cls}`);
  };
  const modeNames = { street: 'Street', sport: 'Sport', track: 'Track' };

  const apply = {
    rpm: (v) => { target.rpm = v; wake(); },
    speed: (v) => { target.speed = v; wake(); },
    angle: (v) => { target.angle = v; $('aeroLabel').textContent = `${v}°`; wake(); },
    gear: (v) => { $('gear').textContent = v; },
    fuel: (v) => bar($('fuel'), v, v < 7 ? 'crit' : v < 15 ? 'low' : ''),
    temp: (v) => { // 60..120 Grad auf 0..100 %
      bar($('temp'), ((v - 60) / 60) * 100, v > 112 ? 'crit' : v > 104 ? 'low' : '');
      $('hot').classList.toggle('on', v > 112);
    },
    left: (v) => $('left').classList.toggle('on', v),
    right: (v) => $('right').classList.toggle('on', v),
    lights: (v) => $('lights').classList.toggle('on', v),
    high: (v) => $('lights').classList.toggle('high', v),
    brake: (v) => $('brake').classList.toggle('on', v),
    mode: (v) => { body.dataset.mode = v; $('mode').dataset.mode = v; $('modeLabel').textContent = modeNames[v] || v; },
    aero: (v) => { $('aero').dataset.state = v; if (v === 'broken') $('aeroLabel').textContent = 'fehlt'; },
    manual: (v) => $('aero').classList.toggle('manual', v),
  };

  addEventListener('message', ({ data }) => {
    if (!data || typeof data !== 'object') return;
    if (data.type === 'show') body.classList.toggle('on', data.value);
    if (data.type === 'config') { Object.assign(cfg, { redline: data.redline, maxRpm: data.maxRpm }); buildDial(); }
    if (data.type === 'data') for (const k in data.value) apply[k]?.(data.value[k]);
  });

  buildDial();
  paint();
})();
