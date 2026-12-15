import { describe, expect, it } from 'vitest';
import {
  apply,
  checkWinner,
  createStore,
  getPrompt,
  isWerewolf,
  killPlayer,
  newGame,
  player,
  removePlayer,
  revivePlayer,
  setPhase,
  skipStep,
  submit,
  undo,
  type GameState,
  type Settings,
  type StepKind,
} from './engine';
import type { RoleId } from './roles';

const NAMES = ['Anna', 'Ben', 'Cleo', 'Dana', 'Emil', 'Finn', 'Greta', 'Hugo', 'Ida', 'Jan'];

/** Spieler in fester Reihenfolge, Karte i geht an Spieler i */
function game(deck: RoleId[], settings?: Partial<Settings>, playerCount?: number): GameState {
  const n = playerCount ?? deck.length;
  return newGame({
    players: NAMES.slice(0, n).map((name) => ({ id: name.toLowerCase(), name })),
    deck,
    shuffle: false,
    settings,
  });
}

const id = (name: string) => name.toLowerCase();
const alive = (s: GameState, name: string) => player(s, id(name))!.alive;

function expectStep(s: GameState, kind: StepKind) {
  expect(s.current.kind, `erwartet ${kind}, ist ${s.current.kind}`).toBe(kind);
}
function next(s: GameState, kind?: StepKind) {
  if (kind) expectStep(s, kind);
  return submit(s, { type: 'next' });
}
function pick(s: GameState, kind: StepKind, ...names: string[]) {
  expectStep(s, kind);
  return submit(s, { type: 'players', ids: names.map(id) });
}
function opt(s: GameState, kind: StepKind, option: string) {
  expectStep(s, kind);
  return submit(s, { type: 'option', id: option });
}

describe('Nachtreihenfolge', () => {
  it('weckt die Rollen in Nacht 1 in der richtigen Reihenfolge', () => {
    let s = game(
      ['dieb', 'amor', 'wildeskind', 'seherin', 'fuchs', 'heiler', 'werwolf', 'urwolf', 'hexe', 'dorfbewohner', 'dorfbewohner', 'dorfbewohner'],
      {},
      10,
    );
    const kinds: StepKind[] = [s.current.kind, ...s.queue.map((q) => q.kind)];
    expect(kinds).toEqual([
      'night_start',
      'thief',
      'cupid',
      'lovers',
      'wildchild',
      'seer',
      'fox',
      'guard',
      'wolves',
      'urwolf',
      'witch_heal',
      'witch_poison',
    ]);
    s = next(s, 'night_start');
    expectStep(s, 'thief');
  });

  it('weckt den Weißen Werwolf nur in geraden Nächten', () => {
    let s = game(['weisserwolf', 'werwolf', 'dorfbewohner', 'dorfbewohner', 'dorfbewohner', 'seherin']);
    expect(s.queue.map((q) => q.kind)).not.toContain('whitewolf');
    s = setPhase(s, 'night');
    expect(s.night).toBe(2);
    expect(s.queue.map((q) => q.kind)).toContain('whitewolf');
  });

  it('stellt dem Erzähler den Schlaftext vor den nächsten Schritt', () => {
    let s = game(['seherin', 'werwolf', 'dorfbewohner', 'dorfbewohner']);
    s = next(s, 'night_start');
    s = pick(s, 'seer', 'Ben');
    expectStep(s, 'seer_result');
    expect(getPrompt(s).big?.label).toContain('Werwolf');
    s = next(s, 'seer_result');
    expectStep(s, 'wolves');
    expect(getPrompt(s).read).toMatch(/^Seherin, schließe deine Augen\./);
  });
});

