// Prüft die Bewegung: weiches Ausblenden von Blättern und Dialogen (data-leaving),
// Schrittwechsel vorwärts/zurück, Tag-/Nacht-Himmel und „Bewegung reduzieren“.
// Aufruf: node e2e/motion.cjs <url> <ausgabe-ordner>
const { chromium } = require('playwright');
const fs = require('fs');

const url = process.argv[2] || 'http://localhost:4173/';
const out = (process.argv[3] || 'screenshots') + '/';
fs.mkdirSync(out, { recursive: true });
const NAMES = ['Adham', 'Neco', 'Lena', 'Tim', 'Sara', 'Jonas', 'Mia', 'Paul'];
const LEAVE_MAX_MS = 600; // spätestens dann muss das Element weg sein

const results = [];
const errors = [];
const ok = (name, detail = '') => {
  results.push({ name, pass: true });
  console.log(`OK     ${name}${detail ? ' – ' + detail : ''}`);
};
const bad = (name, detail) => {
  results.push({ name, pass: false, detail });
  console.log(`FEHLER ${name} – ${detail}`);
};
const skip = (name, detail) => {
  results.push({ name, pass: true, skipped: true });
  console.log(`--     ${name} – übersprungen: ${detail}`);
};
/** Führt eine Prüfung aus; Ausnahmen zählen als Fehlschlag, der Rest läuft weiter. */
const check = async (name, fn) => {
  try {
    const r = await fn();
    if (r === undefined || r === true) ok(name);
    else if (typeof r === 'string') ok(name, r);
    else if (r && r.skip) skip(name, r.skip);
    else if (r && r.fail) bad(name, r.fail);
    else bad(name, JSON.stringify(r));
  } catch (e) {
    bad(name, String(e && e.message ? e.message.split('\n')[0] : e));
  }
};

async function newPage(browser, reducedMotion, tag) {
  const ctx = await browser.newContext({
    viewport: { width: 390, height: 844 },
    deviceScaleFactor: 2,
    hasTouch: true,
    isMobile: true,
    reducedMotion,
  });
  const p = await ctx.newPage();
  p.on('pageerror', (e) => errors.push(`[${tag}] pageerror: ${e.message}`));
  p.on('console', (m) => m.type() === 'error' && errors.push(`[${tag}] console: ${m.text()}`));
  return { ctx, p };
}

