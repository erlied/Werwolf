// Prüfung der Spieler-/Rollenauswahl vor dem Start (ohne UI)
import { requiredCards, shuffleArray } from './game/engine';
import { ROLE_LIST, ROLES, type RoleId } from './game/roles';
import type { Roster, RosterPlayer } from './storage';

export interface SetupCheck {
  ok: boolean;
  message: string;
  playerCount: number;
  cardCount: number;
  needed: number;
}

export function deckFromRoles(roles: Partial<Record<RoleId, number>>): RoleId[] {
  const deck: RoleId[] = [];
  for (const r of ROLE_LIST) {
    const n = roles[r.id] ?? 0;
    for (let i = 0; i < n; i++) deck.push(r.id);
  }
  return deck;
}

export function validateSetup(roster: Roster): SetupCheck {
  const players = roster.players.filter((p) => p.active);
  const deck = deckFromRoles(roster.roles);
  const needed = requiredCards(players.length, deck);
  const base = { playerCount: players.length, cardCount: deck.length, needed };
  if (players.length < 4) {
    return { ...base, ok: false, message: `Mindestens 4 Spieler nötig (aktuell ${players.length}).` };
  }
  const names = players.map((p) => p.name.trim().toLowerCase());
  const dup = names.find((n, i) => names.indexOf(n) !== i);
  if (dup) return { ...base, ok: false, message: `Der Name „${players[names.indexOf(dup)].name}“ kommt doppelt vor.` };
  if (deck.length !== needed) {
    const diff = needed - deck.length;
    const thief = deck.includes('dieb') ? ' (mit Dieb: Spieler + 2 Karten)' : '';
    return {
      ...base,
      ok: false,
      message:
        diff > 0
          ? `${players.length} Spieler, aber nur ${deck.length} Rollen${thief}. Es ${diff === 1 ? 'fehlt 1 Rolle' : `fehlen ${diff} Rollen`}.`
          : `${players.length} Spieler, aber ${deck.length} Rollen${thief}. ${-diff === 1 ? '1 Rolle ist' : `${-diff} Rollen sind`} zu viel.`,
    };
  }
  const wolves = deck.filter((r) => ROLES[r].team === 'werwolf' || r === 'weisserwolf').length;
  if (wolves === 0) return { ...base, ok: false, message: 'Es muss mindestens einen Werwolf geben.' };
  return { ...base, ok: true, message: `${players.length} Spieler, ${deck.length} Rollen – passt!` };
}

/** Sitzreihenfolge durch Antippen: Angetippte zuerst (in Tipp-Reihenfolge), alle anderen dahinter wie bisher */
export function orderByTaps(players: RosterPlayer[], taps: string[]): RosterPlayer[] {
  const first = taps.flatMap((id) => players.find((p) => p.id === id) ?? []);
  return [...first, ...players.filter((p) => !taps.includes(p.id))];
}

/**
 * Nur gültige Voreinstellungen: Person spielt mit und die Rolle ist in den Zählern noch frei.
 * Zuteilungen, die nicht mehr passen (Zähler geändert, Person setzt aus), fallen weg.
 */
export function validPreset(roster: Roster): Record<string, RoleId> {
  const left: Partial<Record<RoleId, number>> = { ...roster.roles };
  const out: Record<string, RoleId> = {};
  for (const p of roster.players) {
    if (!p.active) continue;
    const r = roster.preset.roles[p.id];
    if (!r || !(left[r] ?? 0)) continue;
    left[r] = (left[r] ?? 0) - 1;
    out[p.id] = r;
  }
  return out;
}

/** Rollen, die für eine Person noch wählbar sind (ohne ihre eigene aktuelle Wahl mitzuzählen) */
export function freeRolesFor(roster: Roster, playerId: string): RoleId[] {
  const taken = validPreset(roster);
  delete taken[playerId];
  const left: Partial<Record<RoleId, number>> = { ...roster.roles };
  Object.values(taken).forEach((r) => (left[r] = (left[r] ?? 0) - 1));
  return ROLE_LIST.filter((r) => (left[r.id] ?? 0) > 0).map((r) => r.id);
}

/**
 * Kartenstapel in Spielerreihenfolge (Karte i = Spieler i, Rest = Dieb-Zusatzkarten).
 * Feste Rollen gehen an ihre Personen, alles andere wird gemischt.
 */
export function orderedDeck(roster: Roster, usePreset: boolean, rng: () => number = Math.random): RoleId[] {
  const players = roster.players.filter((p) => p.active);
  const deck = deckFromRoles(roster.roles);
  const fixed = usePreset ? validPreset(roster) : {};
  for (const r of Object.values(fixed)) deck.splice(deck.indexOf(r), 1);
  const rest = shuffleArray(deck, rng);
  const ordered = players.map((p) => fixed[p.id] ?? rest.shift()!);
  return [...ordered, ...rest];
}

/** Tippmuster: 2× schnell – Pause – 2× schnell – Pause – 2× schnell */
export const TAP_FAST_MS = 400;
export const TAP_PAUSE_MAX_MS = 1500;
export function isSecretPattern(times: number[]): boolean {
  if (times.length < 6) return false;
  const t = times.slice(-6);
  const d = t.slice(1).map((x, i) => x - t[i]);
  const fast = (x: number) => x < TAP_FAST_MS;
  const pause = (x: number) => x >= TAP_FAST_MS && x <= TAP_PAUSE_MAX_MS;
  return fast(d[0]) && pause(d[1]) && fast(d[2]) && pause(d[3]) && fast(d[4]);
}