describe('Liebespaar', () => {
  // Anna Amor, Ben Werwolf, Cleo Dorf, Dana Dorf, Emil Dorf
  const deck: RoleId[] = ['amor', 'werwolf', 'dorfbewohner', 'dorfbewohner', 'dorfbewohner'];

  it('Werwolf + Dorfbewohner: stirbt einer, stirbt der andere mit', () => {
    let s = game(deck);
    s = next(s, 'night_start');
    s = pick(s, 'cupid', 'Ben', 'Cleo');
    expect(getPrompt(s).kind).toBe('lovers');
    s = next(s, 'lovers');
    s = pick(s, 'wolves', 'Dana');
    expectStep(s, 'dawn');
    s = next(s, 'dawn');
    expectStep(s, 'captain_election');
    s = pick(s, 'captain_election', 'Emil');
    s = pick(s, 'vote', 'Cleo');
    expectStep(s, 'announce');
    expect(alive(s, 'Cleo')).toBe(false);
    expect(alive(s, 'Ben')).toBe(false);
    expect(player(s, 'ben')!.deathCause).toBe('grief');
    expect(s.current.text).toMatch(/Liebeskummer/);
    s = next(s, 'announce');
    // Ben war der einzige Werwolf → Dorf gewinnt
    expect(s.phase).toBe('over');
    expect(s.winner).toBe('dorf');
  });

  it('Verliebte zeigen sich die Karten standardmäßig nicht (Anleitung), per Hausregel schon', () => {
    let s = game(deck);
    s = next(s, 'night_start');
    s = pick(s, 'cupid', 'Ben', 'Cleo');
    expect(getPrompt(s).read).toMatch(/Karten behaltet ihr für euch/);
    expect(getPrompt(s).read).not.toMatch(/zeigt euch gegenseitig/);
    let t = game(deck, { loversShowCards: true });
    t = next(t, 'night_start');
    t = pick(t, 'cupid', 'Ben', 'Cleo');
    expect(getPrompt(t).read).toMatch(/zeigt euch gegenseitig eure Karten/);
  });

  it('gemischtes Liebespaar gewinnt, wenn nur die beiden übrig sind', () => {
    let s = game(deck);
    s = next(s, 'night_start');
    s = pick(s, 'cupid', 'Ben', 'Cleo');
    s = next(s, 'lovers');
    s = pick(s, 'wolves', 'Dana');
    s = next(s, 'dawn');
    s = pick(s, 'captain_election', 'Emil');
    s = pick(s, 'vote', 'Anna');
    s = next(s, 'announce');
    expect(s.phase).toBe('night');
    s = next(s, 'night_start');
    s = pick(s, 'wolves', 'Emil');
    s = next(s, 'dawn');
    // Spiel ist entschieden → kein Nachfolger mehr nötig
    expect(s.phase).toBe('over');
    expect(s.winner).toBe('liebespaar');
  });

  it('Dorfbewohner-Paar ist kein eigenes Team', () => {
    let s = game(deck);
    s = next(s, 'night_start');
    s = pick(s, 'cupid', 'Cleo', 'Dana');
    s = next(s, 'lovers');
    s = killPlayer(s, id('Anna'));
    s = killPlayer(s, id('Emil'));
    s = killPlayer(s, id('Ben'));
    expect(s.winner).toBe('dorf');
  });
});

describe('Hexe', () => {
  // Anna Hexe, Ben Werwolf, Cleo, Dana, Emil Dorf
  const deck: RoleId[] = ['hexe', 'werwolf', 'dorfbewohner', 'dorfbewohner', 'dorfbewohner'];

  it('rettet und vergiftet in derselben Nacht', () => {
    let s = game(deck);
    s = next(s, 'night_start');
    s = pick(s, 'wolves', 'Cleo');
    expectStep(s, 'witch_heal');
    expect(getPrompt(s).big?.label).toContain('Cleo');
    s = opt(s, 'witch_heal', 'heal');
    s = pick(s, 'witch_poison', 'Dana');
    expectStep(s, 'dawn');
    expect(getPrompt(s).read).toMatch(/^Hexe, schließe deine Augen\./);
    expect(alive(s, 'Cleo')).toBe(true);
    expect(alive(s, 'Dana')).toBe(false);
    expect(s.potions).toEqual({ heal: false, poison: false });
    // nächste Nacht: keine Tränke mehr → Hexe wird nicht geweckt
    s = next(s, 'dawn');
    s = pick(s, 'captain_election', 'Emil');
    s = pick(s, 'vote');
    s = next(s, 'announce');
    s = next(s, 'night_start');
    s = pick(s, 'wolves', 'Emil');
    expectStep(s, 'dawn');
  });

  it('darf sich mit Hausregel „aus“ nicht selbst retten', () => {
    let s = game(deck, { witchSelfHeal: false });
    s = next(s, 'night_start');
    s = pick(s, 'wolves', 'Anna');
    const p = getPrompt(s);
    expect(p.input.type).toBe('next');
    expect(p.hint).toMatch(/nicht selbst retten/);
  });

  it('darf sich standardmäßig selbst retten', () => {
    let s = game(deck);
    s = next(s, 'night_start');
    s = pick(s, 'wolves', 'Anna');
    s = opt(s, 'witch_heal', 'heal');
    s = pick(s, 'witch_poison');
    s = next(s, 'dawn');
    expect(alive(s, 'Anna')).toBe(true);
  });
});

