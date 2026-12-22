// Erzeugt Vergleichsdaten für die native App: Zufallsspiele und Setup-Fälle aus der TypeScript-Logik
// sowie Spielstände für Referenzbilder. Aufruf: siehe e2e/parity.sh
import { writeFileSync } from 'node:fs';
import {
  alivePlayers, apply, changeRole, createStore, finalTeam, getPrompt, killPlayer, newGame, removePlayer, revivePlayer,
  setPhase, shuffleArray, skipStep, submit, undo, wolfVictim, checkWinner, neighbors,
  type GameState, type GameStore, type Input, type Settings,
} from '../src/game/engine';
import { fitRoles, ROLE_LIST, ROLES, suggestRoles, wolfCount, type RoleId } from '../src/game/roles';
import { deckFromRoles, freeRolesFor, isSecretPattern, orderByTaps, orderedDeck, validateSetup, validPreset } from '../src/setup';
import type { Roster } from '../src/storage';

const [, , outDir, gamesArg = '60', seedArg = '1'] = process.argv;

function rng(seed: number) {
  let a = seed >>> 0;
  return () => {
    a = (a + 0x6d2b79f5) >>> 0;
    let t = a;
    t = Math.imul(t ^ (t >>> 15), t | 1);
    t ^= t + Math.imul(t ^ (t >>> 7), t | 61);
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
  };
}
const NAMES = ['Anna', 'Ben', 'Çağla', 'Dana', 'Émile', 'Finn', 'Gülşen', 'Hugo', 'Ida', 'Jörg', 'Kai', 'Lena', 'Mia', 'Noah', 'Özlem', 'Paul'];

type Action =
  | { do: 'submit'; input: Input }
  | { do: 'remove' | 'kill' | 'revive'; id: string }
  | { do: 'role'; id: string; role: RoleId }
  | { do: 'skip' }
  | { do: 'phase'; to: 'night' | 'day' }
  | { do: 'undo' };

function run(store: GameStore, a: Action): GameStore {
  switch (a.do) {
    case 'submit': return apply(store, (s) => submit(s, a.input));
    case 'remove': return apply(store, (s) => removePlayer(s, a.id));
    case 'kill': return apply(store, (s) => killPlayer(s, a.id));
    case 'revive': return apply(store, (s) => revivePlayer(s, a.id));
    case 'role': return apply(store, (s) => changeRole(s, a.id, a.role));
    case 'skip': return apply(store, skipStep);
    case 'phase': return apply(store, (s) => setPhase(s, a.to));
    case 'undo': return undo(store);
  }
}

function promptData(s: GameState) {
  const p = getPrompt(s);
  const { input, ...rest } = p;
  if (input.type !== 'players') return { ...rest, input };
  const { confirm, ...pick } = input;
  const samples = [[], input.candidates.slice(0, 1), input.candidates.slice(0, input.max), input.candidates.slice(-3)];
  return { ...rest, input: pick, confirm: samples.map((ids) => ({ ids, text: confirm(ids) })) };
}

function extras(s: GameState) {
  return {
    victim: wolfVictim(s),
    winner: checkWinner(s),
    teams: s.players.map((p) => finalTeam(s, p)),
    neighbors: s.players.map((p) => {
      const n = neighbors(s, p.id);
      return [n.left?.id ?? null, n.right?.id ?? null];
    }),
  };
}

/** Nur geänderte Schlüssel der obersten Ebene speichern */
function delta(prev: any, next: any) {
  const set: any = {};
  for (const k of Object.keys(next)) {
    if (k === 'log') continue;
    if (!prev || JSON.stringify(prev[k]) !== JSON.stringify(next[k])) set[k] = next[k];
  }
  // beim Zurücknehmen weggefallene Schlüssel
  for (const k of Object.keys(prev ?? {})) if (!(k in next)) set[k] = null;
  return JSON.parse(JSON.stringify(set));
}

