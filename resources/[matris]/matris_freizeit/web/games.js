// Retro-Minispiele für die Arcade-Automaten: Tetris ("Block Drop"), Snake, Space Invaders
const Arcade = (() => {
    let current = null;

    function loop(game) {
        let last = performance.now();
        function frame(now) {
            if (current !== game) return;
            const dt = Math.min(0.05, (now - last) / 1000);
            last = now;
            game.update(dt);
            game.draw();
            if (!game.over) requestAnimationFrame(frame);
        }
        requestAnimationFrame(frame);
    }

    // ---------------------------------------------------------------- Tetris
    function tetris(ctx, cb) {
        const W = 10, H = 20, S = 30;
        const SHAPES = {
            I: [[1, 1, 1, 1]], O: [[1, 1], [1, 1]], T: [[0, 1, 0], [1, 1, 1]],
            S: [[0, 1, 1], [1, 1, 0]], Z: [[1, 1, 0], [0, 1, 1]], J: [[1, 0, 0], [1, 1, 1]], L: [[0, 0, 1], [1, 1, 1]],
        };
        const COLORS = { I: '#22d3ee', O: '#facc15', T: '#a855f7', S: '#22c55e', Z: '#ef4444', J: '#3b82f6', L: '#f97316' };
        const grid = Array.from({ length: H }, () => Array(W).fill(null));
        let piece, score = 0, lines = 0, acc = 0;
        const g = { over: false };
        const rand = () => { const k = Object.keys(SHAPES); const t = k[Math.floor(Math.random() * k.length)]; return { t, m: SHAPES[t].map(r => r.slice()), x: 3, y: 0 }; };
        const collide = (m, x, y) => m.some((row, j) => row.some((v, i) => v && (x + i < 0 || x + i >= W || y + j >= H || (y + j >= 0 && grid[y + j][x + i]))));
        const rotate = m => m[0].map((_, i) => m.map(r => r[i]).reverse());
        function lock() {
            piece.m.forEach((row, j) => row.forEach((v, i) => { if (v && piece.y + j >= 0) grid[piece.y + j][piece.x + i] = piece.t; }));
            let cleared = 0;
            for (let y = H - 1; y >= 0; y--) {
                if (grid[y].every(c => c)) { grid.splice(y, 1); grid.unshift(Array(W).fill(null)); cleared++; y++; }
            }
            if (cleared) { lines += cleared; score += [0, 100, 300, 500, 800][cleared]; cb.score(score); }
            piece = rand();
            if (collide(piece.m, piece.x, piece.y)) { g.over = true; cb.over(score); }
        }
        piece = rand();
        g.key = (k) => {
            if (g.over) return;
            if (k === 'ArrowLeft' && !collide(piece.m, piece.x - 1, piece.y)) piece.x--;
            if (k === 'ArrowRight' && !collide(piece.m, piece.x + 1, piece.y)) piece.x++;
            if (k === 'ArrowDown') { if (!collide(piece.m, piece.x, piece.y + 1)) { piece.y++; score += 1; cb.score(score); } else lock(); }
            if (k === 'ArrowUp') { const r = rotate(piece.m); if (!collide(r, piece.x, piece.y)) piece.m = r; else if (!collide(r, piece.x - 1, piece.y)) { piece.m = r; piece.x--; } }
            if (k === ' ') { while (!collide(piece.m, piece.x, piece.y + 1)) { piece.y++; score += 2; } cb.score(score); lock(); }
        };
        g.update = (dt) => {
            acc += dt;
            const speed = Math.max(0.08, 0.6 - lines * 0.02);
            if (acc >= speed) { acc = 0; if (!collide(piece.m, piece.x, piece.y + 1)) piece.y++; else lock(); }
        };
        g.draw = () => {
            ctx.fillStyle = '#05060a'; ctx.fillRect(0, 0, W * S, H * S);
            const cell = (x, y, c) => { ctx.fillStyle = c; ctx.fillRect(x * S + 1, y * S + 1, S - 2, S - 2); };
            grid.forEach((row, y) => row.forEach((t, x) => t && cell(x, y, COLORS[t])));
            let gy = piece.y; while (!collide(piece.m, piece.x, gy + 1)) gy++;
            piece.m.forEach((row, j) => row.forEach((v, i) => v && cell(piece.x + i, gy + j, 'rgba(255,255,255,.12)')));
            piece.m.forEach((row, j) => row.forEach((v, i) => v && cell(piece.x + i, piece.y + j, COLORS[piece.t])));
        };
        g.size = [W * S, H * S];
        g.help = '← → bewegen · ↑ drehen · ↓ schneller · LEERTASTE fallen lassen';
        return g;
    }

    // ---------------------------------------------------------------- Snake
    function snake(ctx, cb) {
        const N = 20, S = 20;
        let body = [{ x: 10, y: 10 }, { x: 9, y: 10 }, { x: 8, y: 10 }], dir = { x: 1, y: 0 }, next = dir, food, score = 0, acc = 0;
        const g = { over: false };
        const place = () => { do { food = { x: Math.floor(Math.random() * N), y: Math.floor(Math.random() * N) }; } while (body.some(b => b.x === food.x && b.y === food.y)); };
        place();
        g.key = (k) => {
            const m = { ArrowUp: { x: 0, y: -1 }, ArrowDown: { x: 0, y: 1 }, ArrowLeft: { x: -1, y: 0 }, ArrowRight: { x: 1, y: 0 } }[k];
            if (m && (m.x !== -dir.x || m.y !== -dir.y)) next = m;
        };
        g.update = (dt) => {
            acc += dt;
            const speed = Math.max(0.05, 0.14 - score * 0.002);
            if (acc < speed) return;
            acc = 0; dir = next;
            const head = { x: body[0].x + dir.x, y: body[0].y + dir.y };
            if (head.x < 0 || head.y < 0 || head.x >= N || head.y >= N || body.some(b => b.x === head.x && b.y === head.y)) { g.over = true; cb.over(score); return; }
            body.unshift(head);
            if (head.x === food.x && head.y === food.y) { score += 10; cb.score(score); place(); } else body.pop();
        };
        g.draw = () => {
            ctx.fillStyle = '#05060a'; ctx.fillRect(0, 0, N * S, N * S);
            ctx.fillStyle = '#ef4444'; ctx.fillRect(food.x * S + 3, food.y * S + 3, S - 6, S - 6);
            body.forEach((b, i) => { ctx.fillStyle = i === 0 ? '#86efac' : '#22c55e'; ctx.fillRect(b.x * S + 1, b.y * S + 1, S - 2, S - 2); });
        };
        g.size = [N * S, N * S];
        g.help = 'Pfeiltasten steuern';
        return g;
    }

    // ---------------------------------------------------------------- Space Invaders
    function invaders(ctx, cb) {
        const W = 480, H = 520;
        let px = W / 2, bullets = [], enemyBullets = [], enemies = [], dirX = 1, speed = 30, score = 0, wave = 1, cooldown = 0, lives = 3;
        const keys = {};
        const g = { over: false };
        function spawn() {
            enemies = [];
            for (let r = 0; r < 5; r++) for (let c = 0; c < 9; c++) enemies.push({ x: 50 + c * 44, y: 50 + r * 34, alive: true, row: r });
            speed = 30 + wave * 8;
        }
        spawn();
        g.key = (k, down = true) => { keys[k] = down; };
        g.update = (dt) => {
            if (keys.ArrowLeft) px = Math.max(20, px - 260 * dt);
            if (keys.ArrowRight) px = Math.min(W - 20, px + 260 * dt);
            cooldown -= dt;
            if (keys[' '] && cooldown <= 0) { bullets.push({ x: px, y: H - 50 }); cooldown = 0.35; }
            bullets.forEach(b => b.y -= 420 * dt); bullets = bullets.filter(b => b.y > 0);
            enemyBullets.forEach(b => b.y += 220 * dt); enemyBullets = enemyBullets.filter(b => b.y < H);
            let edge = false;
            const alive = enemies.filter(e => e.alive);
            alive.forEach(e => { e.x += dirX * speed * dt; if (e.x < 20 || e.x > W - 20) edge = true; });
            if (edge) { dirX *= -1; alive.forEach(e => e.y += 14); }
            if (Math.random() < dt * (0.8 + wave * 0.2) && alive.length) {
                const s = alive[Math.floor(Math.random() * alive.length)]; enemyBullets.push({ x: s.x, y: s.y + 10 });
            }
            bullets.forEach(b => alive.forEach(e => {
                if (e.alive && Math.abs(b.x - e.x) < 16 && Math.abs(b.y - e.y) < 12) { e.alive = false; b.y = -10; score += (5 - e.row) * 10; cb.score(score); }
            }));
            enemyBullets.forEach(b => { if (Math.abs(b.x - px) < 18 && b.y > H - 50 && b.y < H - 25) { b.y = H + 10; lives--; } });
            if (lives <= 0 || alive.some(e => e.y > H - 70)) { g.over = true; cb.over(score); return; }
            if (!alive.length) { wave++; score += 100; cb.score(score); spawn(); }
            speed += dt * 0.6;
        };
        g.draw = () => {
            ctx.fillStyle = '#05060a'; ctx.fillRect(0, 0, W, H);
            enemies.forEach(e => { if (!e.alive) return; ctx.fillStyle = ['#f472b6', '#a78bfa', '#60a5fa', '#34d399', '#facc15'][e.row]; ctx.fillRect(e.x - 14, e.y - 9, 28, 18); ctx.fillStyle = '#05060a'; ctx.fillRect(e.x - 8, e.y - 3, 4, 4); ctx.fillRect(e.x + 4, e.y - 3, 4, 4); });
            ctx.fillStyle = '#22c55e'; ctx.fillRect(px - 18, H - 40, 36, 12); ctx.fillRect(px - 4, H - 48, 8, 8);
            ctx.fillStyle = '#fff'; bullets.forEach(b => ctx.fillRect(b.x - 1, b.y - 6, 3, 10));
            ctx.fillStyle = '#ef4444'; enemyBullets.forEach(b => ctx.fillRect(b.x - 1, b.y - 6, 3, 10));
            ctx.fillStyle = '#9ca3af'; ctx.font = '14px monospace'; ctx.fillText(`Leben: ${lives}  Welle: ${wave}`, 10, H - 8);
        };
        g.size = [W, H];
        g.help = '← → bewegen · LEERTASTE schießen';
        g.keyUp = true;
        return g;
    }

    const GAMES = { tetris, snake, invaders };

    return {
        start(name, canvas, cb) {
            const ctx = canvas.getContext('2d');
            const game = GAMES[name](ctx, cb);
            canvas.width = game.size[0]; canvas.height = game.size[1];
            current = game;
            loop(game);
            return game;
        },
        stop() { current = null; },
        key(k, down) {
            if (!current || current.over) return;
            if (current.keyUp) current.key(k, down);
            else if (down) current.key(k);
        },
    };
})();