describe('Jäger', () => {
  // Anna Jäger, Ben Werwolf, Cleo Werwolf, Dana, Emil, Finn Dorf
  const deck: RoleId[] = ['jaeger', 'werwolf', 'werwolf', 'dorfbewohner', 'dorfbewohner', 'dorfbewohner'];

  it('stirbt nachts und schießt am Morgen', () => {
    let s = game(deck);
    s = next(s, 'night_start');
    s = pick(s, 'wolves', 'Anna');
    s = next(s, 'dawn');
    expectStep(s, 'hunter');
    expect(getPrompt(s).read).toMatch(/Anna war der Jäger/);
    s = pick(s, 'hunter', 'Ben');
    expectStep(s, 'announce');
    expect(alive(s, 'Ben')).toBe(false);
    s = next(s, 'announce');
    expectStep(s, 'captain_election');
  });

  it('Schuss kann das Spiel beenden', () => {
    let s = game(['jaeger', 'werwolf', 'dorfbewohner', 'dorfbewohner']);
    s = next(s, 'night_start');
    s = pick(s, 'wolves', 'Anna');
    s = next(s, 'dawn');
    s = pick(s, 'hunter', 'Ben');
    s = next(s, 'announce');
    expect(s.winner).toBe('dorf');
  });

  it('Jäger als Liebespartner: schießt laut Anleitung nicht, wenn er aus Kummer stirbt', () => {
    let s = game(['jaeger', 'werwolf', 'amor', 'dorfbewohner', 'dorfbewohner', 'dorfbewohner']);
    s = next(s, 'night_start');
    s = pick(s, 'cupid', 'Anna', 'Dana');
    s = next(s, 'lovers');
    s = pick(s, 'wolves', 'Dana');
    s = next(s, 'dawn');
    expect(alive(s, 'Anna')).toBe(false);
    expect(s.current.kind).not.toBe('hunter');
  });

  it('Hausregel: Jäger schießt bei jedem Tod (hier Liebeskummer)', () => {
    let s = game(['jaeger', 'werwolf', 'amor', 'dorfbewohner', 'dorfbewohner', 'dorfbewohner'], { hunterAlways: true });
    s = next(s, 'night_start');
    s = pick(s, 'cupid', 'Anna', 'Dana');
    s = next(s, 'lovers');
    s = pick(s, 'wolves', 'Dana');
    s = next(s, 'dawn');
    expect(alive(s, 'Anna')).toBe(false);
    expectStep(s, 'hunter');
  });
});

describe('Hauptmann', () => {
  const deck: RoleId[] = ['werwolf', 'werwolf', 'dorfbewohner', 'dorfbewohner', 'dorfbewohner', 'dorfbewohner'];

  it('stirbt und bestimmt einen Nachfolger', () => {
    let s = game(deck);
    s = next(s, 'night_start');
    s = pick(s, 'wolves', 'Cleo');
    s = next(s, 'dawn');
    s = pick(s, 'captain_election', 'Dana');
    expect(s.captain).toBe('dana');
    s = pick(s, 'vote', 'Dana');
    s = next(s, 'announce');
    expectStep(s, 'successor');
    s = pick(s, 'successor', 'Emil');
    expect(s.captain).toBe('emil');
    expectStep(s, 'night_start');
  });

  it('keine Wahl, wenn die Hausregel aus ist', () => {
    let s = game(deck, { captainElection: false });
    s = next(s, 'night_start');
    s = pick(s, 'wolves', 'Cleo');
    s = next(s, 'dawn');
    expectStep(s, 'vote');
  });
});

