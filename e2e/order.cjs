// Prüft "Reihenfolge antippen": Tipp-Reihenfolge, Herausnehmen, Speichern, Aussetzende.
// Aufruf: node e2e/order.cjs <url> <ausgabe-ordner>
const { chromium } = require('playwright');
const fs = require('fs');
const url = process.argv[2] || 'http://localhost:4173/';
const out = (process.argv[3] || 'screenshots') + '/';
fs.mkdirSync(out, { recursive: true });
const NAMES = ['Adham', 'Neco', 'Lena', 'Tim', 'Sara', 'Jonas', 'Mia', 'Paul'];

(async () => {
  const b = await chromium.launch();
  const ctx = await b.newContext({ viewport: { width: 390, height: 844 }, deviceScaleFactor: 2, hasTouch: true, isMobile: true });
  const p = await ctx.newPage();
  const errors = [];
  p.on('pageerror', (e) => errors.push(e.message));
  p.on('console', (m) => m.type() === 'error' && errors.push(m.text()));
  const check = (what, got, want) => {
    const ok = JSON.stringify(got) === JSON.stringify(want);
    console.log(ok ? 'OK    ' : 'FEHLER', what, ok ? '' : `${JSON.stringify(got)} statt ${JSON.stringify(want)}`);
    if (!ok) errors.push(what);
  };
  await p.goto(url);
  await p.getByText(/^Spieler \(/).click();
  for (const n of NAMES) {
    await p.getByPlaceholder('Name eingeben').fill(n);
    await p.keyboard.press('Enter');
  }
  await p.getByRole('switch', { name: /Paul/ }).click();
  await p.waitForTimeout(500);
  await p.screenshot({ path: out + 'order-1-setup.png' });
  await p.getByRole('button', { name: 'Reihenfolge antippen' }).click();
  await p.waitForTimeout(500);

  const rows = p.locator('.order-list .row');
  const list = () => rows.locator('.row__label').allTextContents();
  const tap = (n) => rows.filter({ hasText: n }).click();
  check('Anfangs ist niemand ausgewählt', await p.locator('.order-num--set').count(), 0);
  check('Wer aussetzt, fehlt in der Auswahl', (await list()).includes('Paul'), false);
  for (const n of ['Mia', 'Tim', 'Adham']) await tap(n);
  await p.waitForTimeout(400);
  await p.screenshot({ path: out + 'order-2-antippen.png' });
  check('Angetippte stehen oben', await list(), ['Mia', 'Tim', 'Adham', 'Neco', 'Lena', 'Sara', 'Jonas']);
  await tap('Tim');
  check('Nochmal tippen nimmt heraus', await list(), ['Mia', 'Adham', 'Neco', 'Lena', 'Tim', 'Sara', 'Jonas']);
  await p.getByRole('button', { name: 'Von vorne' }).click();
  check('Von vorne stellt alles zurück', await list(), NAMES.slice(0, 7));
  const want = ['Jonas', 'Lena', 'Adham', 'Sara', 'Tim', 'Neco', 'Mia'];
  for (const n of want) await tap(n);
  await p.getByRole('button', { name: 'Fertig' }).click();
  await p.locator('.sheet').waitFor({ state: 'detached' });
  check('Spielerliste übernommen', await p.locator('.player-row__name').allTextContents(), [...want, 'Paul']);
  await p.reload();
  await p.getByText(/^Spieler \(/).click();
  check('Bleibt gespeichert', await p.locator('.player-row__name').allTextContents(), [...want, 'Paul']);
  check('Keine Seitenfehler', errors.length, 0);
  await b.close();
  if (errors.length) process.exit(1);
})();
