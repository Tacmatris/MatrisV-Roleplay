// matris_freizeit – NUI
const RES = typeof GetParentResourceName === 'function' ? GetParentResourceName() : 'matris_freizeit';
const $ = (id) => document.getElementById(id);
const post = (name, data = {}) => fetch(`https://${RES}/${name}`, {
    method: 'POST', headers: { 'Content-Type': 'application/json; charset=UTF-8' }, body: JSON.stringify(data),
}).catch(() => {});
// Spielernamen etc. immer escapen (XSS-Schutz)
const esc = (s) => String(s ?? '').replace(/[&<>"']/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));
const money = (n) => `${Math.floor(n || 0).toLocaleString('de-DE')} $`;
// Lua-Tabellen kommen als Array (mit null) oder Objekt an -> [[key, value], ...]
const entries = (t) => Array.isArray(t) ? t.map((v, i) => [i + 1, v]).filter(([, v]) => v != null) : Object.entries(t || {}).map(([k, v]) => [Number(k), v]);
const show = (el, on) => el.classList.toggle('hidden', !on);

// ------------------------------------------------------------------ HUD & Board
function hud(d) {
    const el = $('hud');
    if (!d) return show(el, false);
    let html = d.title ? `<h2>${esc(d.title)}</h2>` : '';
    (d.lines || []).forEach((l) => { html += `<div class="row"><span>${esc(l.label)}</span><span>${esc(l.value)}</span></div>`; });
    (d.bars || []).forEach((b) => {
        html += `<div class="bar"><label><span>${esc(b.label)}</span><span>${esc(b.text ?? (b.value + '%'))}</span></label>
            <div class="track"><div class="fill" style="width:${Math.max(0, Math.min(100, b.value))}%;background:${esc(b.color || '#22c55e')}"></div>
            ${b.marker != null ? `<div class="marker" style="left:${b.marker}%"></div>` : ''}</div></div>`;
    });
    el.innerHTML = html;
    show(el, true);
}

function board(d) {
    const el = $('board');
    if (!d) return show(el, false);
    el.classList.toggle('compact', !!d.compact);
    let html = `<h2>${esc(d.title)}</h2><table><tr>${(d.columns || []).map((c) => `<th>${esc(c)}</th>`).join('')}</tr>`;
    (d.rows || []).forEach((r, i) => { html += `<tr class="${d.highlight === i + 1 ? 'hl' : ''}">${entries(r).map(([, c]) => `<td>${esc(c)}</td>`).join('')}</tr>`; });
    el.innerHTML = html + '</table>';
    show(el, true);
}

// ------------------------------------------------------------------ Countdown / Startampel
function countdown(d) {
    const el = $('countdown');
    let n = d.seconds;
    show(el, true);
    const render = () => {
        if (d.lights) {
            const lamps = [0, 1, 2].map((i) => `<div class="lamp ${n <= 0 ? 'green' : (i < d.seconds - n + 1 ? 'red' : '')}"></div>`).join('');
            el.innerHTML = `<div class="lights">${lamps}</div>`;
        } else el.textContent = n > 0 ? n : 'LOS!';
    };
    render();
    const t = setInterval(() => {
        n--;
        render();
        if (n < 0) { clearInterval(t); show(el, false); }
    }, 1000);
}

// ------------------------------------------------------------------ Angel-Minispiel
let fishGame = null;
function fishing(d) {
    const el = $('fishing');
    show(el, true);
    const diff = d.difficulty || 0.3;
    const H = 300, zoneH = Math.round(110 - diff * 60);
    const state = { zone: 100, zoneV: 0, fish: 150, fishTarget: 150, progress: 30, holding: false, done: false };
    $('fish-zone').style.height = zoneH + 'px';
    let last = performance.now();
    const step = (now) => {
        if (state.done) return;
        const dt = Math.min(0.05, (now - last) / 1000); last = now;
        if (Math.random() < dt * (1 + diff * 3)) state.fishTarget = Math.random() * (H - 30);
        state.fish += (state.fishTarget - state.fish) * dt * (1.5 + diff * 4);
        state.zoneV += (state.holding ? -900 : 700) * dt;
        state.zoneV = Math.max(-300, Math.min(300, state.zoneV));
        state.zone = Math.max(0, Math.min(H - zoneH, state.zone + state.zoneV * dt));
        if (state.zone === 0 || state.zone === H - zoneH) state.zoneV = 0;
        const inside = state.fish + 15 > state.zone && state.fish + 15 < state.zone + zoneH;
        state.progress += (inside ? 22 : -(14 + diff * 18)) * dt;
        $('fish-zone').style.top = state.zone + 'px';
        $('fish-icon').style.top = state.fish + 'px';
        $('fish-progress-fill').style.height = Math.max(0, Math.min(100, state.progress)) + '%';
        $('fish-progress-fill').style.background = inside ? '#22c55e' : '#f59e0b';
        if (state.progress >= 100 || state.progress <= 0) return endFishing(state.progress >= 100);
        requestAnimationFrame(step);
    };
    fishGame = state;
    requestAnimationFrame(step);
}
function endFishing(success) {
    if (!fishGame) return;
    fishGame.done = true;
    fishGame = null;
    show($('fishing'), false);
    post('fishResult', { success });
}

// ------------------------------------------------------------------ Arcade
let arcadeState = null;
function arcade(d) {
    show($('arcade'), true);
    $('arcade-title').textContent = d.title;
    $('arcade-score').textContent = '0';
    renderHighscores(d.highscores);
    arcadeState = { score: 0, over: false };
    const game = Arcade.start(d.game, $('arcade-canvas'), {
        score: (s) => { arcadeState.score = s; $('arcade-score').textContent = s; },
        over: (s) => { arcadeState.over = true; finishArcade(s); },
    });
    $('arcade-help').textContent = game.help + ' · ESC beenden';
}
function finishArcade(score) {
    if (!arcadeState || arcadeState.sent) return;
    arcadeState.sent = true;
    Arcade.stop();
    post('arcadeEnd', { score });
    setTimeout(() => { show($('arcade'), false); arcadeState = null; }, 6000);
}
function renderHighscores(list) {
    $('arcade-hs').innerHTML = (list || []).map((r) => `<li>${esc(r.name)} – ${esc(r.score)}</li>`).join('') || '<li>Noch keine Einträge</li>';
}

// ------------------------------------------------------------------ Karten
const RANK = { 11: 'B', 12: 'D', 13: 'K', 14: 'A' };
const SUIT = { c: '♣', d: '♦', h: '♥', s: '♠' };
const cardHtml = (c, small) => !c || c.hidden ? `<div class="card back ${small ? 'small' : ''}"></div>`
    : `<div class="card ${c.s === 'h' || c.s === 'd' ? 'red' : ''} ${small ? 'small' : ''}">${RANK[c.r] || c.r}${SUIT[c.s]}</div>`;

// ------------------------------------------------------------------ Tisch-Rahmen
let tableCtx = null;
let timerInt = null;
function setTimer(sec) {
    const el = $('table-timer');
    clearInterval(timerInt);
    if (sec == null) return show(el, false);
    let n = sec;
    show(el, true);
    el.textContent = `${n}s`;
    timerInt = setInterval(() => { n = Math.max(0, n - 1); el.textContent = `${n}s`; if (n <= 0) clearInterval(timerInt); }, 1000);
}
function table(d) {
    const el = $('table');
    if (!d) { tableCtx = null; setTimer(null); return show(el, false); }
    tableCtx = { ...d, myCards: tableCtx && tableCtx.id === d.id ? tableCtx.myCards : [] };
    $('table-title').textContent = d.label;
    $('table-currency').textContent = `Währung: ${d.currencyLabel}`;
    ['poker', 'blackjack', 'roulette'].forEach((k) => show($(k), k === d.kind));
    show(el, true);
    if (d.kind === 'roulette' && !tableCtx.rl) renderRoulette({ phase: 'idle', history: [], totals: [], minBet: 5, maxBet: 10000 });
}
document.querySelector('.table-head').addEventListener('click', (e) => {
    const act = e.target.dataset.act;
    if (act === 'hide') { show($('table'), false); post('tableHide'); }
    if (act === 'leave') post('tableLeave');
});

// ------------------------------------------------------------------ Poker
function pokerState(st) {
    if (!tableCtx) return;
    tableCtx.poker = st;
    const seats = entries(st.seats);
    const mine = seats.find(([, s]) => s.src === tableCtx.mySrc);
    const mySeat = mine && mine[0];
    const me = mine && mine[1];
    if (st.stage === 'waiting') tableCtx.myCards = [];
    setTimer(st.deadline);
    let html = `<div class="felt"><div class="cards">${(st.community || []).map((c) => cardHtml(c)).join('')}</div>
        <div class="pot">Pot: ${money(st.pot)} · ${esc(stageName(st.stage))} · Blinds ${st.sb}/${st.bb}</div>
        <div class="cards">${(me && me.inHand ? tableCtx.myCards : []).map((c) => cardHtml(c)).join('')}</div>`;
    if (st.winners && st.winners.length) html += `<div class="winners">${st.winners.map((w) => `${esc(w.name)} gewinnt ${money(w.amount)}${w.hand ? ' (' + esc(w.hand) + ')' : ''}`).join(' · ')}</div>`;
    html += '</div><div class="seats">';
    seats.forEach(([i, s]) => {
        html += `<div class="seat ${st.toAct === i ? 'turn' : ''} ${s.src === tableCtx.mySrc ? 'me' : ''} ${s.folded ? 'folded' : ''}">
            <div class="name">${esc(s.name)} ${st.dealer === i ? '<span class="badge">D</span>' : ''}</div>
            <div class="meta">Stack: ${money(s.stack)} · Einsatz: ${money(s.bet)}${s.allin ? ' · ALL-IN' : ''}${s.folded ? ' · Fold' : ''}</div>
            <div class="cards" style="justify-content:flex-start;min-height:0">${(s.cards || []).map((c) => cardHtml(c, true)).join('')}</div></div>`;
    });
    html += '</div>';
    const myTurn = mySeat && st.toAct === mySeat;
    const toCall = me ? Math.max(0, st.currentBet - me.bet) : 0;
    const minRaise = st.currentBet + st.minRaise;
    html += `<div class="actions">
        <button data-p="fold" ${myTurn ? '' : 'disabled'}>Fold</button>
        <button data-p="${toCall === 0 ? 'check' : 'call'}" ${myTurn ? '' : 'disabled'}>${toCall === 0 ? 'Check' : 'Call ' + money(Math.min(toCall, me ? me.stack : 0))}</button>
        <input type="number" id="pk-raise" value="${minRaise}" min="${minRaise}" step="${st.bb}">
        <button data-p="raise" class="primary" ${myTurn ? '' : 'disabled'}>Raise auf</button>
        <button data-p="allin" class="danger" ${myTurn ? '' : 'disabled'}>All-in</button>
        <span class="spacer"></span>
        <input type="number" id="pk-rebuy" placeholder="Nachkauf">
        <button data-p="rebuy" ${me && !me.inHand ? '' : 'disabled'}>Chips nachkaufen</button>
    </div>`;
    $('poker').innerHTML = html;
}
const stageName = (s) => ({ waiting: 'Warte auf Spieler', preflop: 'Pre-Flop', flop: 'Flop', turn: 'Turn', river: 'River', showdown: 'Showdown' }[s] || s);
$('poker').addEventListener('click', (e) => {
    const a = e.target.dataset.p;
    if (!a) return;
    if (a === 'rebuy') return post('pokerRebuy', { amount: Number($('pk-rebuy').value) });
    post('pokerAction', { action: a, amount: a === 'raise' ? Number($('pk-raise').value) : undefined });
});
function pokerCards(cards) {
    if (!tableCtx) return;
    tableCtx.myCards = cards;
    if (tableCtx.poker) pokerState(tableCtx.poker);
}

// ------------------------------------------------------------------ Blackjack
function bjState(st) {
    if (!tableCtx) return;
    setTimer(st.deadline);
    const seats = entries(st.seats);
    const mine = seats.find(([, s]) => s.src === tableCtx.mySrc);
    const mySeat = mine && mine[0];
    const me = mine && mine[1];
    const RES_TXT = { win: 'Gewonnen', lose: 'Verloren', push: 'Push', bust: 'Überkauft', blackjack: 'BLACKJACK!' };
    let html = `<div class="felt"><div class="pot">Dealer (${st.dealerValue || 0})</div><div class="cards">${(st.dealer || []).map((c) => cardHtml(c)).join('')}</div>
        <div class="pot">${esc({ idle: 'Warte auf Einsätze', betting: 'Einsätze bitte!', play: 'Spieler am Zug', dealer: 'Dealer zieht', settle: 'Auszahlung' }[st.phase] || st.phase)}</div></div><div class="seats">`;
    seats.forEach(([i, s]) => {
        const hands = entries(s.hands).map(([k, h]) => {
            const turn = st.turn && st.turn.seat === i && st.turn.hand === k;
            return `<div style="margin-top:4px;${turn ? 'outline:2px solid #f59e0b;border-radius:6px;padding:2px' : ''}">
                <div class="cards" style="justify-content:flex-start;min-height:0">${(h.cards || []).map((c) => cardHtml(c, true)).join('')}</div>
                <div class="meta">${h.value} · ${money(h.bet)} ${h.result ? `<b class="${['win', 'blackjack', 'push'].includes(h.result) ? 'result-win' : 'result-lose'}">${RES_TXT[h.result]}</b>` : ''}</div></div>`;
        }).join('');
        html += `<div class="seat ${st.turn && st.turn.seat === i ? 'turn' : ''} ${s.src === tableCtx.mySrc ? 'me' : ''}">
            <div class="name">Platz ${i}: ${esc(s.name)}</div><div class="meta">Einsatz: ${money(s.bet)}</div>${hands}</div>`;
    });
    html += '</div><div class="actions">';
    if ((st.phase === 'betting' || st.phase === 'idle') && me && !me.bet) {
        html += `<input type="number" id="bj-bet" value="${st.minBet}" min="${st.minBet}" max="${st.maxBet}"><button data-b="bet" class="primary">Setzen</button>`;
    }
    const turnHand = st.turn && st.turn.seat === mySeat && me && entries(me.hands).find(([k]) => k === st.turn.hand);
    if (st.phase === 'play' && turnHand) {
        const h = turnHand[1];
        const two = (h.cards || []).length === 2;
        const v = (c) => c.r === 14 ? 11 : Math.min(10, c.r);
        const canSplit = two && entries(me.hands).length < 2 && v(h.cards[0]) === v(h.cards[1]);
        html += `<button data-b="hit" class="primary">Karte (Hit)</button><button data-b="stand">Stehen</button>
            <button data-b="double" ${two ? '' : 'disabled'}>Verdoppeln</button><button data-b="split" ${canSplit ? '' : 'disabled'}>Teilen</button>`;
    }
    $('blackjack').innerHTML = html + '</div>';
}
$('blackjack').addEventListener('click', (e) => {
    const a = e.target.dataset.b;
    if (!a) return;
    if (a === 'bet') return post('bjBet', { amount: Number($('bj-bet').value) });
    post('bjAction', { action: a });
});

// ------------------------------------------------------------------ Roulette
const RED = new Set([1, 3, 5, 7, 9, 12, 14, 16, 18, 19, 21, 23, 25, 27, 30, 32, 34, 36]);
let rlChip = 25;
function renderRoulette(st) {
    if (!tableCtx) return;
    tableCtx.rl = st;
    setTimer(st.deadline);
    const myBets = tableCtx.rlBets || [];
    const chipOn = (kind, value) => {
        const sum = myBets.filter((b) => b.kind === kind && (b.value ?? null) === (value ?? null)).reduce((a, b) => a + b.amount, 0);
        return sum ? `<span class="chip">${sum}</span>` : '';
    };
    let cells = `<div class="rl-cell green" style="grid-row:1/4;grid-column:1" data-k="straight" data-v="0">0${chipOn('straight', 0)}</div>`;
    for (let col = 0; col < 12; col++) {
        for (let row = 0; row < 3; row++) {
            const n = col * 3 + (3 - row);
            cells += `<div class="rl-cell ${RED.has(n) ? 'red' : 'black'}" style="grid-row:${row + 1};grid-column:${col + 2}" data-k="straight" data-v="${n}">${n}${chipOn('straight', n)}</div>`;
        }
    }
    [3, 2, 1].forEach((c, row) => { cells += `<div class="rl-cell outside" style="grid-row:${row + 1};grid-column:14" data-k="column" data-v="${c}">2:1${chipOn('column', c)}</div>`; });
    [1, 2, 3].forEach((d) => { cells += `<div class="rl-cell outside" style="grid-row:4;grid-column:${2 + (d - 1) * 4}/span 4" data-k="dozen" data-v="${d}">${(d - 1) * 12 + 1}-${d * 12}${chipOn('dozen', d)}</div>`; });
    [['low', '1-18'], ['even', 'Gerade'], ['red', 'Rot'], ['black', 'Schwarz'], ['odd', 'Ungerade'], ['high', '19-36']].forEach(([k, l], i) => {
        cells += `<div class="rl-cell ${k === 'red' ? 'red' : k === 'black' ? 'black' : 'outside'}" style="grid-row:5;grid-column:${2 + i * 2}/span 2" data-k="${k}">${l}${chipOn(k)}</div>`;
    });
    const chips = [5, 25, 100, 500, 1000, 5000].filter((c) => c >= (st.minBet || 1) && c <= (st.maxBet || 1e9));
    if (!chips.includes(rlChip)) rlChip = chips[0];
    const total = myBets.reduce((a, b) => a + b.amount, 0);
    const phase = { idle: 'Setzen startet die Runde', betting: 'Einsätze bitte!', spinning: 'Rien ne va plus' }[st.phase] || st.phase;
    $('roulette').innerHTML = `<div class="rl-wrap"><div class="rl-board">${cells}</div><div class="rl-side">
        <div class="rl-result" id="rl-result">${st.result != null && st.phase !== 'betting' ? esc(st.result) : '–'}</div>
        <div class="pot">${esc(phase)}</div>
        <h3>Chip</h3><div class="chips">${chips.map((c) => `<button data-chip="${c}" class="${c === rlChip ? 'active' : ''}">${c}</button>`).join('')}</div>
        <p>Deine Einsätze: <b>${money(total)}</b></p>
        <button data-clear="1" ${st.phase === 'betting' && total ? '' : 'disabled'}>Einsätze zurücknehmen</button>
        <h3 style="margin-top:12px">Verlauf</h3><div class="history">${(st.history || []).map((n) => `<span style="background:${n === 0 ? '#15803d' : RED.has(n) ? '#b91c1c' : '#111827'}">${n}</span>`).join('')}</div>
        <h3 style="margin-top:12px">Tisch</h3>${(st.totals || []).map((t) => `<div>${esc(t.name)}: ${money(t.amount)}</div>`).join('')}
    </div></div>`;
}
$('roulette').addEventListener('click', (e) => {
    const t = e.target.closest('[data-k],[data-chip],[data-clear]');
    if (!t) return;
    if (t.dataset.chip) { rlChip = Number(t.dataset.chip); return renderRoulette(tableCtx.rl); }
    if (t.dataset.clear) return post('rouletteClear');
    post('rouletteBet', { kind: t.dataset.k, value: t.dataset.v != null ? Number(t.dataset.v) : null, amount: rlChip });
});
function rouletteSpin(n) {
    const el = $('rl-result');
    if (!el) return;
    let i = 0;
    const t = setInterval(() => {
        el.textContent = Math.floor(Math.random() * 37);
        if (++i > 60) { clearInterval(t); el.textContent = n; el.style.color = n === 0 ? '#22c55e' : RED.has(n) ? '#ef4444' : '#e5e7eb'; }
    }, 130);
}

// ------------------------------------------------------------------ Würfel
let diceTimer = null;
function dice(d) {
    const el = $('dice');
    show(el, true);
    const d1 = $('die1'), d2 = $('die2');
    const faces = ['⚀', '⚁', '⚂', '⚃', '⚄', '⚅'];
    d1.classList.add('rolling'); d2.classList.add('rolling');
    $('dice-info').innerHTML = d.players.map((p) => `${esc(p.name)} tippt <b>${esc(p.number)}</b>`).join('<br>');
    let i = 0;
    clearTimeout(diceTimer);
    const t = setInterval(() => {
        d1.textContent = faces[Math.floor(Math.random() * 6)];
        d2.textContent = faces[Math.floor(Math.random() * 6)];
        if (++i > 20) {
            clearInterval(t);
            d1.classList.remove('rolling'); d2.classList.remove('rolling');
            d1.textContent = faces[d.d1 - 1]; d2.textContent = faces[d.d2 - 1];
            const total = d.d1 + d.d2;
            const diff = d.players.map((p) => Math.abs(total - p.number));
            const res = diff[0] === diff[1] ? 'Unentschieden – Einsätze zurück' : `${esc(d.players[diff[0] < diff[1] ? 0 : 1].name)} gewinnt!`;
            $('dice-info').innerHTML += `<br>Summe: <b>${total}</b><br><b style="color:#22c55e">${res}</b>`;
            diceTimer = setTimeout(() => show(el, false), 4000);
        }
    }, 100);
}

// ------------------------------------------------------------------ Sounds & Kino-Ton
const sounds = {};
function sound(d) {
    let a = sounds[d.id];
    if (d.stop) { if (a) { a.pause(); delete sounds[d.id]; } return; }
    if (!a) { a = new Audio(d.url); a.loop = !!d.loop; sounds[d.id] = a; a.play().catch(() => {}); }
    a.volume = Math.max(0, Math.min(1, d.volume ?? 1));
}
function cinemaAudio(d) {
    const v = $('cinema-audio');
    if (!d) { v.pause(); v.removeAttribute('src'); v.load(); return; }
    if (v.getAttribute('src') !== d.url) v.src = d.url;
    v.volume = d.volume ?? 0.8;
    const seek = () => { if (Math.abs(v.currentTime - d.t) > 1.5) v.currentTime = d.t; v.play().catch(() => {}); };
    if (v.readyState >= 1) seek(); else v.onloadedmetadata = seek;
}

// ------------------------------------------------------------------ Nachrichten & Tastatur
const handlers = {
    hud, board, countdown, fishing, arcade, table, pokerState, pokerCards, bjState, dice, sound, cinemaAudio,
    arcadeHighscores: renderHighscores,
    rouletteState: renderRoulette,
    rouletteMyBets: (bets) => { if (tableCtx) { tableCtx.rlBets = bets || []; if (tableCtx.rl) renderRoulette(tableCtx.rl); } },
    rouletteSpin,
};
window.addEventListener('message', (e) => {
    const { action, data } = e.data || {};
    if (handlers[action]) handlers[action](data);
});

const GAME_KEYS = ['ArrowLeft', 'ArrowRight', 'ArrowUp', 'ArrowDown', ' '];
window.addEventListener('keydown', (e) => {
    if (fishGame && (e.key === ' ')) { fishGame.holding = true; e.preventDefault(); }
    if (arcadeState && !arcadeState.over && GAME_KEYS.includes(e.key)) { Arcade.key(e.key, true); e.preventDefault(); }
    if (e.key === 'Escape') {
        if (arcadeState && !arcadeState.sent) finishArcade(arcadeState.score);
        else if (fishGame) endFishing(false);
        else if (!$('table').classList.contains('hidden')) { show($('table'), false); post('tableHide'); }
        else post('close');
    }
});
window.addEventListener('keyup', (e) => {
    if (fishGame && e.key === ' ') fishGame.holding = false;
    if (arcadeState && GAME_KEYS.includes(e.key)) Arcade.key(e.key, false);
});
window.addEventListener('mousedown', () => { if (fishGame) fishGame.holding = true; });
window.addEventListener('mouseup', () => { if (fishGame) fishGame.holding = false; });