describe('Spieler entfernen (Admin)', () => {
  it('entfernt das Opfer während der Nacht: niemand stirbt', () => {
    let s = game(['werwolf', 'hexe', 'dorfbewohner', 'dorfbewohner', 'dorfbewohner']);
    s = next(s, 'night_start');
    s = pick(s, 'wolves', 'Cleo');
    expectStep(s, 'witch_heal');
    s = removePlayer(s, id('Cleo'));
    expect(getPrompt(s).read).toMatch(/kein Opfer/);
    s = next(s, 'witch_heal');
    s = pick(s, 'witch_poison');
    expectStep(s, 'dawn');
    expect(s.current.deaths).toEqual([]);
    expect(getPrompt(s).read).toMatch(/niemand gestorben/);
  });

  it('ohne Rolleneffekte: kein Jägerschuss, Liebespartner lebt weiter', () => {
    let s = game(['amor', 'werwolf', 'jaeger', 'dorfbewohner', 'dorfbewohner', 'dorfbewohner']);
    s = next(s, 'night_start');
    s = pick(s, 'cupid', 'Cleo', 'Dana');
    s = next(s, 'lovers');
    expectStep(s, 'wolves');
    s = removePlayer(s, id('Cleo'));
    expect(alive(s, 'Dana')).toBe(true);
    expect(s.lovers).toBeNull();
    expectStep(s, 'wolves');
    expect(s.queue.some((q) => q.kind === 'hunter')).toBe(false);
  });

  it('entfernt den Werwolf, der gerade dran ist → Siegprüfung', () => {
    let s = game(['werwolf', 'dorfbewohner', 'dorfbewohner', 'dorfbewohner']);
    s = next(s, 'night_start');
    expectStep(s, 'wolves');
    s = removePlayer(s, id('Anna'));
    expect(s.phase).toBe('over');
    expect(s.winner).toBe('dorf');
  });

  it('Hauptmann entfernt → Erzähler wählt Nachfolger, danach geht es weiter', () => {
    let s = game(['werwolf', 'werwolf', 'dorfbewohner', 'dorfbewohner', 'dorfbewohner', 'dorfbewohner']);
    s = next(s, 'night_start');
    s = pick(s, 'wolves', 'Cleo');
    s = next(s, 'dawn');
    s = pick(s, 'captain_election', 'Dana');
    expectStep(s, 'vote');
    s = removePlayer(s, id('Dana'));
    expectStep(s, 'successor');
    expect(getPrompt(s).read).toMatch(/verlassen/);
    s = pick(s, 'successor', 'Emil');
    expectStep(s, 'vote');
    expect(s.captain).toBe('emil');
  });

  it('Jäger wird entfernt, während er schießen soll', () => {
    let s = game(['jaeger', 'werwolf', 'werwolf', 'dorfbewohner', 'dorfbewohner', 'dorfbewohner']);
    s = next(s, 'night_start');
    s = pick(s, 'wolves', 'Anna');
    s = next(s, 'dawn');
    expectStep(s, 'hunter');
    s = removePlayer(s, id('Anna'));
    expectStep(s, 'captain_election');
  });
});