/** Startseite → Spielerliste mit allen Namen (bleibt auf der Spielerliste stehen) */
async function toSetup(p) {
  await p.goto(url);
  await p.getByText(/^Spieler \(/).click();
  for (const name of NAMES) {
    await p.getByPlaceholder('Name eingeben').fill(name);
    await p.keyboard.press('Enter');
  }
}

/** Von der Spielerliste bis in den Spielbildschirm (wie playthrough.cjs) */
async function toGame(p) {
  await p.getByLabel('Zurück').click();
  await p.getByRole('button', { name: 'Spiel starten' }).click();
  for (let i = 0; i < NAMES.length; i++) {
    await p.locator('.deal-card').click();
    await p.getByRole('button', { name: /Weitergeben|Fertig/ }).click();
  }
  await p.getByRole('button', { name: 'Start' }).click();
  await p.locator('.screen--game .game__body').first().waitFor();
}

/**
 * Startet im Browser eine Beobachtung (pro Frame) für `sel`, schließt dann per `close`
 * und wertet aus: war das Element kurz in [data-leaving], hat es dabei keine Klicks
 * angenommen und war es rechtzeitig weg?
 */
async function checkLeave(p, sel, close) {
  const el = p.locator(sel).first();
  await el.waitFor({ state: 'visible' });
  await p.waitForTimeout(600); // Einblenden abwarten
  await p.evaluate((sel) => {
    const probe = { t0: performance.now(), leaveAt: null, goneAt: null, frames: 0, leavingFrames: 0, hits: [], pe: new Set(), noLeaveButThere: 0 };
    window.__leaveProbe = probe;
    const tick = () => {
      const now = performance.now();
      const node = document.querySelector(sel);
      if (!node) {
        if (probe.goneAt === null) probe.goneAt = now;
        probe.done = true;
        return;
      }
      probe.frames++;
      const wrap = node.closest('[data-leaving]');
      if (wrap) {
        probe.leavingFrames++;
        if (probe.leaveAt === null) probe.leaveAt = now;
        probe.pe.add(getComputedStyle(node).pointerEvents);
        const r = node.getBoundingClientRect();
        // nur Punkte prüfen, die noch im Bildschirm liegen
        const pts = [
          [r.left + r.width / 2, r.top + Math.min(r.height / 2, 40)],
          [r.left + r.width / 2, r.top + r.height / 2],
        ].filter(([x, y]) => x >= 0 && y >= 0 && x < innerWidth && y < innerHeight);
        for (const [x, y] of pts) {
          const hit = document.elementFromPoint(x, y);
          if (hit && wrap.contains(hit)) probe.hits.push(`${hit.tagName.toLowerCase()}.${hit.className}`);
        }
      } else if (probe.leaveAt !== null) {
        probe.noLeaveButThere++;
      }
      if (now - probe.t0 > 4000) {
        probe.done = true;
        return;
      }
      requestAnimationFrame(tick);
    };
    requestAnimationFrame(tick);
  }, sel);
  await close();
  await p.waitForFunction(() => window.__leaveProbe && window.__leaveProbe.done, null, { timeout: 8000 });
  const r = await p.evaluate(() => {
    const x = window.__leaveProbe;
    return { ...x, pe: [...x.pe] };
  });
  const problems = [];
  if (r.leaveAt === null) problems.push('nie mit data-leaving im DOM gesehen (verschwindet schlagartig)');
  if (r.goneAt === null) problems.push('nach 4 s noch im DOM');
  const leaveMs = r.leaveAt !== null && r.goneAt !== null ? Math.round(r.goneAt - r.leaveAt) : null;
  if (leaveMs !== null && leaveMs > LEAVE_MAX_MS) problems.push(`erst nach ${leaveMs} ms entfernt (> ${LEAVE_MAX_MS} ms)`);
  if (r.hits.length) problems.push(`nimmt beim Ausblenden Klicks an (${[...new Set(r.hits)].slice(0, 3).join(', ')})`);
  if (r.pe.some((v) => v !== 'none')) problems.push(`pointer-events beim Ausblenden: ${r.pe.join(', ')}`);
  if (r.noLeaveButThere) problems.push('data-leaving verschwand wieder, Element blieb');
  if (problems.length) return { fail: problems.join('; ') };
  return `${r.leavingFrames} Frames mit data-leaving, nach ${leaveMs} ms entfernt`;
}

/** Liest Name und erstes Keyframe-transform der Einblend-Animation von .game__body */
async function stepAnimInfo(p) {
  return p.evaluate(() => {
    const body = document.querySelector('.game__body');
    if (!body) return null;
    const name = getComputedStyle(body).animationName;
    let fromTransform = null;
    const running = body.getAnimations().find((a) => a.animationName === name);
    if (running) {
      const kf = running.effect.getKeyframes();
      fromTransform = (kf.find((k) => k.offset === 0) || kf[0] || {}).transform || null;
    }
    if (!fromTransform) {
      // Animation schon vorbei → Keyframes aus den Stylesheets lesen
      const walk = (rules) => {
        for (const rule of rules) {
          if (rule.type === CSSRule.KEYFRAMES_RULE && rule.name === name) {
            for (const k of rule.cssRules) if (/from|0%/.test(k.keyText)) return k.style.transform;
          }
          if (rule.cssRules) {
            const f = walk(rule.cssRules);
            if (f) return f;
          }
        }
        return null;
      };
      for (const s of document.styleSheets) {
        try {
          fromTransform = walk(s.cssRules) || fromTransform;
        } catch {
          /* fremdes Stylesheet */
        }
        if (fromTransform) break;
      }
    }
    return { name, cls: body.className, fromTransform };
  });
}
const dxOf = (t) => {
  const m = /translateX\((-?[\d.]+)px\)/.exec(t || '') || /translate\((-?[\d.]+)px/.exec(t || '');
  return m ? Number(m[1]) : null;
};

/** Ein Spielschritt weiter (wie playthrough.cjs, nur ohne Strategie) */
async function stepForward(p) {
  const pick = p.getByRole('button', { name: 'Auswahl treffen' });
  if (await pick.isVisible().catch(() => false)) {
    await pick.click();
    const none = p.locator('.pcell--none');
    const cells = p.locator('.player-grid .pcell:not(.pcell--none):not([disabled])');
    const head = (await p.locator('.grid-head p').textContent().catch(() => '')) || '';
    const need = Number((/Tippe (\d+) Spieler/.exec(head) || [])[1] || 1);
    if (await none.isVisible().catch(() => false)) await none.click();
    else for (let i = 0; i < need; i++) await cells.nth(i).click();
    await p.locator('.action-area').getByRole('button', { name: 'Weiter' }).click();
    await p.getByRole('button', { name: 'Bestätigen' }).click();
    return;
  }
  const opts = p.locator('.option-btn');
  if ((await opts.count()) > 0) {
    const texts = await opts.allTextContents();
    const idx = texts.findIndex((t) => /Heiltrank benutzen|Nimmt/.test(t));
    const no = texts.findIndex((t) => /Nicht/.test(t));
    await opts.nth(idx >= 0 ? idx : no >= 0 ? no : 0).click();
    return;
  }
  await p.locator('.action-area').getByRole('button', { name: 'Weiter' }).click();
}

/** Laufende Animationen/Übergänge, deren Keyframes transform (≠ none) bewegen */
async function transformAnims(p) {
  return p.evaluate(() =>
    document
      .getAnimations()
      .filter((a) => a.playState === 'running' || a.playState === 'pending')
      .filter((a) => {
        try {
          return a.effect.getKeyframes().some((k) => k.transform && k.transform !== 'none');
        } catch {
          return false;
        }
      })
      .map((a) => {
        const t = a.effect.target;
        const who = t ? `${t.tagName.toLowerCase()}.${String(t.className).split(' ').join('.')}` : '?';
        return `${a.animationName || a.transitionProperty || a.constructor.name} auf ${who}`;
      }),
  );
}

(async () => {
  const browser = await chromium.launch();

  /* ====================================================================
     Teil 1: normale Bewegung
     ==================================================================== */
  console.log('— Normale Bewegung —');
  const A = await newPage(browser, 'no-preference', 'normal');
  const p = A.p;
  await toSetup(p);

  // 1a. Blatt: Rollen-Info auf der Spielerliste
  await check('Blatt (Rollen-Info, Spielerliste) blendet aus', async () => {
    const info = p.getByLabel(/^Info zu /).first();
    if (!(await info.count())) return { skip: 'kein „Info zu …“-Knopf gefunden' };
    await info.click();
    await p.screenshot({ path: out + 'motion-1-rolleninfo.png' });
    return checkLeave(p, '.sheet', () => p.locator('.sheet .sheet__done').click());
  });

  // 2. Dialog: „Alle Namen löschen“ → „Abbrechen“
  await check('Dialog („Alle Namen löschen“ → Abbrechen) blendet aus', async () => {
    const btn = p.getByRole('button', { name: 'Alle Namen löschen' });
    if (!(await btn.isVisible().catch(() => false))) return { skip: 'Knopf „Alle Namen löschen“ nicht da' };
    await btn.click();
    await p.screenshot({ path: out + 'motion-2-dialog.png' });
    const r = await checkLeave(p, '.dialog', () => p.locator('.dialog').getByRole('button', { name: 'Abbrechen' }).click());
    // Abbrechen darf nichts gelöscht haben
    if (!(await p.getByText(NAMES[0], { exact: true }).first().isVisible().catch(() => false))) {
      return { fail: 'nach „Abbrechen“ sind die Namen weg' };
    }
    return r;
  });

  await toGame(p);
  await p.screenshot({ path: out + 'motion-3-spiel.png' });

  // 1b. Blatt im Spiel: Rollenhilfe
  await check('Blatt (Rollenhilfe, Spiel) blendet aus', async () => {
    await p.getByLabel('Rollenhilfe').click();
    return checkLeave(p, '.sheet', () => p.locator('.sheet .sheet__done').click());
  });

  await check('Pause-Overlay blendet aus (normal)', async () => {
    await p.getByLabel('Pause').click();
    return checkLeave(p, '.pause', () => p.getByLabel('Weiterspielen').click());
  });

  // 3. Schrittwechsel vorwärts / zurück
  await check('Schritt vorwärts: Einblenden von rechts', async () => {
    const before = await p.locator('.game__body').evaluate((e) => e.className);
    await stepForward(p);
    await p.waitForTimeout(50);
    const a = await stepAnimInfo(p);
    if (!a) return { fail: '.game__body fehlt' };
    if (/step-anim--back/.test(a.cls)) return { fail: `vorwärts trägt step-anim--back (${a.cls})` };
    if (!/step-anim/.test(a.cls)) return { fail: `keine step-anim-Klasse (${a.cls}, vorher ${before})` };
    const dx = dxOf(a.fromTransform);
    if (!(dx > 0)) return { fail: `Animation ${a.name} startet nicht rechts (transform: ${a.fromTransform})` };
    return `${a.name}, startet bei translateX(${dx}px)`;
  });

  await check('Schritt zurück (Rückgängig): step-anim--back', async () => {
    // erst noch einen Schritt vor, damit es sicher etwas zum Zurücknehmen gibt
    await stepForward(p);
    await p.waitForTimeout(400);
    const back = p.getByLabel('Schritt zurück');
    await back.waitFor();
    if (await back.isDisabled()) return { fail: '„Schritt zurück“ ist gesperrt' };
    await back.click();
    await p.waitForTimeout(50);
    const a = await stepAnimInfo(p);
    if (!/step-anim--back/.test(a.cls)) return { fail: `nach Rückgängig fehlt step-anim--back (Klassen: ${a.cls})` };
    const dx = dxOf(a.fromTransform);
    if (!(dx < 0)) return { fail: `Animation ${a.name} startet nicht links (transform: ${a.fromTransform})` };
    return `${a.name}, startet bei translateX(${dx}px)`;
  });

  await check('Danach wieder vorwärts: ohne step-anim--back', async () => {
    await p.waitForTimeout(400);
    await stepForward(p);
    await p.waitForTimeout(50);
    const a = await stepAnimInfo(p);
    if (/step-anim--back/.test(a.cls)) return { fail: `vorwärts trägt noch step-anim--back (${a.cls})` };
    return a.name;
  });

  await check('Auswahl → „Zurück“: step-anim--back', async () => {
    // bis zum nächsten Schritt mit Spielerauswahl gehen
    for (let i = 0; i < 30; i++) {
      if (await p.getByRole('button', { name: 'Auswahl treffen' }).isVisible().catch(() => false)) break;
      if (await p.locator('.screen--game.screen--day').count()) break;
      await stepForward(p);
      await p.waitForTimeout(100);
    }
    const pick = p.getByRole('button', { name: 'Auswahl treffen' });
    if (!(await pick.isVisible().catch(() => false))) return { skip: 'kein Auswahl-Schritt vor dem Tag erreicht' };
    await pick.click();
    await p.waitForTimeout(400);
    const fwd = await stepAnimInfo(p);
    if (/step-anim--back/.test(fwd.cls)) return { fail: `Auswahl öffnen trägt step-anim--back (${fwd.cls})` };
    await p.locator('.bottombar').getByLabel('Zurück', { exact: true }).click();
    await p.waitForTimeout(50);
    const a = await stepAnimInfo(p);
    if (!/step-anim--back/.test(a.cls)) return { fail: `nach „Zurück“ fehlt step-anim--back (${a.cls})` };
    return a.name;
  });

  // 4. Tag/Nacht-Himmel
  await check('Nachthimmel: Tag-Ebene durchsichtig', async () => {
    if (await p.locator('.screen--game.screen--day').count()) return { skip: 'schon Tag' };
    const sky = p.locator('.game-sky--day');
    if (!(await sky.count())) return { fail: '.game-sky--day fehlt' };
    const op = await sky.evaluate((e) => getComputedStyle(e).opacity);
    if (Number(op) > 0.05) return { fail: `opacity in der Nacht ${op}` };
    return `opacity ${op}`;
  });

  await check('Tag 1: Tag-Himmel deckend, liegt hinter dem Inhalt', async () => {
    for (let i = 0; i < 80; i++) {
      if (await p.locator('.screen--game.screen--day').count()) break;
      await stepForward(p);
      await p.waitForTimeout(80);
    }
    if (!(await p.locator('.screen--game.screen--day').count())) return { fail: 'Tag 1 nicht erreicht' };
    const sky = p.locator('.game-sky--day');
    if (!(await sky.count())) return { fail: '.game-sky--day fehlt' };
    await p.waitForFunction(() => Number(getComputedStyle(document.querySelector('.game-sky--day')).opacity) > 0.99, null, { timeout: 3000 }).catch(() => {});
    await p.screenshot({ path: out + 'motion-4-tag.png' });
    const s = await sky.evaluate((e) => {
      const cs = getComputedStyle(e);
      return { opacity: cs.opacity, pe: cs.pointerEvents, z: cs.zIndex };
    });
    const problems = [];
    if (Number(s.opacity) < 0.99) problems.push(`opacity ${s.opacity} (nicht deckend)`);
    if (s.pe !== 'none') problems.push(`pointer-events ${s.pe}`);
    // Knöpfe müssen oben liegen
    const btn = p.locator('.action-area button, .action-area .option-btn').first();
    const hit = await btn.evaluate((b) => {
      const r = b.getBoundingClientRect();
      const h = document.elementFromPoint(r.left + r.width / 2, r.top + r.height / 2);
      return { ok: !!h && (h === b || b.contains(h)), hit: h ? `${h.tagName.toLowerCase()}.${h.className}` : null };
    });
    if (!hit.ok) problems.push(`Knopf verdeckt von ${hit.hit}`);
    const label = await p.locator('.game__phase-text').textContent();
    // Klick auf einen Knopf wirkt noch
    const before = await p.locator('.game__body').evaluate((e) => e.innerText);
    await stepForward(p);
    await p.waitForTimeout(400);
    const after = await p.locator('.game__body').evaluate((e) => e.innerText);
    if (before === after) problems.push('Klick auf den Knopf bewirkt nichts');
    if (problems.length) return { fail: problems.join('; ') };
    return `opacity ${s.opacity}, z-index ${s.z}, pointer-events none, ${label.trim()}`;
  });

  await A.ctx.close();

  /* ====================================================================
     Teil 2: Bewegung reduzieren
     ==================================================================== */
  console.log('— Bewegung reduzieren —');
  const B = await newPage(browser, 'reduce', 'reduziert');
  const q = B.p;
  await q.goto(url);
  const screenAnim = async () =>
    q.locator('.screen').first().evaluate((e) => getComputedStyle(e).animationName);

  const sampleTransforms = async (where, found) => {
    for (let i = 0; i < 4; i++) {
      const t = await transformAnims(q);
      t.forEach((x) => found.add(`${where}: ${x}`));
      await q.waitForTimeout(60);
    }
  };
  const moving = new Set();

  await check('Startseite: .screen blendet nur über (rm-fade)', async () => {
    await sampleTransforms('Start', moving);
    const n = await screenAnim();
    if (n !== 'rm-fade') return { fail: `animation-name ist „${n}“` };
    return n;
  });

  await q.getByText(/^Spieler \(/).click();
  await sampleTransforms('Spielerliste', moving);
  for (const name of NAMES) {
    await q.getByPlaceholder('Name eingeben').fill(name);
    await q.keyboard.press('Enter');
  }
  await check('Spielerliste: .screen blendet nur über (rm-fade)', async () => {
    const n = await screenAnim();
    if (n !== 'rm-fade') return { fail: `animation-name ist „${n}“` };
    return n;
  });
  await check('Blatt (reduziert) öffnet/schließt ohne Bewegung', async () => {
    const info = q.getByLabel(/^Info zu /).first();
    if (!(await info.count())) return { skip: 'kein „Info zu …“-Knopf' };
    await info.click();
    await sampleTransforms('Rollen-Info', moving);
    const n = await q.locator('.sheet').evaluate((e) => getComputedStyle(e).animationName);
    const r = await checkLeave(q, '.sheet', () => q.locator('.sheet .sheet__done').click());
    if (typeof r === 'object') return r;
    if (!/fade/.test(n)) return { fail: `.sheet animation-name „${n}“ ist kein Überblenden` };
    return `${n}; ${r}`;
  });

  await toGame(q);
  await check('Spiel: .screen blendet nur über (rm-fade)', async () => {
    await sampleTransforms('Spiel', moving);
    const n = await screenAnim();
    if (n !== 'rm-fade') return { fail: `animation-name ist „${n}“` };
    return n;
  });
  await check('Spiel: Schrittwechsel ohne Bewegung', async () => {
    await stepForward(q);
    await sampleTransforms('Schritt vor', moving);
    const n = await q.locator('.game__body').evaluate((e) => getComputedStyle(e).animationName);
    if (!/fade/.test(n)) return { fail: `.game__body animation-name „${n}“` };
    return n;
  });
  await check('Pause-Overlay öffnet und schließt (reduziert)', async () => {
    await q.getByLabel('Pause').click();
    await q.locator('.pause').waitFor({ state: 'visible' });
    await sampleTransforms('Pause', moving);
    await q.screenshot({ path: out + 'motion-5-pause-reduziert.png' });
    const r = await checkLeave(q, '.pause', () => q.getByLabel('Weiterspielen').click());
    if (typeof r === 'object') return r;
    if (await q.locator('.pause').count()) return { fail: 'Pause bleibt offen' };
    // Spiel noch bedienbar
    await q.getByLabel('Rollenhilfe').waitFor();
    return r;
  });
  await check('Keine laufende transform-Animation (reduziert)', async () => {
    if (moving.size) return { fail: [...moving].slice(0, 8).join(' | ') };
    return 'getAnimations() an 7 Stellen geprüft';
  });
  await B.ctx.close();
  await browser.close();

  /* ==================================================================== */
  await (async () => {
    if (errors.length) bad('Keine Seiten-/Konsolenfehler', `${errors.length} Fehler`);
    else ok('Keine Seiten-/Konsolenfehler');
  })();
  errors.forEach((e) => console.log('  ', e));

  const failed = results.filter((r) => !r.pass);
  const skipped = results.filter((r) => r.skipped);
  console.log(
    `\nErgebnis: ${results.length - failed.length - skipped.length} bestanden, ${failed.length} fehlgeschlagen, ${skipped.length} übersprungen`,
  );
  process.exit(failed.length ? 1 : 0);
})().catch((e) => {
  console.error('ABBRUCH', e);
  process.exit(1);
});
