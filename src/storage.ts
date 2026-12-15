// Speicherung in localStorage. Spielerliste und Spielstand liegen GETRENNT,
// damit die Namen erhalten bleiben, egal was mit einer Runde passiert.

import { DEFAULT_SETTINGS, type GameStore, type Settings } from './game/engine';
import type { RoleId } from './game/roles';

export interface RosterPlayer {
  id: string;
  name: string;
  /** spielt in der nächsten Runde mit */
  active: boolean;
}

/** Geheime Voreinstellung: feste Rollen für einzelne Personen (gilt nur für die nächste Runde) */
export interface Preset {
  active: boolean;
  /** Spieler-ID → feste Rolle */
  roles: Record<string, RoleId>;
}

export interface Roster {
  players: RosterPlayer[];
  roles: Partial<Record<RoleId, number>>;
  /** zuletzt selbst eingestellte Rollen – Grundlage für die automatische Anpassung */
  roleBase?: Partial<Record<RoleId, number>>;
  settings: Settings;
  preset: Preset;
  /** Version der gespeicherten Hausregeln (für einmalige Umstellungen) */
  settingsVersion?: number;
}

/** v2: Standards an die Anleitung angepasst (Verliebte zeigen keine Karten, Jäger nur bei Wölfen/Dorf) */
const SETTINGS_VERSION = 2;

export type SessionScreen = 'deal' | 'ready' | 'game';

export interface Session {
  store: GameStore;
  screen: SessionScreen;
  dealIndex: number;
}

const ROSTER_KEY = 'werwolf.roster.v1';
const SESSION_KEY = 'werwolf.session.v1';

export function newId(): string {
  if (typeof crypto !== 'undefined' && 'randomUUID' in crypto) return crypto.randomUUID();
  return Math.random().toString(36).slice(2) + Date.now().toString(36);
}

export const DEFAULT_ROLES: Partial<Record<RoleId, number>> = {
  werwolf: 2,
  seherin: 1,
  hexe: 1,
  jaeger: 1,
  amor: 1,
  dorfbewohner: 2,
};

export function loadRoster(): Roster {
  try {
    const raw = localStorage.getItem(ROSTER_KEY);
    if (raw) {
      const r = JSON.parse(raw) as Partial<Roster>;
      return {
        players: Array.isArray(r.players) ? r.players.filter((p) => p && p.id && typeof p.name === 'string') : [],
        roles: r.roles ?? { ...DEFAULT_ROLES },
        roleBase: r.roleBase,
        settings:
          r.settingsVersion === SETTINGS_VERSION
            ? { ...DEFAULT_SETTINGS, ...r.settings }
            : { ...DEFAULT_SETTINGS, ...r.settings, loversShowCards: false, hunterAlways: false },
        settingsVersion: SETTINGS_VERSION,
        preset: { active: !!r.preset?.active, roles: r.preset?.roles ?? {} },
      };
    }
  } catch {
    /* kaputte Daten ignorieren */
  }
  return {
    players: [],
    roles: { ...DEFAULT_ROLES },
    settings: { ...DEFAULT_SETTINGS },
    preset: { active: false, roles: {} },
    settingsVersion: SETTINGS_VERSION,
  };
}

export function saveRoster(r: Roster) {
  try {
    localStorage.setItem(ROSTER_KEY, JSON.stringify(r));
  } catch {
    /* Speicher voll – nichts zu tun */
  }
}

export function loadSession(): Session | null {
  try {
    const raw = localStorage.getItem(SESSION_KEY);
    if (!raw) return null;
    const s = JSON.parse(raw) as Session;
    if (!s?.store?.state || s.store.state.version !== 1) return null;
    return s;
  } catch {
    return null;
  }
}

export function saveSession(s: Session) {
  // Undo-Verlauf kürzen, damit localStorage nicht überläuft
  for (const keep of [60, 20, 0]) {
    try {
      const slim: Session = { ...s, store: { state: s.store.state, past: s.store.past.slice(-keep) } };
      if (keep === 0) slim.store.past = [];
      localStorage.setItem(SESSION_KEY, JSON.stringify(slim));
      return;
    } catch {
      /* kleiner versuchen */
    }
  }
}

export function clearSession() {
  try {
    localStorage.removeItem(SESSION_KEY);
  } catch {
    /* egal */
  }
}
