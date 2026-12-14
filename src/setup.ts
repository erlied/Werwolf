// Prüfung der Spieler-/Rollenauswahl vor dem Start (ohne UI)
import { requiredCards } from './game/engine';
import { ROLE_LIST, ROLES, type RoleId } from './game/roles';
import type { Roster } from './storage';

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
  if (wolves === 0) return { ...base, ok: false, message: 'Es braucht mindestens einen Werwolf.' };
  return { ...base, ok: true, message: `${players.length} Spieler, ${deck.length} Rollen – passt!` };
}
