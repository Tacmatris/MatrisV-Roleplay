(() => {
  'use strict';
  const stack = document.getElementById('rm-notify-stack');
  const MAX = 5;
  const TYPES = new Set(['info', 'success', 'error', 'warning']);

  function show(msg, type, duration) {
    const el = document.createElement('div');
    el.className = 'rm-toast rm-parchment ' + (TYPES.has(type) ? type : 'info');
    el.textContent = String(msg || ''); // textContent: kein HTML-Injection-Risiko
    const bar = document.createElement('div');
    bar.className = 'bar';
    bar.style.animationDuration = duration + 'ms';
    el.appendChild(bar);
    stack.appendChild(el);
    while (stack.children.length > MAX) stack.removeChild(stack.firstChild);
    setTimeout(() => {
      el.classList.add('out');
      setTimeout(() => el.remove(), 380);
    }, duration);
  }

  window.addEventListener('message', (e) => {
    const d = e.data || {};
    if (d.action === 'notify') show(d.msg, d.type, Math.max(1500, Math.min(20000, Number(d.duration) || 5000)));
  });
})();
