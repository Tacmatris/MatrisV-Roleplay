/* ==========================================================================
   OX-STORE  ·  Einkaufszettel, Kartenleser, Waffenansicht, Angebot, Zielen
   Bekommt alles per SendNUIMessage, sendet selbst nichts zurueck.
   Toene werden hier erzeugt, es sind keine Sounddateien noetig.
   ========================================================================== */
(function () {
  'use strict';

  var root = document.createElement('div');
  root.className = 'oxs-store';
  root.innerHTML =
    '<section class="oxs-cart" hidden><div class="oxs-cart-paper">' +
      '<div class="oxs-cart-head"><b>Einkaufszettel</b><span></span></div>' +
      '<ul class="oxs-cart-list"></ul>' +
      '<div class="oxs-cart-empty">noch nichts im Korb</div>' +
      '<div class="oxs-cart-total"><span>Summe</span><span></span></div>' +
      '<div class="oxs-cart-keys">↑ ↓ auswählen, Rücktaste: zurücklegen</div>' +
    '</div></section>' +
    '<section class="oxs-terminal" hidden><strong></strong><p></p></section>' +
    '<section class="oxs-offer" hidden>' +
      '<div class="oxs-offer-body"><img alt=""><div><p>Dir wird angeboten</p><b></b><strong></strong></div></div>' +
      '<div class="oxs-offer-keys"><span><kbd class="oxs-key">Y</kbd>Annehmen</span><span><kbd class="oxs-key">X</kbd>Ablehnen</span></div>' +
      '<div class="oxs-offer-time"><i></i></div>' +
    '</section>' +
    '<section class="oxs-weapon" hidden><b></b><strong></strong><p></p><div class="oxs-weapon-keys"></div></section>' +
    '<section class="oxs-aim" hidden><div class="oxs-bar"><i></i></div><div class="oxs-bar"><i></i></div></section>';

  function $(selector) { return root.querySelector(selector); }

  function mount() { document.body.appendChild(root); }
  if (document.body) mount(); else document.addEventListener('DOMContentLoaded', mount);

  function money(value) { return Number(value || 0).toLocaleString('de-DE') + ' $'; }

  // Fehlt ein Bild, bleibt der Platz leer statt ein kaputtes Symbol zu zeigen
  function setImage(img, src) {
    img.style.visibility = src ? '' : 'hidden';
    if (!src) return;
    img.onerror = function () { img.style.visibility = 'hidden'; };
    if (img.getAttribute('src') !== src) img.src = src;
  }

  // ------------------------------------------------------------------ Zettel
  var ROWS = 8;

  function cart(data) {
    var box = $('.oxs-cart');
    box.hidden = !data;
    if (!data) return;

    var items = Array.isArray(data.items) ? data.items : [];
    var list = $('.oxs-cart-list');

    $('.oxs-cart-head span').textContent = data.count + '/' + data.limit;
    $('.oxs-cart-empty').hidden = items.length > 0;
    $('.oxs-cart-total').hidden = $('.oxs-cart-keys').hidden = items.length === 0;
    $('.oxs-cart-total span:last-child').textContent = money(data.total);

    // Immer nur so viele Zeilen zeigen, wie hineinpassen, mit der Auswahl darin
    var start = Math.max(0, Math.min(data.selected - Math.floor(ROWS / 2), items.length - ROWS));

    list.textContent = '';
    items.slice(start, start + ROWS).forEach(function (item, index) {
      var row = document.createElement('li');
      var name = document.createElement('span');
      var price = document.createElement('span');

      if (start + index === data.selected) row.className = 'is-on';
      name.className = 'oxs-cart-name';
      name.textContent = (item.count > 1 ? item.count + 'x ' : '') + item.label;
      price.className = 'oxs-cart-price';
      price.textContent = money(item.price * item.count);
      row.append(name, price);
      list.appendChild(row);
    });
  }

  var TERMINAL = {
    ready: 'Halte die Karte mit der Maus an das Lesegerät. Rechtsklick bricht ab.',
    busy: 'Wird geprüft …',
    paid: 'Bezahlt',
    denied: 'Karte abgelehnt'
  };

  function terminal(data) {
    var box = $('.oxs-terminal');
    box.hidden = !data;
    if (!data) return;
    box.className = 'oxs-terminal is-' + data.state;
    $('.oxs-terminal strong').textContent = data.text;
    $('.oxs-terminal p').textContent = TERMINAL[data.state] || '';
  }

  function offer(data) {
    $('.oxs-offer').hidden = !data;
    if (!data) return;
    setImage($('.oxs-offer img'), data.image);
    $('.oxs-offer b').textContent = data.label;
    $('.oxs-offer strong').textContent = data.text;
    $('.oxs-offer-time i').animate([{ transform: 'scaleX(1)' }, { transform: 'scaleX(0)' }], { duration: data.seconds * 1000, fill: 'forwards' });
  }

  function aim(data) {
    $('.oxs-aim').hidden = !data;
    root.classList.toggle('is-aiming', !!data);
    if (!data) return;
    var bars = root.querySelectorAll('.oxs-aim i');
    bars[0].style.width = (data.distance / data.range * 100) + '%';
    bars[1].style.width = (data.hardness * 100) + '%';
  }

  var LIGHT = {
    on: 'Taschenlampe abbauen',
    off: 'Taschenlampe anbauen'
  };

  function weapon(data) {
    $('.oxs-weapon').hidden = !data;
    root.classList.toggle('is-viewing', !!data);
    if (!data) return;

    var notes = [];
    if (data.ammo) notes.push('Munition: ' + data.ammo);
    if (data.license) notes.push(data.license + ' nötig');
    if (data.light === 'on') notes.push('mit Taschenlampe');

    $('.oxs-weapon b').textContent = data.label;
    $('.oxs-weapon strong').textContent = money(data.price);
    $('.oxs-weapon p').textContent = notes.join('  ·  ');

    var keys = [['← →', 'Waffe wechseln'], ['Maus', 'Drehen'], ['E', 'Nehmen'], ['Rücktaste', 'Zurück']];
    if (LIGHT[data.light]) keys.splice(2, 0, ['F', LIGHT[data.light] + (data.light === 'off' ? ' (+' + money(data.lightPrice) + ')' : '')]);

    var box = $('.oxs-weapon-keys');
    box.textContent = '';
    keys.forEach(function (entry) {
      var item = document.createElement('span');
      var key = document.createElement('kbd');
      key.className = 'oxs-key';
      key.textContent = entry[0];
      item.append(key, entry[1]);
      box.appendChild(item);
    });
  }

  // ------------------------------------------------------------------- Toene
  var audio;

  function context() {
    audio = audio || new (window.AudioContext || window.webkitAudioContext)();
    if (audio.state === 'suspended') audio.resume();
    return audio;
  }

  function tone(out, type, frequency, start, length, gain) {
    var ctx = out.context;
    var oscillator = ctx.createOscillator();
    var volume = ctx.createGain();

    oscillator.type = type;
    oscillator.frequency.value = frequency;
    volume.gain.setValueAtTime(0.0001, ctx.currentTime + start);
    volume.gain.exponentialRampToValueAtTime(gain, ctx.currentTime + start + 0.008);
    volume.gain.setValueAtTime(gain, ctx.currentTime + start + Math.max(0.01, length - 0.03));
    volume.gain.exponentialRampToValueAtTime(0.0001, ctx.currentTime + start + length);
    oscillator.connect(volume).connect(out);
    oscillator.start(ctx.currentTime + start);
    oscillator.stop(ctx.currentTime + start + length + 0.02);
  }

  function noise(out, filter, frequency, start, length, gain) {
    var ctx = out.context;
    var buffer = ctx.createBuffer(1, Math.ceil(ctx.sampleRate * length), ctx.sampleRate);
    var samples = buffer.getChannelData(0);

    for (var i = 0; i < samples.length; i++) samples[i] = (Math.random() * 2 - 1) * Math.pow(1 - i / samples.length, 3);

    var source = ctx.createBufferSource();
    var band = ctx.createBiquadFilter();
    var volume = ctx.createGain();

    source.buffer = buffer;
    band.type = filter;
    band.frequency.value = frequency;
    volume.gain.value = gain;
    source.connect(band).connect(volume).connect(out);
    source.start(ctx.currentTime + start);
  }

  var SOUNDS = {
    beep: function (out) { tone(out, 'square', 2100, 0, 0.16, 0.16); },
    denied: function (out) { tone(out, 'square', 440, 0, 0.16, 0.16); tone(out, 'square', 330, 0.22, 0.3, 0.16); },
    till: function (out) { noise(out, 'bandpass', 900, 0, 0.12, 0.7); tone(out, 'sine', 2637, 0.06, 0.5, 0.14); tone(out, 'sine', 3520, 0.06, 0.4, 0.08); },
    glass: function (out) {
      noise(out, 'highpass', 2800, 0, 0.28, 0.9);
      for (var i = 0; i < 9; i++) {
        tone(out, 'sine', 2600 + Math.random() * 4200, 0.02 + Math.random() * 0.35, 0.05 + Math.random() * 0.08, 0.05 + Math.random() * 0.06);
      }
    },
    crack: function (out) { noise(out, 'bandpass', 1500, 0, 0.09, 1); noise(out, 'bandpass', 2600, 0.05, 0.07, 0.7); },
    alarm: function (out) { for (var i = 0; i < 6; i++) tone(out, 'triangle', i % 2 ? 740 : 988, i * 0.18, 0.16, 0.25); }
  };

  function sound(name, volume) {
    if (!SOUNDS[name]) return;
    try {
      var out = context().createGain();
      out.gain.value = Math.max(0, Math.min(1, volume == null ? 1 : volume));
      out.connect(out.context.destination);
      SOUNDS[name](out);
    } catch (error) { console.warn('[ox-store] Ton nicht verfuegbar:', error); }
  }

  window.addEventListener('message', function (event) {
    var message = event.data;
    if (!message || typeof message !== 'object') return;
    switch (message.action) {
      case 'setupInventory': return root.classList.add('is-inventory');
      case 'closeInventory': return root.classList.remove('is-inventory');
      case 'oxsCart': return cart(message.data);
      case 'oxsTerminal': return terminal(message.data);
      case 'oxsOffer': return offer(message.data);
      case 'oxsWeapon': return weapon(message.data);
      case 'oxsAim': return aim(message.data);
      case 'oxsSound': return sound(message.name, message.volume);
    }
  });
})();