function randomGame(seed: number) {
  const r = rng(seed);
  const pickOne = <T,>(a: T[]): T => a[Math.floor(r() * a.length)];
  const n = 4 + Math.floor(r() * 11);
  const deck: RoleId[] = [];
  if (r() < 0.35) deck.push('dieb');
  const need = () => n + (deck.includes('dieb') ? 2 : 0);
  deck.push('werwolf');
  const pool = ROLE_LIST.filter((x) => x.id !== 'dieb').map((x) => x.id);
  while (deck.length < need()) {
    const c = r() < 0.2 ? 'dorfbewohner' : pickOne(pool);
    if (ROLES[c].single && deck.includes(c)) continue;
    deck.push(c);
  }
  const dealt = shuffleArray(deck, r);
  const flag = () => r() < 0.5;
  const settings: Settings = { revealRoles: flag(), witchSelfHeal: flag(), captainElection: r() < 0.7, loversShowCards: flag(), hunterAlways: flag() };
  const players = NAMES.slice(0, n).map((name, i) => ({ id: `p${i}`, name }));
  let store = createStore(newGame({ players, deck: dealt, shuffle: false, settings }));
  const steps: any[] = [];
  let prev: any = null;
  const record = (a: Action | null, changed: boolean, before: number) => {
    const s = store.state;
    steps.push({ a, changed, past: store.past.length, set: delta(prev, s), logTail: s.log.slice(a?.do === 'undo' ? -1 : before), logCount: s.log.length, prompt: promptData(s), x: extras(s) });
    prev = s;
  };
  record(null, true, 0);
  const admin = r() < 0.5 ? 0.12 : 0.02;
  for (let i = 0; i < 160; i++) {
    const s = store.state;
    const input = getPrompt(s).input;
    let a: Action;
    const x = r();
    if (s.phase === 'over' ? x < 0.5 : x < admin) {
      const p = pickOne(s.players);
      a = pickOne<Action>([
        { do: 'remove', id: p.id }, { do: 'kill', id: p.id }, { do: 'kill', id: p.id }, { do: 'revive', id: p.id },
        { do: 'role', id: p.id, role: pickOne(ROLE_LIST).id }, { do: 'skip' }, { do: 'phase', to: flag() ? 'night' : 'day' }, { do: 'undo' },
      ]);
    } else if (x > 0.96) {
      // ungültige oder unpassende Eingaben
      a = { do: 'submit', input: pickOne<Input>([{ type: 'next' }, { type: 'players', ids: [] }, { type: 'players', ids: ['p0', 'p1', 'p2', 'p3'] }, { type: 'players', ids: [pickOne(s.players).id] }, { type: 'option', id: 'quatsch' }, { type: 'option', id: 'keep' }]) };
    } else if (input.type === 'players') {
      const none = input.noneLabel && r() < 0.35;
      a = { do: 'submit', input: { type: 'players', ids: none ? [] : shuffleArray(input.candidates, r).slice(0, input.max) } };
    } else if (input.type === 'options') a = { do: 'submit', input: { type: 'option', id: pickOne(input.options).id } };
    else a = { do: 'submit', input: { type: 'next' } };
    const old = store;
    const before = old.state.log.length;
    try {
      store = run(old, a);
    } catch {
      store = old; // TypeScript würde hier abstürzen (z. B. leere Kandidatenliste) – Schritt auslassen
      continue;
    }
    record(a, store !== old, before);
    if (store.state.phase === 'over' && r() < 0.4) break;
  }
  return { seed, players, deck: dealt, settings, steps };
}

const games = Array.from({ length: Number(gamesArg) }, (_, i) => randomGame(Number(seedArg) * 100000 + i));
writeFileSync(`${outDir}/games.json`, JSON.stringify(games));

// ---------------------------------------------------------------- Setup
const r = rng(Number(seedArg) + 77);
const int = (n: number) => Math.floor(r() * n);
function randomRoles(max: number) {
  const roles: Partial<Record<RoleId, number>> = {};
  for (const x of ROLE_LIST) if (r() < 0.35 || x.id === 'werwolf') roles[x.id] = x.single ? 1 : 1 + int(max);
  return roles;
}
const setup = Array.from({ length: 300 }, () => {
  const n = int(18);
  const players = Array.from({ length: n }, (_, i) => ({ id: `p${i}`, name: r() < 0.06 ? ' anna ' : NAMES[i % 16] + (i > 15 ? i : ''), active: r() < 0.85 }));
  const count = players.filter((p) => p.active).length;
  const base = randomRoles(3);
  const roles = r() < 0.7 ? fitRoles(base, count) : base;
  const preset: Record<string, RoleId> = {};
  for (const p of players) if (r() < 0.3) preset[p.id] = ROLE_LIST[int(ROLE_LIST.length)].id;
  const roster: Roster = { players, roles, settings: { revealRoles: true, witchSelfHeal: true, captainElection: true, loversShowCards: false, hunterAlways: false }, preset: { active: true, roles: preset } };
  const check = validateSetup(roster);
  const randoms: number[] = [];
  const rec = () => { const v = r(); randoms.push(v); return v; };
  const decks = check.ok ? { preset: orderedDeck(roster, true, rec), random: orderedDeck(roster, false, rec) } : null;
  const taps = shuffleArray(players.map((p) => p.id), r).slice(0, int(n + 1));
  return {
    roster, base, fit: count >= 4 ? fitRoles(base, count) : null, suggest: count >= 4 ? suggestRoles(count) : null, check,
    deck: deckFromRoles(roles), validPreset: validPreset(roster), free: players.map((p) => freeRolesFor(roster, p.id)),
    decks, randoms, taps, ordered: orderByTaps(players, taps).map((p) => p.id),
  };
});
const patterns = Array.from({ length: 200 }, () => {
  let t = 0;
  const times = Array.from({ length: 5 + int(3) }, (_, i) => (t += i % 2 ? int(450) : 300 + int(1400)));
  return { times, ok: isSecretPattern(times) };
});
writeFileSync(`${outDir}/setup.json`, JSON.stringify({ cases: setup, patterns, wolfCount: Array.from({ length: 41 }, (_, i) => wolfCount(i)) }));

