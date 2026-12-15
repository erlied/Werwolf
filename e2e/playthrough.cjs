// Spielt ein komplettes Spiel mit 8 Spielern im Handy-Format (390×844) durch
// und macht Screenshots. Aufruf: node e2e/playthrough.cjs <url> <ausgabe-ordner>
const { chromium } = require('playwright');
const fs = require('fs');

const url = process.argv[2] || 'http://localhost:4173/';
const out = (process.argv[3] || 'screenshots') + '/';
fs.mkdirSync(out, { recursive: true });
const NAMES = ['Adham', 'Neco', 'Lena', 'Tim', 'Sara', 'Jonas', 'Mia', 'Paul'];

(async () => {
  const browser = await chromium.launch();
  const ctx = await browser.newContext({
    viewport: { width: 390, height: 844 },
    deviceScaleFactor: 2,
    hasTouch: true,
    isMobile: true,
    reducedMotion: 'reduce',
  });
  const p = await ctx.newPage();
  const errors = [];
  p.on('pageerror', (e) => errors.push(e.message));
  p.on('console', (m) => m.type() === 'error' && errors.push(m.text()));
  let n = 0;
  const shot = async (name) => {
    await p.waitForTimeout(120);
    const file = `${out}${String(++n).padStart(3, '0')}-${name}.png`;
    await p.screenshot({ path: file });
    return file;
  };

  await p.goto(url);
  await shot('start-leer');
  await p.getByText(/^Spieler \(/).click();
  for (const name of NAMES) {
    await p.getByPlaceholder('Name eingeben').fill(name);
    await p.keyboard.press('Enter');
  }
  await shot('setup');
  // Erweitert prüfen
  await p.getByLabel('Zurück').click();
  await p.getByText('Erweitert').click();
  await shot('erweitert');
  await p.getByLabel('Zurück').click();
  await shot('start-voll');
  await p.getByRole('button', { name: 'Spiel starten' }).click();

  // Karten verteilen
  for (let i = 0; i < NAMES.length; i++) {
    const card = p.locator('.deal-card');
    await card.waitFor();
    if (i === 0) await shot('verteilen-karte');
    const box = await card.boundingBox();
    const x = box.x + box.width / 2;
    const y = box.y + box.height * 0.8;
    await p.mouse.move(x, y);
    await p.mouse.down();
    for (let k = 1; k <= 10; k++) await p.mouse.move(x, y - k * 40);
    if (i === 0) await shot('verteilen-aufgedeckt');
    await p.mouse.up();
    await p.getByRole('button', { name: /Weitergeben|Fertig/ }).click();
  }
  await shot('bereit');
  await p.getByRole('button', { name: 'Start' }).click();

  // Spielablauf
  let wolves = [];
  let guard = 0;
  while (guard++ < 200) {
    if (await p.getByRole('button', { name: 'Neue Runde' }).isVisible().catch(() => false)) break;
    const title = (await p.locator('.hero__title').first().textContent().catch(() => '')) || '';
    const hint = (await p.locator('.narrator-note').first().textContent().catch(() => '')) || '';
    const m = hint.match(/Werwölfe: ([^\n]+?)(?:Das kleine|$)/);
    if (m) wolves = m[1].split(',').map((s) => s.trim().replace(/ \(.*\)$/, ''));
    await shot(`spiel-${title.replace(/[^\wäöüÄÖÜß]+/g, '_')}`);

    if (await p.getByRole('button', { name: 'Auswahl treffen' }).isVisible().catch(() => false)) {
      await p.getByRole('button', { name: 'Auswahl treffen' }).click();
      const head = (await p.locator('.grid-head h2').textContent()) || '';
      const cells = p.locator('.player-grid .pcell:not(.pcell--none):not([disabled])');
      const names = await cells.allTextContents();
      const clean = names.map((t) => t.replace(/^🎖️/, '').slice(1));
      let want = [];
      if (/Amor/.test(head)) want = [clean[0], clean[1]];
      else if (/Werwölfe/.test(head)) want = [clean.find((x) => !wolves.includes(x)) || clean[0]];
      else if (/Dorf verurteilt/.test(head)) want = [clean.find((x) => wolves.includes(x)) || clean[0]];
      else if (/vergiftet|Weiße/.test(head)) want = [];
      else if (/Jäger/.test(head)) want = [clean.find((x) => wolves.includes(x)) || clean[0]];
      else want = [clean[clean.length - 1]];
      if (want.length === 0) await p.locator('.pcell--none').click();
      for (const w of want) await cells.filter({ hasText: w }).first().click();
      await shot('raster');
      await p.getByRole('button', { name: 'Weiter' }).click();
      await shot('bestaetigen');
      await p.getByRole('button', { name: 'Bestätigen' }).click();
      continue;
    }
    const opts = p.locator('.option-btn');
    if ((await opts.count()) > 0) {
      // Hexe heilt, Urwolf infiziert nicht, Dieb nimmt erste Karte
      const texts = await opts.allTextContents();
      const idx = texts.findIndex((t) => /Heiltrank benutzen|Nimmt/.test(t));
      const no = texts.findIndex((t) => /Nicht/.test(t));
      await opts.nth(idx >= 0 ? idx : no >= 0 ? no : 0).click();
      continue;
    }
    await p.getByRole('button', { name: 'Weiter' }).click();
  }
  await shot('ende');

  // Admin-Panel & Pause einmal ansehen (neue Runde → schnell starten)
  await p.getByRole('button', { name: 'Neue Runde' }).click();
  await shot('neue-runde-setup');
  await p.getByRole('button', { name: 'Spiel starten' }).click();
  for (let i = 0; i < NAMES.length; i++) {
    await p.locator('.deal-card').click();
    await p.getByRole('button', { name: /Weitergeben|Fertig/ }).click();
  }
  await p.getByRole('button', { name: 'Start' }).click();
  await p.getByLabel('Erzähler-Menü öffnen').click();
  await shot('admin');
  await p.locator('.sheet__body').evaluate((e) => e.scrollTo(0, 600));
  await shot('admin-spieler');
  await p.getByRole('button', { name: 'Entfernen' }).first().click();
  await shot('admin-entfernen-dialog');
  await p.locator('.dialog').getByRole('button', { name: 'Entfernen' }).click();
  await p.getByRole('button', { name: 'Fertig' }).click();
  await p.getByLabel('Rollenhilfe').click();
  await shot('rollenhilfe');
  await p.getByRole('button', { name: 'Fertig' }).click();
  await p.getByLabel('Pause').click();
  await shot('pause');
  await p.getByLabel('Weiterspielen').click();
  // Neuladen → Fortsetzen?
  await p.reload();
  await shot('fortsetzen');

  console.log(`Screenshots: ${n}, Fehler: ${errors.length}`);
  errors.forEach((e) => console.log('FEHLER', e));
  await browser.close();
  if (errors.length) process.exit(1);
})().catch((e) => {
  console.error(e);
  process.exit(1);
});
