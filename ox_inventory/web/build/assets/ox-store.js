/* ==========================================================================
   OX-STORE  ·  Einkaufszettel, Produkt-Hinweis, Kartenleser, Angebot, Zielen
   Bekommt alles per SendNUIMessage, sendet selbst nichts zurueck.
   Toene werden hier erzeugt, es sind keine Sounddateien noetig.
   ========================================================================== */
(function () {
  'use strict';

  var root = document.createElement('div');
  root.className = 'oxs-store';
  root.innerHTML =
    '<section class="oxs-cart" hidden>' +
      '<div class="oxs-cart-head"><b>Einkaufszettel</b><span></span></div>' +
      '<ul class="oxs-cart-list"></ul>' +
      '<div class="oxs-cart-empty">Der Korb ist leer.</div>' +
      '<div class="oxs-cart-total"><span>Summe</span><span></span></div>' +
      '<div class="oxs-cart-keys"><span><kbd class="oxs-key">↑</kbd><kbd class="oxs-key">↓</kbd>Auswählen</span><span><kbd class="oxs-key">⌫</kbd>Zurücklegen</span></div>' +
    '</section>' +
    '<section class="oxs-prompt" hidden><kbd class="oxs-key"></kbd><img alt=""><div><b></b><small></small></div></section>' +
    '<section class="oxs-terminal" hidden><strong></strong><p></p></section>' +
    '<section class="oxs-offer" hidden>' +
      '<div class="oxs-offer-body"><img alt=""><div><p>Dir wird angeboten</p><b></b><strong></strong></div></div>' +
      '<div class="oxs-offer-keys"><span><kbd class="oxs-key">Y</kbd>Annehmen</span><span><kbd class="oxs-key">X</kbd>Ablehnen</span></div>' +
      '<div class="oxs-offer-time"><i></i></div>' +
    '</section>' +
    '<section class="oxs-aim" hidden>' +
      '<b></b>' +
      '<div class="oxs-aim-row"><span>Weite</span><div class="oxs-bar"><i></i></div><span></span></div>' +
      '<div class="oxs-aim-row"><span>Kraft</span><div class="oxs-bar"><i></i></div><span></span></div>' +
      '<div class="oxs-aim-keys"><span><kbd class="oxs-key">Mausrad</kbd>Weite</span><span><kbd class="oxs-key">Q</kbd><kbd class="oxs-key">E</kbd>Kraft</span><span><kbd class="oxs-key">Linksklick</kbd>Werfen</span><span><kbd class="oxs-key">Rechtsklick</kbd>Abbrechen</span></div>' +
    '</section>';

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
  var ROWS = 7;

  function cart(data) {
    var box = $('.oxs-cart');
    box.hidden = !data;
    if (!data) return;

    var items = Array.isArray(data.items) ? data.items : [];
    var list = $('.oxs-cart-list');

    $('.oxs-cart-head span').textContent = data.count + ' von ' + data.limit;
    $('.oxs-cart-empty').hidden = items.length > 0;
    $('.oxs-cart-total').hidden = $('.oxs-cart-keys').hidden = items.length === 0;
    $('.oxs-cart-total span:last-child').textContent = money(data.total);

    // Immer nur so viele Zeilen zeigen, wie hineinpassen, mit der Auswahl darin
    var start = Math.max(0, Math.min(data.selected - Math.floor(ROWS / 2), items.length - ROWS));

    list.textContent = '';
    items.slice(start, start + ROWS).forEach(function (item, index) {
      var row = document.createElement('li');
      var image = document.createElement('img');
      var name = document.createElement('span');
      var price = document.createElement('span');

      if (start + index === data.selected) row.className = 'is-on';
      setImage(image, item.image);
      image.alt = '';
      name.className = 'oxs-cart-name';
      if (item.count > 1) {
        var count = document.createElement('i');
        count.textContent = item.count + '×';
        name.appendChild(count);
      }
      name.appendChild(document.createTextNode(item.label));
      price.className = 'oxs-cart-price';
      price.textContent = money(item.price * item.count);
      row.append(image, name, price);
      list.appendChild(row);
    });
  }

  function prompt(data) {
    $('.oxs-prompt').hidden = !data;
    if (!data) return;
    $('.oxs-prompt kbd').textContent = data.key;
    $('.oxs-prompt img').hidden = !data.image;
    setImage($('.oxs-prompt img'), data.image);
    $('.oxs-prompt b').textContent = data.title;
    $('.oxs-prompt small').textContent = data.text || '';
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
    if (!data) return;
    var rows = root.querySelectorAll('.oxs-aim-row');
    $('.oxs-aim > b').textContent = data.label;
    rows[0].querySelector('i').style.width = (data.distance / data.range * 100) + '%';
    rows[0].lastElementChild.textContent = Math.round(data.distance) + ' m';
    rows[1].querySelector('i').style.width = (data.hardness * 100) + '%';
    rows[1].lastElementChild.textContent = data.hardness < 0.34 ? 'locker' : data.hardness < 0.67 ? 'mittel' : 'fest';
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
      case 'oxsPrompt': return prompt(message.data);
      case 'oxsTerminal': return terminal(message.data);
      case 'oxsOffer': return offer(message.data);
      case 'oxsAim': return aim(message.data);
      case 'oxsSound': return sound(message.name, message.volume);
    }
  });
})();