describe('Dieb', () => {
  // 4 Spieler + 2 Zusatzkarten: Anna Dieb, Ben Werwolf, Cleo/Dana Dorf, Extra: Seherin, Werwolf
  it('nimmt eine Zusatzkarte und spielt sie in derselben Nacht', () => {
    let s = game(['dieb', 'werwolf', 'dorfbewohner', 'dorfbewohner', 'seherin', 'werwolf'], {}, 4);
    expect(s.extraCards).toEqual(['seherin', 'werwolf']);
    s = next(s, 'night_start');
    expectStep(s, 'thief');
    const p = getPrompt(s);
    expect(p.input.type === 'options' && p.input.options.map((o) => o.id)).toEqual(['card0', 'card1', 'keep']);
    s = opt(s, 'thief', 'card0');
    expect(player(s, 'anna')!.role).toBe('seherin');
    expect(s.extraCards).toEqual(['dieb', 'werwolf']);
    expectStep(s, 'seer');
    expect(getPrompt(s).read).toMatch(/^Dieb, schließe deine Augen\./);
  });

  it('muss bei zwei Werwölfen einen nehmen', () => {
    let s = game(['dieb', 'seherin', 'dorfbewohner', 'dorfbewohner', 'werwolf', 'werwolf'], {}, 4);
    // kein Werwolf unter den Spielern: Sieg wird erst nach dem Dieb geprüft
    s = next(s, 'night_start');
    const p = getPrompt(s);
    expect(p.input.type === 'options' && p.input.options.map((o) => o.id)).toEqual(['card0', 'card1']);
    expect(submit(s, { type: 'option', id: 'keep' })).toBe(s);
    s = opt(s, 'thief', 'card1');
    expect(player(s, 'anna')!.role).toBe('werwolf');
    expect(isWerewolf(s, player(s, 'anna')!)).toBe(true);
  });

  it('tauscht nicht und wird Dorfbewohner', () => {
    let s = game(['dieb', 'werwolf', 'dorfbewohner', 'dorfbewohner', 'seherin', 'jaeger'], {}, 4);
    s = next(s, 'night_start');
    s = opt(s, 'thief', 'keep');
    expect(player(s, 'anna')!.role).toBe('dorfbewohner');
    // Seherin liegt nur als Zusatzkarte im Spiel → wird übersprungen
    expectStep(s, 'wolves');
  });

  it('verlangt Spieler + 2 Karten', () => {
    expect(() => game(['dieb', 'werwolf', 'dorfbewohner', 'dorfbewohner'], {}, 4)).toThrow();
  });
});

describe('Urwolf', () => {
  // Anna Urwolf, Ben Hexe, Cleo, Dana, Emil Dorf, Finn Seherin
  const deck: RoleId[] = ['urwolf', 'hexe', 'dorfbewohner', 'dorfbewohner', 'dorfbewohner', 'seherin'];

  it('infiziert das Opfer: es stirbt nicht und wird Werwolf', () => {
    let s = game(deck);
    s = next(s, 'night_start');
    s = pick(s, 'seer', 'Cleo');
    s = next(s, 'seer_result');
    s = pick(s, 'wolves', 'Cleo');
    expectStep(s, 'urwolf');
    // Urwolf hat den Schlaftext der Werwölfe nicht verbraucht
    expect(getPrompt(s).read).not.toMatch(/schließt eure Augen/);
    s = opt(s, 'urwolf', 'infect');
    expectStep(s, 'witch_heal');
    expect(getPrompt(s).read).toMatch(/^Werwölfe, schließt eure Augen\./);
    expect(getPrompt(s).read).toMatch(/kein Opfer/);
    s = next(s, 'witch_heal');
    s = pick(s, 'witch_poison');
    s = next(s, 'dawn');
    expect(alive(s, 'Cleo')).toBe(true);
    expect(isWerewolf(s, player(s, 'cleo')!)).toBe(true);
    expect(s.urwolfUsed).toBe(true);
    // in Nacht 2 nicht mehr verfügbar
    s = pick(s, 'captain_election', 'Dana');
    s = pick(s, 'vote');
    s = next(s, 'announce');
    s = next(s, 'night_start');
    s = pick(s, 'seer', 'Dana');
    s = next(s, 'seer_result');
    s = pick(s, 'wolves', 'Dana');
    expectStep(s, 'witch_heal');
  });

  it('Infizierte zählen für den Sieg der Werwölfe', () => {
    let s = game(['urwolf', 'dorfbewohner', 'dorfbewohner', 'dorfbewohner']);
    s = next(s, 'night_start');
    s = pick(s, 'wolves', 'Ben');
    s = opt(s, 'urwolf', 'infect');
    s = next(s, 'dawn');
    s = pick(s, 'captain_election', 'Cleo');
    s = pick(s, 'vote', 'Cleo');
    s = next(s, 'announce');
    s = pick(s, 'successor', 'Dana');
    expect(s.winner).toBeNull();
    s = next(s, 'night_start');
    expectStep(s, 'wolves');
    expect(getPrompt(s).hint).toMatch(/Ben \(infiziert\)/);
    s = pick(s, 'wolves', 'Dana');
    s = next(s, 'dawn');
    expect(s.winner).toBe('werwolf');
  });
});