// ---------------------------------------------------------------- Spielstände für Bilder
const EIGHT = ['Adham', 'Neco', 'Lena', 'Tim', 'Sara', 'Jonas', 'Mia', 'Paul'];
const S: Settings = { revealRoles: true, witchSelfHeal: true, captainElection: true, loversShowCards: false, hunterAlways: false };
const roster = (names: string[], roles: Partial<Record<RoleId, number>>, preset: Roster['preset'] = { active: false, roles: {} }): Roster => ({
  players: names.map((name, i) => ({ id: `p${i}`, name, active: true })), roles, settings: S, settingsVersion: 2, preset,
});
const scenes: Record<string, any> = {};
const r8 = roster(EIGHT, { werwolf: 2, seherin: 1, hexe: 1, jaeger: 1, amor: 1, dorfbewohner: 2 });
scenes['voll'] = { roster: r8 };
scenes['preset'] = { roster: roster(EIGHT, r8.roles, { active: true, roles: { p0: 'seherin', p1: 'werwolf' } }) };
const big: RoleId[] = ['dieb', 'amor', 'wildeskind', 'seherin', 'fuchs', 'heiler', 'werwolf', 'urwolf', 'weisserwolf', 'hexe', 'baerenfuehrer', 'jaeger', 'dorfbewohner', 'werwolf'];
const twelve = [...EIGHT, 'Greta', 'Hugo', 'Ida', 'Maximilian'];
const rBig = roster(twelve, Object.fromEntries(ROLE_LIST.map((x) => [x.id, big.filter((b) => b === x.id).length]).filter((e) => e[1])) as any);
let st = createStore(newGame({ players: rBig.players.map(({ id, name }) => ({ id, name })), deck: big, shuffle: false, settings: S }));
const sess = (screen = 'game', dealIndex = 0) => ({ store: structuredClone(st), screen, dealIndex });
scenes['deal'] = { roster: rBig, session: sess('deal', 2) };
const go = (name: string, input: Input) => {
  scenes[`${name}-${st.state.current.kind}`] = { roster: rBig, session: sess() };
  st = apply(st, (s) => submit(s, input));
};
const P = (...ids: string[]): Input => ({ type: 'players', ids });
const N: Input = { type: 'next' };
const O = (id: string): Input => ({ type: 'option', id });
go('n1', N); go('n1', O('keep')); go('n1', P('p3', 'p11')); go('n1', N); go('n1', P('p4')); go('n1', P('p6')); go('n1', N);
go('n1', P('p5', 'p6', 'p7')); go('n1', N); go('n1', P('p0')); go('n1', P('p3')); go('n1', O('no')); go('n1', O('no')); go('n1', P('p1'));
go('t1', N); go('t1', P('p4')); go('t1', N); go('t1', P('p5')); go('t1', P('p4')); go('t1', N); go('t1', P('p9'));
while (st.state.phase !== 'over' && st.state.night < 3) {
  const i = getPrompt(st.state).input;
  go('n2', i.type === 'next' ? N : i.type === 'options' ? O(i.options[i.options.length - 1].id) : P(...i.candidates.slice(0, i.max)));
}
const over = (deck: RoleId[], names: string[], kills: string[], last: string) => {
  const s = newGame({ players: names.map((name, i) => ({ id: `p${i}`, name })), deck, shuffle: false, settings: S });
  s.captain = 'p2';
  let store = createStore(s);
  for (const k of kills) { store = apply(store, (x) => killPlayer(x, k)); while (['announce', 'hunter', 'successor'].includes(store.state.current.kind)) { const i = getPrompt(store.state).input; store = apply(store, (x) => submit(x, i.type === 'players' ? P(i.candidates[0]) : N)); } }
  // letztes Opfer per Abstimmung: Die Szene endet bei der Verkündung, „Weiter“ führt zum Spielende
  store = apply(store, (x) => setPhase(x, 'day'));
  while (store.state.current.kind !== 'vote') store = apply(store, (x) => submit(x, N));
  store = apply(store, (x) => submit(x, P(last)));
  if (submit(store.state, N).phase !== 'over') throw new Error('nicht zu Ende');
  return store;
};
const d8: RoleId[] = ['werwolf', 'werwolf', 'seherin', 'hexe', 'dorfbewohner', 'dorfbewohner', 'amor', 'dorfbewohner'];
const dorf = over(d8, EIGHT, ['p4', 'p0'], 'p1');
scenes['ende-dorf'] = { roster: r8, session: { store: dorf, screen: 'game', dealIndex: 0 } };
scenes['ende-wolf'] = { roster: r8, session: { store: over(d8, EIGHT, ['p2', 'p3', 'p4', 'p5', 'p6'], 'p7'), screen: 'game', dealIndex: 0 } };
writeFileSync(`${outDir}/scenes.json`, JSON.stringify(scenes));
console.log(games.length, 'Spiele,', games.reduce((a, g) => a + g.steps.length, 0), 'Schritte; Szenen:', Object.keys(scenes).join(' '));
void alivePlayers;
