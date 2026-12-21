import { describe, expect, it } from 'vitest';
import { freeRolesFor, isSecretPattern, orderByTaps, orderedDeck, validPreset } from './setup';
import { DEFAULT_SETTINGS } from './game/engine';
import type { Roster } from './storage';

function roster(preset: Record<string, any>, active = true): Roster {
  return {
    players: ['a', 'b', 'c', 'd', 'e'].map((id) => ({ id, name: id.toUpperCase(), active: id !== 'e' || active })),
    roles: { werwolf: 1, seherin: 1, hexe: 1, dorfbewohner: 2 },
    settings: DEFAULT_SETTINGS,
    preset: { active: true, roles: preset },
  };
}

describe('Voreinstellung', () => {
  it('gibt festen Personen ihre Rolle, Rest gemischt', () => {
    for (let i = 0; i < 20; i++) {
      const deck = orderedDeck(roster({ b: 'seherin', d: 'werwolf' }), true);
      expect(deck[1]).toBe('seherin');
      expect(deck[3]).toBe('werwolf');
      expect([...deck].sort()).toEqual(['dorfbewohner', 'dorfbewohner', 'hexe', 'seherin', 'werwolf']);
    }
  });

  it('ignoriert Voreinstellung im Zufallsmodus', () => {
    const decks = new Set<string>();
    for (let i = 0; i < 40; i++) decks.add(orderedDeck(roster({ b: 'seherin' }), false)[1]);
    expect(decks.size).toBeGreaterThan(1);
  });

  it('verwirft Zuteilungen, die nicht mehr passen', () => {
    // zwei Seherinnen, aber nur eine in den Zählern; e setzt aus
    const r = roster({ a: 'seherin', b: 'seherin', e: 'hexe' }, false);
    expect(validPreset(r)).toEqual({ a: 'seherin' });
  });

  it('bietet nur freie Rollen an', () => {
    const r = roster({ a: 'seherin', b: 'werwolf' });
    expect(freeRolesFor(r, 'c')).toEqual(['dorfbewohner', 'hexe']);
    expect(freeRolesFor(r, 'a')).toContain('seherin');
  });
});

describe('Tippmuster', () => {
  it('erkennt tapp tapp – tapp tapp – tapp tapp', () => {
    expect(isSecretPattern([0, 150, 800, 950, 1600, 1750])).toBe(true);
  });
  it('lehnt gleichmäßiges Tippen und zu lange Pausen ab', () => {
    expect(isSecretPattern([0, 150, 300, 450, 600, 750])).toBe(false);
    expect(isSecretPattern([0, 150, 3000, 3150, 3800, 3950])).toBe(false);
    expect(isSecretPattern([0, 150, 800, 950])).toBe(false);
  });
});

import { fitRoles, wolfCount } from './game/roles';

describe('Rollen an Spielerzahl anpassen', () => {
  const base = { werwolf: 2, seherin: 1, hexe: 1, jaeger: 1, amor: 1, dorfbewohner: 2 };
  const sum = (r: Record<string, number | undefined>) => Object.values(r).reduce((a, b) => a! + (b ?? 0), 0);

  it('23 Spieler → 20 Spieler: Sonderrollen bleiben, Wölfe und Dorf passen sich an', () => {
    const r23 = fitRoles(base, 23);
    expect(r23).toMatchObject({ werwolf: 5, seherin: 1, hexe: 1, jaeger: 1, amor: 1, dorfbewohner: 14 });
    expect(sum(r23)).toBe(23);
    const r20 = fitRoles(r23, 20);
    expect(r20).toMatchObject({ werwolf: 4, seherin: 1, hexe: 1, jaeger: 1, amor: 1, dorfbewohner: 12 });
  });

  it('zu wenige Plätze: Sonderrollen fallen weg (Amor zuerst), Seherin bleibt am längsten', () => {
    const r = fitRoles(base, 4);
    expect(sum(r)).toBe(4);
    expect(r).toEqual({ werwolf: 1, seherin: 1, hexe: 1, jaeger: 1 });
  });

  it('Werwolf-Zahl nach Tabelle der Anleitung', () => {
    expect([7, 8, 11, 12, 18, 19, 23].map(wolfCount)).toEqual([1, 2, 2, 3, 3, 4, 5]);
  });

  it('mit Dieb zwei Karten mehr, Urwolf zählt zu den Wölfen', () => {
    const r = fitRoles({ dieb: 1, urwolf: 1, werwolf: 1, seherin: 1 }, 10);
    expect(sum(r)).toBe(12);
    expect((r.werwolf ?? 0) + (r.urwolf ?? 0)).toBe(wolfCount(10));
  });
});

describe('Reihenfolge antippen', () => {
  const ids = (taps: string[]) => orderByTaps(roster({}).players, taps).map((p) => p.id).join('');

  it('setzt Angetippte nach oben, der Rest bleibt wie bisher', () => {
    expect(ids([])).toBe('abcde');
    expect(ids(['d'])).toBe('dabce');
    expect(ids(['d', 'b'])).toBe('dbace');
    expect(ids(['e', 'c', 'a', 'd', 'b'])).toBe('ecadb');
  });

  it('verliert und verdoppelt niemanden', () => {
    expect(ids(['weg', 'c'])).toBe('cabde');
  });
});
