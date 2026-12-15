// Prüft das Geheimmenü: Tippmuster, Rollen voreinstellen, nur eine Runde gültig.
// Aufruf: node e2e/preset.cjs <url> <ausgabe-ordner>
const { chromium } = require('playwright');
const fs = require('fs');
const url = process.argv[2] || 'http://localhost:4173/';
const out = (process.argv[3] || 'screenshots') + '/';
fs.mkdirSync(out, { recursive: true });
const NAMES = ['Adham', 'Neco', 'Lena', 'Tim', 'Sara', 'Jonas', 'Mia', 'Paul'];
const fail = (m) => {
  console.error('FEHLER', m);
  process.exit(1);
};

(async () => {
  const b = await chromium.launch();
  const ctx = await b.newContext({ viewport: { width: 390, height: 844 }, deviceScaleFactor: 2, hasTouch: true, isMobile: true, reducedMotion: 'reduce' });
  const p = await ctx.newPage();
  const errors = [];
  p.on('pageerror', (e) => errors.push(e.message));
  await p.goto(url);
  await p.getByText(/^Spieler \(/).click();
  for (const n of NAMES) {
    await p.getByPlaceholder('Name eingeben').fill(n);
    await p.keyboard.press('Enter');
  }
  await p.getByLabel('Zurück').click();

  const art = p.locator('.start__art');
  // falsches Muster: gleichmäßig 6× tippen → kein Menü
  for (let i = 0; i < 6; i++) {
    await art.dispatchEvent('pointerdown');
    await p.waitForTimeout(250);
  }
  if (await p.getByText('Voreinstellung').isVisible()) fail('Menü öffnet bei falschem Muster');
  await p.waitForTimeout(1600);
  // richtiges Muster: tapp tapp – Pause – tapp tapp – Pause – tapp tapp
  for (let pair = 0; pair < 3; pair++) {
    await art.dispatchEvent('pointerdown');
    await p.waitForTimeout(120);
    await art.dispatchEvent('pointerdown');
    if (pair < 2) await p.waitForTimeout(700);
  }
  await p.getByText('Voreinstellung').waitFor();
  await p.screenshot({ path: out + 'preset-1-menu.png' });
  await p.getByRole('radio', { name: /Voreingestellt/ }).click();
  await p.locator('.sheet .row', { hasText: 'Adham' }).click();
  await p.screenshot({ path: out + 'preset-2-auswahl.png' });
  await p.locator('.role-pick__item', { hasText: 'Seherin' }).click();
  await p.locator('.sheet .row', { hasText: 'Neco' }).click();
  // Seherin ist vergeben → für Neco nicht mehr wählbar
  if (await p.locator('.role-pick__item', { hasText: 'Seherin' }).count()) fail('Seherin doppelt wählbar');
  await p.locator('.role-pick__item', { hasText: 'Werwolf' }).click();
  await p.screenshot({ path: out + 'preset-3-liste.png' });
  await p.getByRole('button', { name: 'Fertig' }).click();
  if (!(await p.locator('.secret-dot').count())) fail('Punkt fehlt');
  await p.screenshot({ path: out + 'preset-4-start-punkt.png' });

  await p.getByRole('button', { name: 'Spiel starten' }).click();
  const roles = [];
  for (let i = 0; i < NAMES.length; i++) {
    await p.locator('.deal-card').click();
    roles.push((await p.locator('.role-under__name').textContent()).trim());
    await p.getByRole('button', { name: /Weitergeben|Fertig/ }).click();
  }
  console.log('Rollen:', roles.join(', '));
  if (roles[0] !== 'Seherin' || roles[1] !== 'Werwolf') fail('Voreinstellung nicht angewendet');
  // nach dem Start: Modus wieder auf Zufall
  const saved = await p.evaluate(() => JSON.parse(localStorage.getItem('werwolf.roster.v1')).preset);
  if (saved.active) fail('Modus nicht zurückgesetzt');
  if (saved.roles[Object.keys(saved.roles)[0]] !== 'seherin') fail('Zuteilung nicht behalten');
  console.log('OK – Voreinstellung angewendet, danach wieder Zufall. Fehler:', errors.length);
  await b.close();
  if (errors.length) process.exit(1);
})();
