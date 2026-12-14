// Erzeugt die App-Icons aus dem eigenen SVG-Motiv (einmalig ausführen: node scripts/make-icons.mjs)
import { createRequire } from 'node:module';
const { chromium } = createRequire(import.meta.url)('playwright');
import { readFileSync, writeFileSync } from 'node:fs';

const src = readFileSync(new URL('../src/components/CardArt.tsx', import.meta.url), 'utf8');
const WOLF = src.match(/WOLF_PATH =\s*'([^']+)'/)[1];
const TAIL = src.match(/TAIL_PATH = '([^']+)'/)[1];

const icon = (pad) => `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 200 200">
<defs>
<linearGradient id="s" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#0b2230"/><stop offset="1" stop-color="#1d6a79"/></linearGradient>
<radialGradient id="m" cx=".42" cy=".4" r=".6"><stop offset="0" stop-color="#fff8d6"/><stop offset="1" stop-color="#f3d77a"/></radialGradient>
<radialGradient id="g" cx=".5" cy=".5" r=".5"><stop offset=".55" stop-color="#ffe9a6" stop-opacity=".5"/><stop offset="1" stop-color="#ffe9a6" stop-opacity="0"/></radialGradient>
</defs>
<rect width="200" height="200" fill="url(#s)"/>
<g transform="translate(${pad} ${pad}) scale(${(200 - 2 * pad) / 200})">
<circle cx="112" cy="86" r="80" fill="url(#g)"/>
<circle cx="112" cy="86" r="54" fill="url(#m)"/>
<path d="M0 172 C40 160 80 166 110 172 C150 160 180 158 200 164 V200 H0Z" fill="#071a21"/>
<g fill="#061419" transform="translate(-10 -62)"><path d="${TAIL}"/><path d="${WOLF}"/></g>
<rect y="186" width="200" height="14" fill="#061419"/>
</g></svg>`;

writeFileSync(new URL('../public/favicon.svg', import.meta.url), icon(0));
const browser = await chromium.launch();
const page = await browser.newPage();
for (const [file, size, pad] of [
  ['icon-192.png', 192, 0],
  ['icon-512.png', 512, 0],
  ['icon-maskable-512.png', 512, 22],
  ['apple-touch-icon.png', 180, 0],
]) {
  await page.setViewportSize({ width: size, height: size });
  await page.setContent(`<style>html,body{margin:0}svg{display:block;width:${size}px;height:${size}px}</style>${icon(pad)}`);
  await page.screenshot({ path: new URL(`../public/${file}`, import.meta.url).pathname });
}
await browser.close();
console.log('Icons erzeugt');
