// Referenzbilder der Web-App im Format des iPhone 16 Pro (mit Safe-Area), Grundlage für den 1:1-Vergleich.
// Aufruf: node e2e/reference.cjs <url> <scenes.json> <ausgabe-ordner>
const { chromium } = require('playwright');
const fs = require('fs');
const [, , url, scenesFile, out, only] = process.argv;
const scenes = JSON.parse(fs.readFileSync(scenesFile));
fs.mkdirSync(out, { recursive: true });

(async () => {
  const b = await chromium.launch();
  const errors = [];
  // Szenen laufen nebeneinander (höchstens 6 gleichzeitig)
  const jobs = [];
  const run = (scene, steps) => void jobs.push(() => scenario(scene, steps));
  const scenario = async (scene, steps) => {
    if (only && !scene.startsWith(only)) return;
    const ctx = await b.newContext({ viewport: { width: 402, height: 874 }, deviceScaleFactor: 2, hasTouch: true, isMobile: true, reducedMotion: 'reduce' });
    const p = await ctx.newPage();
    p.on('pageerror', (e) => errors.push(`${scene}: ${e.message}`));
    const data = scenes[scene] ?? {};
    await p.addInitScript((d) => {
      // Kamera-Teile zeigen sich nur in der iPhone-App: Plattform nachstellen
      const answers = { formats: { formats: ['1080p30', '1080p60', '4k30', '4k60', '4k120'] }, status: { recording: false, zoomInfo: 'Noch keine Aufnahme', zoomPresses: 0, volumeKeys: 'nein' } };
      window.CapacitorCustomPlatform = { name: 'ios', plugins: {} };
      window.Capacitor = {
        PluginHeaders: [{ name: 'Recorder', methods: ['formats', 'start', 'stop', 'status', 'setConfig', 'haptic', 'addListener', 'removeListener'].map((name) => ({ name, rtype: 'promise' })) }],
        nativePromise: async (_plugin, method) => answers[method] ?? {},
      };
      if (!sessionStorage.seeded) {
        sessionStorage.seeded = 1;
        if (d.roster) localStorage.setItem('werwolf.roster.v1', JSON.stringify(d.roster));
        if (d.session) localStorage.setItem('werwolf.session.v1', JSON.stringify(d.session));
        if (d.unlocked) localStorage.setItem('werwolf.camera.unlocked', '1');
      }
      document.addEventListener('DOMContentLoaded', () => {
        const st = document.createElement('style');
        st.textContent = ':root{--safe-top:62px!important;--safe-bottom:34px!important}';
        document.head.append(st);
      });
    }, data);
    await p.goto(url);
    await p.waitForTimeout(250);
    const shot = async (name) => { await p.waitForTimeout(350); await p.screenshot({ path: `${out}/${name}.png` }); };
    const btn = (name, exact = true) => p.getByRole('button', { name, exact }).first().click();
    try { await steps({ p, shot, btn }); } catch (e) { errors.push(`${scene}: ${e.message.split('\n')[0]}`); }
    await ctx.close();
  };
  const secret = async (p) => { for (let i = 0; i < 6; i++) { await p.locator('.start__art').dispatchEvent('click'); await p.waitForTimeout(i % 2 ? 600 : 100); } };

  run('leer', async ({ p, shot }) => { await shot('01-start-leer'); await p.getByText(/^Spieler \(/).click(); await shot('02-setup-leer'); });
  run('voll', async ({ p, shot, btn }) => {
    await shot('03-start');
    await p.getByText('Erweitert').click(); await shot('04-erweitert'); await p.getByLabel('Zurück').click();
    await p.getByText(/^Spieler \(/).click(); await shot('05-setup');
    await p.locator('.scroll').evaluate((e) => (e.scrollTop = 560)); await shot('06-setup-rollen');
    await p.locator('.scroll').evaluate((e) => (e.scrollTop = 99999)); await shot('07-setup-ende');
    await p.getByLabel('Info zu Dieb').click(); await shot('08-rolleninfo'); await btn('Fertig');
    await p.locator('.scroll').evaluate((e) => (e.scrollTop = 0));
    await p.getByLabel('Lena löschen').click(); await shot('09-dialog-loeschen'); await btn('Abbrechen'); await p.waitForTimeout(400);
    await p.getByRole('switch', { name: /Paul/ }).click(); await shot('10-setup-aussetzen');
    await btn('Reihenfolge antippen'); await p.locator('.order-list .row', { hasText: 'Mia' }).click(); await p.locator('.order-list .row', { hasText: 'Tim' }).click(); await shot('11-reihenfolge');
  });
  run('voll', async ({ p, shot, btn }) => {
    await secret(p); await shot('12-geheim');
    await p.getByRole('radio', { name: /Voreingestellt/ }).click(); await p.locator('.sheet .row', { hasText: 'Adham' }).click(); await shot('13-geheim-auswahl');
    await p.locator('.role-pick__item', { hasText: 'Seherin' }).click(); await shot('14-geheim-gesetzt');
    await p.locator('.sheet__body').evaluate((e) => (e.scrollTop = 9999)); await shot('15-geheim-code');
    await p.getByPlaceholder('Code').fill('0300'); await btn('OK'); await shot('16-geheim-frei');
  });
  run('preset', async ({ shot }) => shot('17-start-punkt'));
  scenes.kamera = { ...scenes.voll, unlocked: true };
  run('kamera', async ({ p, shot }) => {
    await p.evaluate(() => {
      const fire = (type, n) => { const t = Array.from({ length: n }, (_, i) => new Touch({ identifier: i, target: document.body, clientX: 100 + i * 50, clientY: 100 })); window.dispatchEvent(new TouchEvent(type, { touches: t, changedTouches: t })); };
      for (let i = 0; i < 3; i++) { fire('touchstart', 2); fire('touchend', 0); }
    });
    await shot('18-kamera');
  });
  run('deal', async ({ p, shot, btn }) => {
    await shot('19-fortsetzen'); await btn('Verwerfen'); await shot('20-dialog-verwerfen'); await btn('Abbrechen'); await p.waitForTimeout(400);
    await btn('Fortsetzen'); await shot('21-karte'); await p.locator('.deal-card').click(); await shot('22-karte-oben');
    for (let i = 2; i < 12; i++) { if (i > 2) await p.locator('.deal-card').click(); await p.getByRole('button', { name: /Weitergeben|Fertig/ }).click(); await p.waitForTimeout(350); }
    await shot('23-bereit');
  });
  let n = 30;
  for (const name of Object.keys(scenes).filter((k) => /^(n1|t1|n2)-/.test(k))) {
    const id = `${n++}-${name}`;
    run(name, async ({ p, shot, btn }) => {
      await btn('Fortsetzen'); await shot(id);
      const pick = p.getByRole('button', { name: 'Auswahl treffen' });
      if ((await pick.count()) && ['n1-cupid', 'n1-fox', 'n1-witch_poison', 't1-captain_election', 't1-vote', 'n2-whitewolf', 'n2-vote'].includes(name)) {
        await pick.click(); await shot(`${id}-raster`);
        const cells = p.locator('.pcell:not(.pcell--none):not([disabled])');
        const c = name === 'n1-cupid' ? 2 : name === 'n1-fox' ? 3 : 1;
        for (let i = 0; i < c; i++) await cells.nth(i).click();
        await shot(`${id}-gewaehlt`); await btn('Weiter'); await shot(`${id}-bestaetigen`);
      }
    });
  }
  run('n2-dawn', async ({ p, shot, btn }) => {
    await btn('Fortsetzen'); await p.getByLabel('Pause', { exact: true }).click(); await shot('80-pause'); await p.getByLabel('Weiterspielen').click(); await p.waitForTimeout(400);
    await p.getByLabel('Rollenhilfe').click(); await shot('81-rollenhilfe'); await btn('Fertig'); await p.waitForTimeout(400);
    await p.getByLabel('Erzähler-Menü öffnen').click(); await shot('82-admin');
    await p.locator('.sheet__body').evaluate((e) => (e.scrollTop = 560)); await shot('83-admin-spieler');
    await p.locator('.sheet__body').evaluate((e) => (e.scrollTop = 1500)); await shot('84-admin-tot');
    await btn('Verlauf anzeigen'); await p.locator('.sheet__body').evaluate((e) => (e.scrollTop = 99999)); await shot('85-admin-verlauf');
    await p.locator('.sheet__body').evaluate((e) => (e.scrollTop = 0)); await p.getByRole('button', { name: /Zur|Zum/ }).click(); await shot('86-dialog-phase');
  });
  for (const e of ['ende-dorf', 'ende-wolf']) run(e, async ({ shot, btn }) => { await btn('Fortsetzen'); await btn('Weiter'); await shot(`90-${e}`); });
  await Promise.all(Array.from({ length: 6 }, async () => { while (jobs.length) await jobs.shift()(); }));
  console.log('Bilder:', fs.readdirSync(out).length, 'Fehler:', errors.length);
  errors.forEach((e) => console.log(e));
  await b.close();
})();
