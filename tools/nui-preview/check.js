#!/usr/bin/env node
/*
  NUI-Vorschau :: check.js
  Rauchtest im Browser (Playwright): oeffnet jede Vorschau, klickt alle Ansichten, Reiter und Ereignisse durch,
  prueft ESC (Fokus frei) und meldet JavaScript-Fehler. Optional Bildschirmfotos.

  Aufruf:  node tools/nui-preview/check.js [--shots <ordner>] [id ...]
*/
'use strict';
const fs = require('fs');
const path = require('path');
const { chromium } = require('playwright');

const ROOT = path.resolve(__dirname, '..', '..');
const OUT = path.join(ROOT, 'docs', 'ui-preview');
const args = process.argv.slice(2);
let shots = null;
const si = args.indexOf('--shots');
if (si >= 0) { shots = path.resolve(args[si + 1]); args.splice(si, 2); fs.mkdirSync(shots, { recursive: true }); }
const only = args;

(async () => {
  const browser = await chromium.launch();
  const page = await browser.newPage({ viewport: { width: 1440, height: 900 } });
  let failed = 0;
  const files = fs.readdirSync(OUT).filter((f) => f.endsWith('.html') && f !== 'index.html' && (!only.length || only.includes(f.replace(/\.html$/, ''))));
  for (const f of files) {
    const id = f.replace(/\.html$/, '');
    const errors = [];
    const onErr = (e) => errors.push(String(e.message || e));
    const onConsole = (m) => { if (m.type() === 'error' && !/Failed to load resource|ERR_/.test(m.text())) errors.push('console: ' + m.text()); };
    page.on('pageerror', onErr);
    page.on('console', onConsole);
    await page.goto('file://' + path.join(OUT, f));
    await page.waitForTimeout(500);
    const scenes = await page.$$eval('.pv-bar .pv-sec', (secs) => secs.filter((s) => /Ansichten/.test(s.textContent)).flatMap((s) => [...s.querySelectorAll('.pv-btn')].map((b) => b.textContent)));
    let n = 0;
    for (let i = 0; i < Math.max(1, scenes.length); i++) {
      if (scenes.length) {
        await page.evaluate((idx) => {
          const sec = [...document.querySelectorAll('.pv-bar .pv-sec')].find((s) => /Ansichten/.test(s.textContent));
          sec.querySelectorAll('.pv-btn')[idx].click();
        }, i);
        await page.waitForTimeout(350);
      }
      const tabs = await page.$$('#tabs .rm-tab');
      for (let t = 0; t < Math.max(1, tabs.length); t++) {
        if (tabs.length) {
          const cur = await page.$$('#tabs .rm-tab');
          if (cur[t]) { await cur[t].click(); await page.waitForTimeout(450); }
        }
        if (shots) await page.screenshot({ path: path.join(shots, `${id}-${String(++n).padStart(2, '0')}.png`) });
      }
    }
    // ESC schliesst und gibt den Fokus frei (vor den Ereignissen: Angebote/Proben fangen ESC zuerst ab)
    if (scenes.length) {
      await page.evaluate(() => {
        const sec = [...document.querySelectorAll('.pv-bar .pv-sec')].find((s) => /Ansichten/.test(s.textContent));
        sec.querySelectorAll('.pv-btn')[0].click();
      });
      await page.waitForTimeout(350);
      await page.evaluate(() => { const c = document.getElementById('content'); if (c) c.focus(); });
      await page.keyboard.press('Escape');
      await page.waitForTimeout(150);
      const st = await page.$eval('.pv-status', (s) => s.className);
      const closedOk = /off/.test(st) || id === 'notify';
      if (!closedOk && id !== 'ox_target') errors.push('ESC hat das Fenster nicht geschlossen (' + st + ')');
    }
    // Ereignisse
    const evCount = await page.$$eval('.pv-btn.alt', (b) => b.length);
    for (let e = 0; e < evCount; e++) {
      await page.evaluate((idx) => document.querySelectorAll('.pv-btn.alt')[idx].click(), e);
      await page.waitForTimeout(450);
      if (shots) await page.screenshot({ path: path.join(shots, `${id}-ev${e + 1}.png`) });
    }
    // Hinweise muessen nach dem Einblenden sichtbar bleiben (nicht nur waehrend der Animation)
    if (id === 'notify') {
      await page.evaluate(() => document.querySelectorAll('.pv-btn.alt')[0].click());
      await page.waitForTimeout(1200);
      const visible = await page.$$eval('#rm-notify-stack > *', (els) => els.filter((e) => Number(getComputedStyle(e).opacity) > 0.5 && e.getBoundingClientRect().right <= window.innerWidth).length);
      if (!visible) errors.push('Kein Hinweis sichtbar 1,2 s nach dem Einblenden');
    }
    page.off('pageerror', onErr);
    page.off('console', onConsole);
    const uniq = [...new Set(errors)];
    if (uniq.length) failed++;
    console.log(`${uniq.length ? 'FEHLER' : 'ok    '} ${id}: ${scenes.length} Ansichten, ${evCount} Ereignisse${uniq.length ? '\n    ' + uniq.join('\n    ') : ''}`);
  }
  await browser.close();
  process.exit(failed ? 1 : 0);
})();