describe('Weißer Werwolf', () => {
  it('tötet in Nacht 2 einen Werwolf und gewinnt allein', () => {
    // Anna Weißer Werwolf, Ben Werwolf, Cleo, Dana Dorf
    let s = game(['weisserwolf', 'werwolf', 'dorfbewohner', 'dorfbewohner'], { captainElection: false });
    s = next(s, 'night_start');
    s = pick(s, 'wolves', 'Cleo');
    s = next(s, 'dawn');
    s = pick(s, 'vote', 'Dana');
    s = next(s, 'announce');
    // nur Werwölfe leben, aber der Weiße ist dabei → noch kein Sieg
    expect(s.winner).toBeNull();
    expect(s.night).toBe(2);
    s = next(s, 'night_start');
    expectStep(s, 'wolves');
    const cand = getPrompt(s).input;
    expect(cand.type === 'players' && cand.candidates).toEqual(['anna', 'ben']);
    s = pick(s, 'wolves', 'Ben');
    expectStep(s, 'whitewolf');
    s = pick(s, 'whitewolf', 'Ben');
    s = next(s, 'dawn');
    expect(s.winner).toBe('weisserwolf');
  });

  it('darf niemanden töten', () => {
    let s = game(['weisserwolf', 'werwolf', 'dorfbewohner', 'dorfbewohner', 'dorfbewohner', 'dorfbewohner']);
    s = setPhase(s, 'night');
    s = next(s, 'night_start');
    s = pick(s, 'wolves', 'Cleo');
    s = pick(s, 'whitewolf');
    s = next(s, 'dawn');
    expect(alive(s, 'Ben')).toBe(true);
  });
});

