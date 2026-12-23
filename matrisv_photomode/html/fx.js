/* Bildeffekte in WebGL. Dieselbe Pipeline rechnet die Live-Vorschau (Quelle: Spielbild)
   und das fertige Foto (Quelle: Screenshot), damit beide gleich aussehen. */

const FX = (() => {
    const VERTEX = `
        attribute vec2 p; varying vec2 uv;
        void main() { uv = p * 0.5 + 0.5; gl_Position = vec4(p, 0.0, 1.0); }`;

    const HEAD = `
        precision highp float;
        varying vec2 uv;
        uniform sampler2D src; uniform vec2 texel;
        float luma(vec3 c) { return dot(c, vec3(0.2126, 0.7152, 0.0722)); }`;

    const COPY = `${HEAD} void main() { gl_FragColor = vec4(texture2D(src, uv).rgb, 1.0); }`;

    // Nur Lichter durchlassen (Grundlage für Halation und Lens-Flare)
    const BRIGHT = `${HEAD}
        void main() {
            vec3 c = texture2D(src, uv).rgb;
            gl_FragColor = vec4(c * smoothstep(0.72, 0.98, luma(c)), 1.0);
        }`;

    const BLUR = `${HEAD}
        uniform vec2 dir;
        void main() {
            vec2 d = dir * texel;
            vec3 c = texture2D(src, uv).rgb * 0.227027;
            c += (texture2D(src, uv + d * 1.384615).rgb + texture2D(src, uv - d * 1.384615).rgb) * 0.316216;
            c += (texture2D(src, uv + d * 3.230769).rgb + texture2D(src, uv - d * 3.230769).rgb) * 0.070270;
            gl_FragColor = vec4(c, 1.0);
        }`;

    const FINAL = `${HEAD}
        uniform sampler2D soft, wide, glow, streak;
        uniform float aspect, time, gain, brightness, contrast, saturation;
        uniform float vignette, bokeh, grain, halation, chroma, flare;
        uniform float tilt, tiltPos, tiltWidth, tiltAngle;
        uniform float splitAmt, motion, motionSubject;
        uniform vec3 splitShadow, splitLight, flareColor;
        uniform vec4 motionVec;   // xy = Richtung, zw = Mittelpunkt
        uniform float motionRadius;
        uniform vec4 plates[8];
        uniform float peaking, zebra;

        float hash(vec2 p) {
            vec3 q = fract(vec3(p.xyx) * 0.1031);
            q += dot(q, q.yzx + 33.33);
            return fract((q.x + q.y) * q.z);
        }

        vec2 censor(vec2 p) {
            for (int i = 0; i < 8; i++) {
                vec4 r = plates[i];
                if (r.z > 0.0 && p.x >= r.x && p.y >= r.y && p.x <= r.x + r.z && p.y <= r.y + r.w) {
                    // höchstens 4 x 2 Felder, damit nichts lesbar bleibt
                    vec2 cell = r.zw / vec2(4.0, 2.0);
                    return r.xy + (floor((p - r.xy) / cell) + 0.5) * cell;
                }
            }
            return p;
        }

        float blurMask(vec2 p) {
            float m = 0.0;
            if (tilt > 0.0) {
                vec2 q = (p - vec2(0.5, 1.0 - tiltPos)) * vec2(aspect, 1.0);
                float d = abs(q.y * cos(tiltAngle) - q.x * sin(tiltAngle));
                m = max(m, tilt * smoothstep(tiltWidth * 0.5, tiltWidth * 0.5 + 0.28, d));
            }
            if (bokeh > 0.0) {
                float d = length((p - 0.5) * vec2(min(aspect, 1.6), 1.0));
                m = max(m, bokeh * smoothstep(0.28, 0.85, d));
            }
            return m;
        }

        vec3 scene(vec2 p) {
            p = censor(clamp(p, 0.0, 1.0));
            vec3 c = texture2D(src, p).rgb;
            float m = blurMask(p);
            if (m > 0.0) {
                vec3 s = texture2D(soft, p).rgb;
                c = m < 0.5 ? mix(c, s, m * 2.0) : mix(s, texture2D(wide, p).rgb, m * 2.0 - 1.0);
            }
            if (motion > 0.0) {
                float inside = 1.0 - smoothstep(0.75, 1.15, length((p - motionVec.zw) * vec2(aspect, 1.0)) / max(motionRadius, 0.001));
                float amount = motion * mix(1.0 - inside, inside, motionSubject);
                if (amount > 0.01) {
                    vec3 sum = vec3(0.0);
                    for (int i = 0; i < 16; i++) {
                        sum += texture2D(src, censor(clamp(p + motionVec.xy * amount * (float(i) / 15.0 - 0.5), 0.0, 1.0))).rgb;
                    }
                    c = mix(c, sum / 16.0, min(amount * 3.0, 1.0));
                }
            }
            return c;
        }

        void main() {
            vec2 off = uv - 0.5;
            vec3 c = scene(uv);
            if (chroma > 0.0) {
                vec2 d = off * dot(off, off) * chroma * 0.045;
                c.r = scene(uv + d).r;
                c.b = scene(uv - d).b;
            }

            float raw = luma(texture2D(src, uv).rgb) * gain;
            c *= gain;
            if (halation > 0.0) c += texture2D(glow, uv).rgb * vec3(1.0, 0.38, 0.16) * halation * 1.4;
            if (flare > 0.0) c += luma(texture2D(streak, uv).rgb) * flareColor * flare * 2.6;

            c += brightness * 0.35;
            c = (c - 0.5) * (1.0 + contrast * (contrast > 0.0 ? 0.9 : 0.6)) + 0.5;
            float l = luma(c);
            c = mix(vec3(l), c, 1.0 + saturation);

            if (splitAmt > 0.0) {
                float w = smoothstep(0.15, 0.85, l);
                vec3 tone = mix(splitShadow, splitLight, w);
                // Tönung ohne Helligkeitsverschiebung
                c = mix(c, c + (tone - luma(tone)) * 0.55, splitAmt);
            }
            if (vignette > 0.0) c *= 1.0 - vignette * smoothstep(0.25, 0.95, length(off * vec2(mix(1.0, aspect, 0.4), 1.0)) * 1.25);
            if (grain > 0.0) {
                float n = hash(gl_FragCoord.xy + time * 61.7) + hash(gl_FragCoord.xy * 0.5 + time * 23.1) - 1.0;
                c += n * grain * 0.16 * (1.0 - 0.6 * abs(2.0 * clamp(l, 0.0, 1.0) - 1.0));
            }
            c = clamp(c, 0.0, 1.0);

            if (peaking > 0.0) {
                float a = luma(texture2D(src, uv + vec2(texel.x, 0.0)).rgb) - luma(texture2D(src, uv - vec2(texel.x, 0.0)).rgb);
                float b = luma(texture2D(src, uv + vec2(0.0, texel.y)).rgb) - luma(texture2D(src, uv - vec2(0.0, texel.y)).rgb);
                c = mix(c, vec3(1.0, 0.18, 0.28), smoothstep(0.16, 0.30, sqrt(a * a + b * b)));
            }
            if (zebra > 0.0 && max(raw, luma(c)) > 0.96) {
                c = mix(c, vec3(0.0), step(0.5, fract((gl_FragCoord.x + gl_FragCoord.y - time * 20.0) / 12.0)) * 0.8);
            }
            gl_FragColor = vec4(c, 1.0);
        }`;

    const PLACEHOLDER = [254, 1, 253, 255];
    let canvas, gl, programs, quad, gameTexture, imageTexture;
    let targets = {}, size = '';

    function compile(fragment) {
        const program = gl.createProgram();
        for (const [type, source] of [[gl.VERTEX_SHADER, VERTEX], [gl.FRAGMENT_SHADER, fragment]]) {
            const shader = gl.createShader(type);
            gl.shaderSource(shader, source);
            gl.compileShader(shader);
            if (!gl.getShaderParameter(shader, gl.COMPILE_STATUS)) throw new Error(gl.getShaderInfoLog(shader));
            gl.attachShader(program, shader);
        }
        gl.bindAttribLocation(program, 0, 'p');
        gl.linkProgram(program);
        if (!gl.getProgramParameter(program, gl.LINK_STATUS)) throw new Error(gl.getProgramInfoLog(program));
        const uniforms = {};
        const count = gl.getProgramParameter(program, gl.ACTIVE_UNIFORMS);
        for (let i = 0; i < count; i++) {
            const info = gl.getActiveUniform(program, i);
            uniforms[info.name.replace('[0]', '')] = { at: gl.getUniformLocation(program, info.name), type: info.type };
        }
        return { program, uniforms };
    }

    function texture(filter) {
        const t = gl.createTexture();
        gl.bindTexture(gl.TEXTURE_2D, t);
        gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MIN_FILTER, filter);
        gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MAG_FILTER, filter);
        gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_S, gl.CLAMP_TO_EDGE);
        gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_T, gl.CLAMP_TO_EDGE);
        return t;
    }

    function target(name, w, h) {
        w = Math.max(1, Math.round(w)); h = Math.max(1, Math.round(h));
        const old = targets[name];
        if (old && old.w === w && old.h === h) return old;
        if (old) { gl.deleteTexture(old.texture); gl.deleteFramebuffer(old.buffer); }
        const t = texture(gl.LINEAR);
        gl.texImage2D(gl.TEXTURE_2D, 0, gl.RGBA, w, h, 0, gl.RGBA, gl.UNSIGNED_BYTE, null);
        const buffer = gl.createFramebuffer();
        gl.bindFramebuffer(gl.FRAMEBUFFER, buffer);
        gl.framebufferTexture2D(gl.FRAMEBUFFER, gl.COLOR_ATTACHMENT0, gl.TEXTURE_2D, t, 0);
        return (targets[name] = { texture: t, buffer, w, h });
    }

    function draw(name, to, values) {
        const { program, uniforms } = programs[name];
        gl.useProgram(program);
        gl.bindFramebuffer(gl.FRAMEBUFFER, to ? to.buffer : null);
        gl.viewport(0, 0, to ? to.w : canvas.width, to ? to.h : canvas.height);
        let unit = 0;
        for (const [key, value] of Object.entries(values)) {
            const u = uniforms[key];
            if (!u) continue;
            if (u.type === gl.SAMPLER_2D) {
                gl.activeTexture(gl.TEXTURE0 + unit);
                gl.bindTexture(gl.TEXTURE_2D, value);
                gl.uniform1i(u.at, unit++);
            } else if (u.type === gl.FLOAT) gl.uniform1f(u.at, value);
            else if (u.type === gl.FLOAT_VEC2) gl.uniform2fv(u.at, value);
            else if (u.type === gl.FLOAT_VEC3) gl.uniform3fv(u.at, value);
            else gl.uniform4fv(u.at, value);
        }
        gl.drawArrays(gl.TRIANGLES, 0, 3);
    }

    function blur(from, name, w, h, steps) {
        const a = target(`${name}A`, w, h), b = target(`${name}B`, w, h);
        let input = from;
        for (const [x, y] of steps) {
            const out = input === a.texture ? b : a;
            draw('blur', out, { src: input, texel: [1 / w, 1 / h], dir: [x, y] });
            input = out.texture;
        }
        return input;
    }

    function init(element) {
        canvas = element;
        gl = canvas.getContext('webgl', { alpha: false, antialias: false, depth: false, powerPreference: 'high-performance' });
        if (!gl) return false;
        try {
            programs = { copy: compile(COPY), bright: compile(BRIGHT), blur: compile(BLUR), final: compile(FINAL) };
        } catch (error) {
            console.error('[photomode] Shader:', error);
            gl = null;
            return false;
        }
        quad = gl.createBuffer();
        gl.bindBuffer(gl.ARRAY_BUFFER, quad);
        gl.bufferData(gl.ARRAY_BUFFER, new Float32Array([-1, -1, 3, -1, -1, 3]), gl.STATIC_DRAW);
        gl.enableVertexAttribArray(0);
        gl.vertexAttribPointer(0, 2, gl.FLOAT, false, 0, 0);
        return true;
    }

    /* FiveM erkennt diese Folge von WRAP_T-Werten und legt das Spielbild auf die Textur.
       Außerhalb des Spiels bleibt die Platzhalterfarbe stehen. */
    function bindGame() {
        if (gameTexture) return;
        gameTexture = texture(gl.LINEAR);
        gl.texImage2D(gl.TEXTURE_2D, 0, gl.RGBA, 1, 1, 0, gl.RGBA, gl.UNSIGNED_BYTE, new Uint8Array(PLACEHOLDER));
        for (const wrap of [gl.CLAMP_TO_EDGE, gl.MIRRORED_REPEAT, gl.REPEAT, gl.CLAMP_TO_EDGE]) {
            gl.texParameterf(gl.TEXTURE_2D, gl.TEXTURE_WRAP_T, wrap);
        }
    }

    function releaseGame() {
        if (!gl || !gameTexture) return;
        gl.deleteTexture(gameTexture);
        gameTexture = null;
    }

    function setImage(image) {
        if (!imageTexture) imageTexture = texture(gl.LINEAR);
        gl.bindTexture(gl.TEXTURE_2D, imageTexture);
        gl.pixelStorei(gl.UNPACK_FLIP_Y_WEBGL, true);
        gl.texImage2D(gl.TEXTURE_2D, 0, gl.RGBA, gl.RGBA, gl.UNSIGNED_BYTE, image);
        gl.pixelStorei(gl.UNPACK_FLIP_Y_WEBGL, false);
    }

    function clearImage() {
        if (gl && imageTexture) gl.deleteTexture(imageTexture);
        imageTexture = null;
    }

    const rgb = (hex) => [1, 3, 5].map((i) => parseInt(hex.slice(i, i + 2), 16) / 255);

    /** Zeichnet ein Bild. source: 'game' | 'image', p: Einstellungen, extra: { gain, regions, preview } */
    function render(source, w, h, p, extra) {
        if (!gl) return false;
        if (source === 'game') bindGame();
        const src = source === 'game' ? gameTexture : imageTexture;
        if (canvas.width !== w || canvas.height !== h) { canvas.width = w; canvas.height = h; }

        const none = src;
        let soft = none, wide = none, glow = none, streak = none;
        if (p.tilt > 0 || p.bokeh > 0) {
            soft = blur(src, 'soft', w / 2, h / 2, [[1, 0], [0, 1], [1.6, 0], [0, 1.6]]);
            wide = blur(soft, 'wide', w / 4, h / 4, [[1.5, 0], [0, 1.5], [3, 0], [0, 3], [4, 0], [0, 4]]);
        }
        if (p.halation > 0 || p.flare > 0) {
            const bright = target('bright', w / 4, h / 4);
            draw('bright', bright, { src });
            if (p.halation > 0) glow = blur(bright.texture, 'glow', w / 4, h / 4, [[1.5, 0], [0, 1.5], [3.5, 0], [0, 3.5]]);
            if (p.flare > 0) streak = blur(bright.texture, 'streak', w / 4, h / 8, [[2, 0], [6, 0], [18, 0], [40, 0]]);
        }

        const plates = new Float32Array(32);
        const regions = extra.regions || {};
        (regions.plates || []).slice(0, 8).forEach((r, i) => plates.set([r.x, 1 - r.y - r.h, r.w, r.h], i * 4));

        // Bewegungsrichtung aus dem Spiel, Länge auf ein sinnvolles Maß begrenzt
        const m = regions.motion;
        let vec = [0.12, 0, 0.5, 0.5], radius = 0.25;
        if (m) {
            const len = Math.hypot(m.dx, m.dy) || 1;
            vec = [m.dx / len * 0.16, -m.dy / len * 0.16, m.x, 1 - m.y];
            radius = m.r;
        }

        const preview = extra.preview ? 1 : 0;
        draw('final', null, {
            src, soft, wide, glow, streak, texel: [1 / w, 1 / h], aspect: w / h,
            time: (performance.now() / 1000) % 100, gain: Math.pow(2, p.exposure) * (extra.gain || 1),
            brightness: p.brightness, contrast: p.contrast, saturation: p.saturation,
            vignette: p.vignette, bokeh: p.bokeh, grain: p.grain, halation: p.halation, chroma: p.chroma, flare: p.flare,
            tilt: p.tilt, tiltPos: p.tiltPos, tiltWidth: p.tiltWidth, tiltAngle: p.tiltAngle * Math.PI / 180,
            splitAmt: p.splitAmt, splitShadow: rgb(p.splitShadow), splitLight: rgb(p.splitLight), flareColor: rgb(p.flareColor),
            motion: p.motion, motionSubject: p.motionMode === 'subject' ? 1 : 0, motionVec: vec, motionRadius: radius,
            plates, peaking: preview && p.peaking ? 1 : 0, zebra: preview && p.zebra ? 1 : 0,
        });
        return true;
    }

    /** Mittlere Helligkeit (0..1) eines Bereichs im unbearbeiteten Spielbild, null ohne Spielbild. */
    function measure(region) {
        if (!gl) return null;
        bindGame();
        const small = target('meter', 128, 72);
        draw('copy', small, { src: gameTexture });
        const x = Math.max(0, Math.floor((region.x - region.r * 0.56) * 128));
        const y = Math.max(0, Math.floor((1 - region.y - region.r) * 72));
        const w = Math.min(128 - x, Math.max(2, Math.ceil(region.r * 1.12 * 128)));
        const h = Math.min(72 - y, Math.max(2, Math.ceil(region.r * 2 * 72)));
        if (w < 1 || h < 1) return null;
        const px = new Uint8Array(w * h * 4);
        gl.readPixels(x, y, w, h, gl.RGBA, gl.UNSIGNED_BYTE, px);
        let sum = 0;
        for (let i = 0; i < px.length; i += 4) sum += px[i] * 0.2126 + px[i + 1] * 0.7152 + px[i + 2] * 0.0722;
        return sum / (w * h) / 255;
    }

    /** Prüft, ob FiveM die Textur wirklich mit dem Spielbild belegt hat. */
    function hasGame() {
        if (!gl) return false;
        bindGame();
        const small = target('meter', 128, 72);
        draw('copy', small, { src: gameTexture });
        const px = new Uint8Array(4);
        for (const [x, y] of [[4, 4], [64, 36], [120, 60]]) {
            gl.readPixels(x, y, 1, 1, gl.RGBA, gl.UNSIGNED_BYTE, px);
            if (px[0] < 250 || px[1] > 5 || px[2] < 250) return true;
        }
        return false;
    }

    return { init, render, measure, hasGame, setImage, clearImage, releaseGame, get ready() { return !!gl; } };
})();
