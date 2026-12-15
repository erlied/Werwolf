import { describe, expect, it } from 'vitest';
import { freeRolesFor, isSecretPattern, orderedDeck, validPreset } from './setup';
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