describe('Extras', () => {
  it('Die Alte überlebt den ersten Angriff, nicht den zweiten', () => {
    let s = game(['alte', 'werwolf', 'dorfbewohner', 'dorfbewohner', 'dorfbewohner'], { captainElection: false });
    s = next(s, 'night_start');
    s = pick(s, 'wolves', 'Anna');
    expectStep(s, 'dawn');
    expect(alive(s, 'Anna')).toBe(true);
    expect(s.alteHit).toBe(true);
    s = next(s, 'dawn');
    s = pick(s, 'vote');
    s = next(s, 'announce');
    s = next(s, 'night_start');
    s = pick(s, 'wolves', 'Anna');
    expect(alive(s, 'Anna')).toBe(false);
  });

  it('Die Alte vom Dorf getötet: Dorf verliert die Fähigkeiten', () => {
    let s = game(['alte', 'werwolf', 'seherin', 'dorfbewohner', 'dorfbewohner'], { captainElection: false });
    s = next(s, 'night_start');
    s = pick(s, 'seer', 'Ben');
    s = next(s, 'seer_result');
    s = pick(s, 'wolves', 'Dana');
    s = next(s, 'dawn');
    s = pick(s, 'vote', 'Anna');
    s = next(s, 'announce');
    expect(s.powersLost).toBe(true);
    s = next(s, 'night_start');
    expectStep(s, 'wolves');
  });

  it('Dorfdepp wird verschont und verliert das Stimmrecht', () => {
    let s = game(['dorfdepp', 'werwolf', 'werwolf', 'dorfbewohner', 'dorfbewohner', 'dorfbewohner'], {
      captainElection: false,
    });
    s = next(s, 'night_start');
    s = pick(s, 'wolves', 'Dana');
    s = next(s, 'dawn');
    s = pick(s, 'vote', 'Anna');
    expectStep(s, 'announce');
    expect(alive(s, 'Anna')).toBe(true);
    expect(player(s, 'anna')!.canVote).toBe(false);
    expect(s.current.text).toMatch(/Dorfdepp/);
  });

  it('Heiler schützt vor den Werwölfen, nicht zweimal denselben', () => {
    let s = game(['heiler', 'werwolf', 'dorfbewohner', 'dorfbewohner', 'dorfbewohner'], { captainElection: false });
    s = next(s, 'night_start');
    s = pick(s, 'guard', 'Cleo');
    s = pick(s, 'wolves', 'Cleo');
    expect(alive(s, 'Cleo')).toBe(true);
    s = next(s, 'dawn');
    s = pick(s, 'vote');
    s = next(s, 'announce');
    s = next(s, 'night_start');
    const inp = getPrompt(s).input;
    expect(inp.type === 'players' && inp.candidates).not.toContain('cleo');
  });

  it('Ritter: der nächste Werwolf links stirbt in der folgenden Nacht', () => {
    // Sitzreihenfolge: Anna Ritter, Ben Dorf, Cleo Werwolf, Dana Werwolf, Emil, Finn Dorf
    let s = game(['ritter', 'dorfbewohner', 'werwolf', 'werwolf', 'dorfbewohner', 'dorfbewohner'], {
      captainElection: false,
    });
    s = next(s, 'night_start');
    s = pick(s, 'wolves', 'Anna');
    expect(s.tetanus?.id).toBe('cleo');
    expect(alive(s, 'Cleo')).toBe(true);
    s = next(s, 'dawn');
    s = pick(s, 'vote');
    s = next(s, 'announce');
    s = next(s, 'night_start');
    s = pick(s, 'wolves', 'Ben');
    expectStep(s, 'dawn');
    expect(alive(s, 'Cleo')).toBe(false);
    expect(player(s, 'cleo')!.deathCause).toBe('ritter');
  });

  it('Fuchs zeigt auf drei Spieler: Werwolf dabei oder Gabe weg', () => {
    // Anna Fuchs, Ben Dorf, Cleo Dorf, Dana Werwolf, Emil Dorf, Finn Dorf
    let s = game(['fuchs', 'dorfbewohner', 'dorfbewohner', 'werwolf', 'dorfbewohner', 'dorfbewohner']);
    s = next(s, 'night_start');
    expect(submit(s, { type: 'players', ids: ['ben'] })).toBe(s); // zu wenige
    s = pick(s, 'fox', 'Ben', 'Dana', 'Finn');
    expectStep(s, 'fox_result');
    expect(s.current.result).toBe(true);
    s = next(s, 'fox_result');
    s = setPhase(s, 'night');
    s = next(s, 'night_start');
    s = pick(s, 'fox', 'Ben', 'Cleo', 'Emil');
    expect(s.current.result).toBe(false);
    expect(s.foxActive).toBe(false);
  });

  it('Bärenführer: Bär brummt bei Werwolf-Nachbarn (Tote übersprungen)', () => {
    // Anna Bär, Ben Dorf, Cleo Werwolf, Dana Dorf
    let s = game(['baerenfuehrer', 'dorfbewohner', 'werwolf', 'dorfbewohner'], { captainElection: false });
    s = next(s, 'night_start');
    s = pick(s, 'wolves', 'Dana');
    s = next(s, 'dawn');
    // Nachbarn: Ben und (Dana tot →) Cleo
    expectStep(s, 'bear');
    expect(s.current.result).toBe(true);
    expect(getPrompt(s).read).toMatch(/brummt/);
  });

  it('Wildes Kind wird Werwolf, wenn sein Vorbild stirbt', () => {
    let s = game(['wildeskind', 'werwolf', 'dorfbewohner', 'dorfbewohner', 'dorfbewohner'], { captainElection: false });
    s = next(s, 'night_start');
    s = pick(s, 'wildchild', 'Cleo');
    s = pick(s, 'wolves', 'Cleo');
    s = next(s, 'dawn');
    expect(isWerewolf(s, player(s, 'anna')!)).toBe(true);
    expect(s.wildChildTurned).toBe(true);
  });
});

describe('Mehrfach-Rollen', () => {
  it('zwei Seherinnen wachen gemeinsam auf und sehen sich nicht gegenseitig', () => {
    let s = game(['seherin', 'seherin', 'werwolf', 'dorfbewohner', 'dorfbewohner']);
    expect(s.queue.filter((q) => q.kind === 'seer')).toHaveLength(1);
    s = next(s, 'night_start');
    const p = getPrompt(s);
    expect(p.hint).toMatch(/Anna und Ben \(gemeinsam\)/);
    expect(p.input.type === 'players' && p.input.candidates).toEqual(['cleo', 'dana', 'emil']);
  });

  it('zwei Hexen teilen sich die Tränke, Selbstrettung gilt für beide', () => {
    let s = game(['hexe', 'hexe', 'werwolf', 'dorfbewohner', 'dorfbewohner'], { witchSelfHeal: false });
    s = next(s, 'night_start');
    s = pick(s, 'wolves', 'Ben');
    expect(getPrompt(s).input.type).toBe('next');
    expect(getPrompt(s).hint).toMatch(/nicht selbst retten/);
  });

  it('jede Alte überlebt ihren eigenen ersten Angriff', () => {
    let s = game(['alte', 'alte', 'werwolf', 'dorfbewohner', 'dorfbewohner', 'dorfbewohner'], { captainElection: false });
    s = next(s, 'night_start');
    s = pick(s, 'wolves', 'Anna');
    expect(alive(s, 'Anna')).toBe(true);
    s = next(s, 'dawn');
    s = pick(s, 'vote');
    s = next(s, 'announce');
    s = next(s, 'night_start');
    s = pick(s, 'wolves', 'Ben');
    expect(alive(s, 'Ben')).toBe(true);
  });

  it('zwei Jäger schießen beide', () => {
    let s = game(['jaeger', 'jaeger', 'amor', 'werwolf', 'werwolf', 'dorfbewohner', 'dorfbewohner'], { hunterAlways: true });
    s = next(s, 'night_start');
    s = pick(s, 'cupid', 'Anna', 'Ben');
    s = next(s, 'lovers');
    s = pick(s, 'wolves', 'Anna');
    s = next(s, 'dawn');
    expectStep(s, 'hunter');
    expect(s.queue.some((q) => q.kind === 'hunter' && q.pid === 'ben')).toBe(true);
  });
});

describe('Admin & Undo', () => {
  const deck: RoleId[] = ['werwolf', 'werwolf', 'dorfbewohner', 'dorfbewohner', 'dorfbewohner', 'jaeger'];

  it('töten mit Effekten und wiederbeleben', () => {
    let s = game(deck);
    s = next(s, 'night_start');
    s = killPlayer(s, id('Finn'));
    expectStep(s, 'announce');
    s = next(s, 'announce');
    s = pick(s, 'hunter', 'Cleo');
    s = next(s, 'announce');
    expectStep(s, 'wolves');
    s = revivePlayer(s, id('Cleo'));
    expect(alive(s, 'Cleo')).toBe(true);
  });

  it('Schritt überspringen und Phase wechseln', () => {
    let s = game(deck);
    s = skipStep(s);
    expectStep(s, 'wolves');
    s = setPhase(s, 'day');
    expectStep(s, 'dawn');
    expect(s.day).toBe(1);
    s = setPhase(s, 'night');
    expect(s.night).toBe(2);
  });

  it('Undo stellt den vorherigen Zustand exakt wieder her', () => {
    let store = createStore(game(deck));
    store = apply(store, (s) => submit(s, { type: 'next' }));
    const before = store.state;
    store = apply(store, (s) => submit(s, { type: 'players', ids: ['cleo'] }));
    expect(store.state.nightData.wolfTarget).toBe('cleo');
    store = undo(store);
    expect(store.state).toBe(before);
    expect(store.state.nightData.wolfTarget).toBeNull();
    store = undo(store);
    expect(store.state.current.kind).toBe('night_start');
    expect(undo(store)).toBe(store);
  });

  it('Spielstand ist serialisierbar (localStorage)', () => {
    let s = game(deck);
    s = next(s, 'night_start');
    const copy = JSON.parse(JSON.stringify(s));
    expect(copy).toEqual(s);
    expect(getPrompt(copy).kind).toBe('wolves');
  });

  it('checkWinner: niemand übrig', () => {
    let s = game(['werwolf', 'dorfbewohner']);
    s = { ...s, players: s.players.map((p) => ({ ...p, alive: false })) };
    expect(checkWinner(s)).toBe('niemand');
  });
});
