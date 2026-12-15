// Reine Spiellogik als Zustandsmaschine. Kein UI-Code.
// Jede öffentliche Funktion nimmt einen Zustand und gibt einen NEUEN Zustand zurück.

import { ROLES, ROLE_LIST, type RoleId, type Team } from './roles';

// ---------------------------------------------------------------- Typen

export interface Settings {
  /** Rolle der Toten beim Verkünden aufdecken */
  revealRoles: boolean;
  /** Hexe darf sich selbst mit dem Heiltrank retten */
  witchSelfHeal: boolean;
  /** Am 1. Tag wird ein Hauptmann gewählt */
  captainElection: boolean;
  /** Verliebte zeigen sich in der ersten Nacht gegenseitig ihre Karten (Anleitung: nein) */
  loversShowCards: boolean;
  /** Jäger schießt bei jedem Tod (Anleitung: nur bei Werwölfen oder Hinrichtung) */
  hunterAlways: boolean;
}

export const DEFAULT_SETTINGS: Settings = {
  revealRoles: true,
  witchSelfHeal: true,
  captainElection: true,
  loversShowCards: false,
  hunterAlways: false,
};

export type DeathCause =
  | 'wolves'
  | 'poison'
  | 'whitewolf'
  | 'grief'
  | 'hunter'
  | 'vote'
  | 'ritter'
  | 'admin';

export const CAUSE_LABEL: Record<DeathCause, string> = {
  wolves: 'von den Werwölfen gefressen',
  poison: 'von der Hexe vergiftet',
  whitewolf: 'vom Weißen Werwolf getötet',
  grief: 'aus Liebeskummer gestorben',
  hunter: 'vom Jäger erschossen',
  vote: 'vom Dorf verurteilt',
  ritter: 'am rostigen Schwert gestorben',
  admin: 'vom Erzähler getötet',
};

export interface Player {
  id: string;
  name: string;
  /** aktuelle Rolle (kann sich durch den Dieb oder den Erzähler ändern) */
  role: RoleId;
  /** Rolle beim Verteilen */
  startRole: RoleId;
  alive: boolean;
  /** vom Erzähler aus der Runde entfernt (ohne Rolleneffekte) */
  removed: boolean;
  /** vom Urwolf infiziert: zählt als Werwolf */
  infected: boolean;
  /** darf abstimmen (Dorfdepp verliert das Recht) */
  canVote: boolean;
  deathCause?: DeathCause;
}

export interface Death {
  id: string;
  cause: DeathCause;
}

export type StepKind =
  | 'night_start'
  | 'thief'
  | 'cupid'
  | 'lovers'
  | 'wildchild'
  | 'seer'
  | 'seer_result'
  | 'fox'
  | 'fox_result'
  | 'guard'
  | 'wolves'
  | 'urwolf'
  | 'whitewolf'
  | 'witch_heal'
  | 'witch_poison'
  | 'generic'
  | 'dawn'
  | 'bear'
  | 'captain_election'
  | 'vote'
  | 'announce'
  | 'hunter'
  | 'successor'
  | 'game_over';

export interface Step {
  kind: StepKind;
  /** betroffener Spieler (Jäger, alter Hauptmann, Ziel der Seherin …) */
  pid?: string;
  /** Rolle bei generischen Schritten */
  role?: RoleId;
  /** Vorlesetext bei Verkündungen */
  text?: string;
  /** Hinweis nur für den Erzähler */
  hint?: string;
  /** Folgeschritte, die nach diesem Schritt dran sind */
  followups?: Step[];
  /** Ergebnis-Daten (Seherin/Fuchs) */
  result?: boolean;
  /** Tote, die dieser Schritt verkündet */
  deaths?: Death[];
}

export type Winner = 'dorf' | 'werwolf' | 'liebespaar' | 'weisserwolf' | 'niemand';

export const WINNER_LABEL: Record<Winner, string> = {
  dorf: 'Das Dorf hat gewonnen!',
  werwolf: 'Die Werwölfe haben gewonnen!',
  liebespaar: 'Das Liebespaar hat gewonnen!',
  weisserwolf: 'Der Weiße Werwolf hat gewonnen!',
  niemand: 'Niemand hat überlebt.',
};

export interface NightData {
  wolfTarget: string | null;
  protected: string | null;
  infected: string | null;
  healed: boolean;
  poisoned: string | null;
  whiteTarget: string | null;
}

export interface GameState {
  version: 1;
  players: Player[];
  settings: Settings;
  /** übrige Karten für den Dieb */
  extraCards: RoleId[];
  night: number;
  day: number;
  phase: 'night' | 'day' | 'over';
  current: Step;
  queue: Step[];
  /** erledigte Schritte in der aktuellen Phase (Fortschrittsbalken) */
  phaseDone: number;
  lovers: [string, string] | null;
  captain: string | null;
  potions: { heal: boolean; poison: boolean };
  urwolfUsed: boolean;
  foxActive: boolean;
  guardLast: string | null;
  wildChildModel: string | null;
  wildChildTurned: boolean;
  /** Die Alte hat ihren ersten Angriff schon überlebt */
  alteHit: boolean;
  /** Alte, die ihren ersten Angriff schon überlebt haben (bei mehreren Alten) */
  alteHits?: string[];
  /** Dorfdepp wurde schon aufgedeckt */
  idiotRevealed: boolean;
  /** Die Alte wurde vom Dorf getötet: alle Dorf-Fähigkeiten weg */
  powersLost: boolean;
  /** Werwolf, der am Schwert des Ritters stirbt */
  tetanus: { id: string; night: number } | null;
  nightData: NightData;
  /** Vorlesetext „… schließe deine Augen“, der vor dem nächsten Schritt kommt */
  sleepText: string;
  winner: Winner | null;
  log: string[];
}

// ---------------------------------------------------------------- Eingaben

export type Input =
  | { type: 'next' }
  | { type: 'players'; ids: string[] }
  | { type: 'option'; id: string };

export interface PromptOption {
  id: string;
  label: string;
  emoji?: string;
  icon?: string;
  primary?: boolean;
}

export type PromptInput =
  | { type: 'next'; label: string }
  | {
      type: 'players';
      min: number;
      max: number;
      candidates: string[];
      noneLabel?: string;
      confirm: (ids: string[]) => string;
    }
  | { type: 'options'; options: PromptOption[] };

export interface Prompt {
  kind: StepKind;
  phaseLabel: string;
  title: string;
  emoji: string;
  /** laut vorlesen */
  read: string;
  /** nur für den Erzähler */
  hint?: string;
  /** große Anzeige (z. B. Ergebnis der Seherin) */
  big?: { emoji: string; label: string; icon?: string };
  /** Schlüssel für ein Bild-Icon (Rollen-ID oder z. B. 'nacht', 'tag', 'hand'); die UI fällt sonst auf emoji zurück */
  icon?: string;
  input: PromptInput;
  progress: number;
}

// ---------------------------------------------------------------- Hilfen

const clone = <T>(x: T): T => structuredClone(x);

export function player(s: GameState, id: string | null | undefined): Player | undefined {
  return id ? s.players.find((p) => p.id === id) : undefined;
}

export function nameOf(s: GameState, id: string | null | undefined): string {
  return player(s, id)?.name ?? '?';
}

export function inGame(s: GameState): Player[] {
  return s.players.filter((p) => !p.removed);
}

export function alivePlayers(s: GameState): Player[] {
  return s.players.filter((p) => p.alive && !p.removed);
}

/** alle lebenden Spieler mit dieser Rolle, die ihre Fähigkeit noch haben (Mehrfach-Rollen handeln gemeinsam) */
function powered(s: GameState, role: RoleId): Player[] {
  return alivePlayers(s).filter((p) => p.role === role && hasPower(s, p));
}

function groupNames(players: Player[]): string {
  const names = players.map((p) => p.name);
  return names.length > 1 ? `${joinNames(names)} (gemeinsam)` : (names[0] ?? '?');
}

function aliveWithRole(s: GameState, role: RoleId): Player | undefined {
  return alivePlayers(s).find((p) => p.role === role);
}

export function isWerewolf(s: GameState, p: Player): boolean {
  if (p.infected) return true;
  if (p.role === 'wildeskind' && s.wildChildTurned) return true;
  return ROLES[p.role].team === 'werwolf' || p.role === 'weisserwolf';
}

/** Team am Spielende (für die Auflösung) */
export function finalTeam(s: GameState, p: Player): Team | 'liebespaar' {
  if (s.lovers?.includes(p.id) && loversMixed(s)) return 'liebespaar';
  if (p.role === 'weisserwolf') return 'solo';
  return isWerewolf(s, p) ? 'werwolf' : 'dorf';
}

function loversMixed(s: GameState): boolean {
  if (!s.lovers) return false;
  const [a, b] = s.lovers.map((id) => player(s, id)!);
  if (!a || !b) return false;
  return isWerewolf(s, a) !== isWerewolf(s, b) || a.role === 'weisserwolf' || b.role === 'weisserwolf';
}

/** Hat die Rolle (noch) ihre Fähigkeit? Dorf-Rollen verlieren sie durch Die Alte. */
function hasPower(s: GameState, p: Player): boolean {
  return !(s.powersLost && ROLES[p.role].team === 'dorf' && !isWerewolf(s, p));
}

/** lebende Sitznachbarn (links = nächster in der Liste, rechts = vorheriger) */
export function neighbors(s: GameState, id: string): { left?: Player; right?: Player } {
  const ring = alivePlayers(s);
  const all = inGame(s);
  const idx = all.findIndex((p) => p.id === id);
  if (idx < 0) return {};
  const n = all.length;
  let left: Player | undefined;
  let right: Player | undefined;
  for (let i = 1; i < n; i++) {
    const p = all[(idx + i) % n];
    if (p.alive && p.id !== id) {
      left = p;
      break;
    }
  }
  for (let i = 1; i < n; i++) {
    const p = all[(idx - i + n) % n];
    if (p.alive && p.id !== id) {
      right = p;
      break;
    }
  }
  if (ring.filter((p) => p.id !== id).length === 0) return {};
  return { left, right };
}

function roleLabel(id: RoleId): string {
  return `${ROLES[id].emoji} ${ROLES[id].name}`;
}

function joinNames(names: string[]): string {
  if (names.length <= 1) return names[0] ?? '';
  return `${names.slice(0, -1).join(', ')} und ${names[names.length - 1]}`;
}

function emptyNight(): NightData {
  return {
    wolfTarget: null,
    protected: null,
    infected: null,
    healed: false,
    poisoned: null,
    whiteTarget: null,
  };
}

// ---------------------------------------------------------------- Spielstart

export interface NewGameOptions {
  players: { id: string; name: string }[];
  /** Kartenstapel (bei Dieb: Spieler + 2 Karten) */
  deck: RoleId[];
  settings?: Partial<Settings>;
  /** false = Karten in der gegebenen Reihenfolge verteilen (für Tests) */
  shuffle?: boolean;
  rng?: () => number;
}

export function requiredCards(playerCount: number, deck: RoleId[]): number {
  return deck.includes('dieb') ? playerCount + 2 : playerCount;
}

export function shuffleArray<T>(arr: T[], rng: () => number = Math.random): T[] {
  const a = [...arr];
  for (let i = a.length - 1; i > 0; i--) {
    const j = Math.floor(rng() * (i + 1));
    [a[i], a[j]] = [a[j], a[i]];
  }
  return a;
}

export function newGame(opts: NewGameOptions): GameState {
  const { players } = opts;
  if (players.length < 2) throw new Error('Zu wenige Spieler');
  const need = requiredCards(players.length, opts.deck);
  if (opts.deck.length !== need) {
    throw new Error(`Kartenanzahl passt nicht: ${opts.deck.length} statt ${need}`);
  }
  const deck = opts.shuffle === false ? [...opts.deck] : shuffleArray(opts.deck, opts.rng);
  const s: GameState = {
    version: 1,
    players: players.map((p, i) => ({
      id: p.id,
      name: p.name,
      role: deck[i],
      startRole: deck[i],
      alive: true,
      removed: false,
      infected: false,
      canVote: true,
    })),
    settings: { ...DEFAULT_SETTINGS, ...opts.settings },
    extraCards: deck.slice(players.length),
    night: 0,
    day: 0,
    phase: 'night',
    current: { kind: 'night_start' },
    queue: [],
    phaseDone: 0,
    lovers: null,
    captain: null,
    potions: { heal: true, poison: true },
    urwolfUsed: false,
    foxActive: true,
    guardLast: null,
    wildChildModel: null,
    wildChildTurned: false,
    alteHit: false,
    idiotRevealed: false,
    powersLost: false,
    tetanus: null,
    nightData: emptyNight(),
    sleepText: '',
    winner: null,
    log: [],
  };
  startNight(s);
  return s;
}

// ---------------------------------------------------------------- Phasen

const NIGHT_STEPS: Partial<Record<RoleId, StepKind[]>> = {
  dieb: ['thief'],
  amor: ['cupid', 'lovers'],
  wildeskind: ['wildchild'],
  seherin: ['seer'],
  fuchs: ['fox'],
  heiler: ['guard'],
  werwolf: ['wolves'],
  urwolf: ['urwolf'],
  weisserwolf: ['whitewolf'],
  hexe: ['witch_heal', 'witch_poison'],
};

function startNight(s: GameState) {
  s.phase = 'night';
  s.night += 1;
  s.nightData = emptyNight();
  s.phaseDone = 0;
  s.sleepText = '';
  const present = new Set<RoleId>(inGame(s).map((p) => p.role));
  if (s.night === 1) s.extraCards.forEach((r) => present.add(r));
  // Die Werwölfe erwachen immer (auch wenn nur infizierte oder das wilde Kind übrig sind)
  present.add('werwolf');
  const queue: Step[] = [];
  const defs = ROLE_LIST.filter((r) => r.night && present.has(r.id)).sort(
    (a, b) => a.night!.order - b.night!.order,
  );
  for (const def of defs) {
    const when = def.night!.when;
    if (when === 'first' && s.night !== 1) continue;
    if (when === 'even' && s.night % 2 !== 0) continue;
    const kinds = NIGHT_STEPS[def.id];
    if (kinds) kinds.forEach((kind) => queue.push({ kind }));
    else queue.push({ kind: 'generic', role: def.id });
  }
  s.current = { kind: 'night_start' };
  s.queue = queue;
  s.log.push(`— Nacht ${s.night} —`);
}

function startDay(s: GameState) {
  s.phase = 'day';
  s.day = s.night;
  s.phaseDone = 0;
  const queue: Step[] = [{ kind: 'bear' }];
  if (s.settings.captainElection && s.day === 1 && !s.captain) {
    queue.push({ kind: 'captain_election' });
  }
  queue.push({ kind: 'vote' });
  s.queue = queue;
  s.log.push(`— Tag ${s.day} —`);
  s.current = resolveDawn(s);
}

// ---------------------------------------------------------------- Tod

/** Tötet einen Spieler mit allen Rolleneffekten. Gibt Folgeschritte zurück. */
function kill(s: GameState, id: string, cause: DeathCause, deaths: Death[]): Step[] {
  const p = player(s, id);
  if (!p || !p.alive || p.removed) return [];
  p.alive = false;
  p.deathCause = cause;
  deaths.push({ id, cause });
  s.log.push(`${p.name} (${ROLES[p.role].name}) – ${CAUSE_LABEL[cause]}`);
  const follow: Step[] = [];

  // Die Alte: getötet vom Dorf, Jäger oder Hexe → Dorf verliert Fähigkeiten
  if (p.role === 'alte' && (cause === 'vote' || cause === 'hunter' || cause === 'poison')) {
    if (!s.powersLost) {
      s.powersLost = true;
      s.log.push('Die Alte wurde getötet – alle Dorfbewohner verlieren ihre Fähigkeiten.');
    }
  }
  // Wildes Kind: Vorbild stirbt → wird Werwolf
  if (s.wildChildModel === id && !s.wildChildTurned) {
    const child = s.players.find((x) => x.role === 'wildeskind' && x.alive && !x.removed);
    if (child) {
      s.wildChildTurned = true;
      s.log.push(`${child.name} (Wildes Kind) wird zum Werwolf.`);
    }
  }
  // Jäger schießt – laut Anleitung nur, wenn ihn die Werwölfe oder das Dorf töten
  const hunterShoots =
    s.settings.hunterAlways || cause === 'wolves' || cause === 'vote' || cause === 'admin';
  if (p.role === 'jaeger' && hasPower(s, p) && hunterShoots) {
    follow.push({ kind: 'hunter', pid: id });
  }
  // Hauptmann bestimmt Nachfolger
  if (s.captain === id) {
    follow.push({ kind: 'successor', pid: id });
  }
  // Liebespaar stirbt mit
  if (s.lovers?.includes(id)) {
    const other = s.lovers[0] === id ? s.lovers[1] : s.lovers[0];
    follow.push(...kill(s, other, 'grief', deaths));
  }
  return follow;
}

function deathSentence(s: GameState, d: Death): string {
  const p = player(s, d.id)!;
  const role = s.settings.revealRoles ? ` (${roleLabel(p.role)})` : '';
  switch (d.cause) {
    case 'grief':
      return `${p.name}${role} ist aus Liebeskummer gestorben.`;
    case 'hunter':
      return `${p.name}${role} wurde vom Jäger erschossen.`;
    case 'vote':
      return `${p.name}${role} wurde vom Dorf hingerichtet.`;
    case 'admin':
      return `${p.name}${role} ist gestorben.`;
    default:
      return `${p.name}${role} ist in dieser Nacht gestorben.`;
  }
}

function causeHint(s: GameState, deaths: Death[]): string {
  return deaths.map((d) => `${nameOf(s, d.id)}: ${CAUSE_LABEL[d.cause]}`).join('\n');
}

/** Opfer der Werwölfe nach Schutz und Infektion (das sieht die Hexe) */
export function wolfVictim(s: GameState): string | null {
  const n = s.nightData;
  if (!n.wolfTarget) return null;
  if (n.protected === n.wolfTarget) return null;
  if (n.infected === n.wolfTarget) return null;
  const p = player(s, n.wolfTarget);
  if (!p || !p.alive || p.removed) return null;
  return n.wolfTarget;
}

function resolveDawn(s: GameState): Step {
  const deaths: Death[] = [];
  const follow: Step[] = [];
  const n = s.nightData;
  const hints: string[] = [];

  // Ritter: Tetanus aus der Vornacht
  if (s.tetanus && s.tetanus.night < s.night) {
    follow.push(...kill(s, s.tetanus.id, 'ritter', deaths));
    s.tetanus = null;
  }

  const victim = wolfVictim(s);
  if (n.wolfTarget && !victim) {
    if (n.protected === n.wolfTarget) hints.push(`${nameOf(s, n.wolfTarget)} wurde vom Heiler beschützt.`);
    if (n.infected === n.wolfTarget) hints.push(`${nameOf(s, n.wolfTarget)} wurde infiziert.`);
  }
  if (victim && n.healed) {
    hints.push(`${nameOf(s, victim)} wurde von der Hexe gerettet.`);
  } else if (victim) {
    const p = player(s, victim)!;
    if (p.role === 'alte' && !(s.alteHits ?? []).includes(p.id) && hasPower(s, p)) {
      s.alteHit = true;
      s.alteHits = [...(s.alteHits ?? []), p.id];
      hints.push(`${p.name} (Die Alte) hat den Angriff überlebt.`);
    } else {
      follow.push(...kill(s, victim, 'wolves', deaths));
      if (p.role === 'ritter' && hasPower(s, p)) {
        const all = inGame(s);
        const idx = all.findIndex((x) => x.id === p.id);
        for (let i = 1; i < all.length; i++) {
          const q = all[(idx + i) % all.length];
          if (q.alive && isWerewolf(s, q)) {
            s.tetanus = { id: q.id, night: s.night };
            hints.push(`${q.name} hat sich am rostigen Schwert verletzt und stirbt in der nächsten Nacht.`);
            break;
          }
        }
      }
    }
  }
  if (n.whiteTarget) follow.push(...kill(s, n.whiteTarget, 'whitewolf', deaths));
  if (n.poisoned) follow.push(...kill(s, n.poisoned, 'poison', deaths));

  const lines = ['Es wird Tag. Das Dorf erwacht – alle öffnen die Augen.'];
  if (deaths.length === 0) lines.push('In dieser Nacht ist niemand gestorben.');
  else deaths.forEach((d) => lines.push(deathSentence(s, d)));
  const hint = [causeHint(s, deaths), ...hints].filter(Boolean).join('\n');
  return { kind: 'dawn', text: lines.join('\n'), hint, followups: follow, deaths };
}

// ---------------------------------------------------------------- Sieg

export function checkWinner(s: GameState): Winner | null {
  const alive = alivePlayers(s);
  if (alive.length === 0) return 'niemand';
  if (
    s.lovers &&
    alive.length === 2 &&
    alive.every((p) => s.lovers!.includes(p.id)) &&
    loversMixed(s)
  ) {
    return 'liebespaar';
  }
  const wolves = alive.filter((p) => isWerewolf(s, p));
  const white = alive.some((p) => p.role === 'weisserwolf');
  if (alive.length === 1 && alive[0].role === 'weisserwolf') return 'weisserwolf';
  if (wolves.length === 0) return 'dorf';
  if (wolves.length === alive.length && !white) return 'werwolf';
  return null;
}

// ---------------------------------------------------------------- Ablauf

/** Solange einer dieser Schritte aussteht, wird der Sieg noch nicht geprüft
 * (der Jäger kann noch schießen, der Dieb kann noch zum Werwolf werden). */
const BLOCKS_WIN_CHECK: StepKind[] = ['announce', 'hunter', 'thief'];

function isApplicable(s: GameState, step: Step): boolean {
  const alive = alivePlayers(s);
  switch (step.kind) {
    case 'thief':
      return !!aliveWithRole(s, 'dieb') && s.extraCards.length === 2;
    case 'cupid':
      return !!aliveWithRole(s, 'amor');
    case 'lovers':
      return !!s.lovers;
    case 'wildchild':
      return !!aliveWithRole(s, 'wildeskind') && !s.wildChildModel;
    case 'seer':
      return powered(s, 'seherin').length > 0;
    case 'fox':
      return powered(s, 'fuchs').length > 0 && s.foxActive;
    case 'guard':
      return powered(s, 'heiler').length > 0;
    case 'wolves':
      return alive.some((p) => isWerewolf(s, p));
    case 'urwolf': {
      const p = aliveWithRole(s, 'urwolf');
      const t = s.nightData.wolfTarget;
      return (
        !!p && !s.urwolfUsed && !!t && s.nightData.protected !== t && !!player(s, t)?.alive
      );
    }
    case 'whitewolf': {
      const p = aliveWithRole(s, 'weisserwolf');
      return !!p && alive.some((q) => q.id !== p.id && isWerewolf(s, q));
    }
    case 'witch_heal':
    case 'witch_poison':
      return powered(s, 'hexe').length > 0 && (s.potions.heal || s.potions.poison);
    case 'generic':
      return !!step.role && !!aliveWithRole(s, step.role);
    case 'bear':
      return powered(s, 'baerenfuehrer').length > 0;
    case 'captain_election':
      return !s.captain && alive.length > 1;
    case 'hunter':
    case 'successor':
      return alive.some((p) => p.id !== step.pid);
    default:
      return true;
  }
}

/** Nächsten Schritt aktivieren (prüft vorher den Sieg) */
function advance(s: GameState) {
  for (;;) {
    const next = s.queue[0];
    if (!s.queue.some((q) => BLOCKS_WIN_CHECK.includes(q.kind))) {
      const w = checkWinner(s);
      if (w) {
        endGame(s, w);
        return;
      }
    }
    if (!next) {
      if (s.phase === 'night') startDay(s);
      else startNight(s);
      return;
    }
    s.queue.shift();
    if (isApplicable(s, next)) {
      s.current = activate(s, next);
      return;
    }
  }
}

function activate(s: GameState, step: Step): Step {
  if (step.kind === 'bear') {
    const lines: string[] = [];
    let growl = false;
    for (const bear of powered(s, 'baerenfuehrer')) {
      const { left, right } = neighbors(s, bear.id);
      const g = [left, right].some((p) => p && isWerewolf(s, p));
      growl = growl || g;
      lines.push(
        `Nachbarn von ${bear.name}: ${[left, right]
          .filter(Boolean)
          .map((p) => p!.name)
          .join(' und ')}${g ? ' → brummt' : ''}`,
      );
    }
    return {
      ...step,
      result: growl,
      text: growl ? 'Der Bär brummt: „Grrrrr!“' : 'Der Bär bleibt heute Morgen still.',
      hint: lines.join('\n'),
    };
  }
  return step;
}

function endGame(s: GameState, w: Winner) {
  s.phase = 'over';
  s.winner = w;
  s.queue = [];
  s.current = { kind: 'game_over' };
  s.log.push(WINNER_LABEL[w]);
}

function finishStep(s: GameState, followups: Step[] = []) {
  s.phaseDone += 1;
  s.queue.unshift(...followups);
  advance(s);
}

function announce(s: GameState, text: string, deaths: Death[], followups: Step[], hint?: string): Step {
  return {
    kind: 'announce',
    text,
    deaths,
    followups,
    hint: hint ?? (deaths.length ? causeHint(s, deaths) : undefined),
  };
}

// ---------------------------------------------------------------- Eingabe anwenden

export function submit(state: GameState, input: Input): GameState {
  const s = clone(state);
  const step = s.current;
  const ids = input.type === 'players' ? input.ids : [];
  const option = input.type === 'option' ? input.id : '';
  const sleep = (role: RoleId) => {
    s.sleepText = ROLES[role].night?.sleep ?? '';
  };
  if (step.kind !== 'urwolf') s.sleepText = '';

  switch (step.kind) {
    case 'game_over':
      return state;

    case 'thief': {
      const thief = aliveWithRole(s, 'dieb')!;
      const bothWolves = s.extraCards.every((r) => ROLES[r].team === 'werwolf');
      const idx = option === 'card0' ? 0 : option === 'card1' ? 1 : -1;
      if (idx < 0 && bothWolves) return state; // muss einen Werwolf nehmen
      if (idx >= 0) {
        const taken = s.extraCards[idx];
        s.extraCards[idx] = 'dieb';
        thief.role = taken;
        s.log.push(`${thief.name} (Dieb) nimmt die Karte ${ROLES[taken].name}.`);
      } else {
        thief.role = 'dorfbewohner';
        s.log.push(`${thief.name} (Dieb) behält keine Karte und wird Dorfbewohner.`);
      }
      sleep('dieb');
      break;
    }

    case 'cupid': {
      if (ids.length !== 2) return state;
      s.lovers = [ids[0], ids[1]];
      s.log.push(`Liebespaar: ${nameOf(s, ids[0])} und ${nameOf(s, ids[1])}`);
      sleep('amor');
      break;
    }

    case 'lovers':
      break;

    case 'wildchild': {
      if (ids.length !== 1) return state;
      s.wildChildModel = ids[0];
      s.log.push(`Vorbild des wilden Kindes: ${nameOf(s, ids[0])}`);
      sleep('wildeskind');
      break;
    }

    case 'seer': {
      if (ids.length !== 1) return state;
      s.log.push(`Seherin sieht ${nameOf(s, ids[0])}.`);
      s.phaseDone += 1;
      s.current = { kind: 'seer_result', pid: ids[0] };
      return s;
    }
    case 'seer_result':
      sleep('seherin');
      break;

    case 'fox': {
      const need = Math.min(3, alivePlayers(s).length);
      if (ids.length !== need) return state;
      const found = ids.some((id) => {
        const p = player(s, id);
        return !!p && isWerewolf(s, p);
      });
      if (!found) s.foxActive = false;
      s.log.push(`Fuchs schnüffelt bei ${joinNames(ids.map((id) => nameOf(s, id)))}: ${found ? 'Werwolf dabei' : 'kein Werwolf – verliert die Gabe'}.`);
      s.phaseDone += 1;
      s.current = { kind: 'fox_result', pid: ids[0], result: found };
      return s;
    }
    case 'fox_result':
      sleep('fuchs');
      break;

    case 'guard': {
      if (ids.length !== 1) return state;
      s.nightData.protected = ids[0];
      s.guardLast = ids[0];
      s.log.push(`Heiler schützt ${nameOf(s, ids[0])}.`);
      sleep('heiler');
      break;
    }

    case 'wolves': {
      if (ids.length !== 1) return state;
      s.nightData.wolfTarget = ids[0];
      s.log.push(`Werwölfe wählen ${nameOf(s, ids[0])}.`);
      sleep('werwolf');
      break;
    }

    case 'urwolf': {
      if (option === 'infect') {
        const t = player(s, s.nightData.wolfTarget)!;
        t.infected = true;
        s.urwolfUsed = true;
        s.nightData.infected = t.id;
        s.log.push(`Urwolf infiziert ${t.name}.`);
      }
      // sleepText der Werwölfe bleibt stehen
      break;
    }

    case 'whitewolf': {
      if (ids.length > 1) return state;
      s.nightData.whiteTarget = ids[0] ?? null;
      if (ids[0]) s.log.push(`Weißer Werwolf tötet ${nameOf(s, ids[0])}.`);
      sleep('weisserwolf');
      break;
    }

    case 'witch_heal': {
      if (option === 'heal' && s.potions.heal && wolfVictim(s)) {
        s.potions.heal = false;
        s.nightData.healed = true;
        s.log.push(`Hexe rettet ${nameOf(s, wolfVictim(s))}.`);
      }
      if (!s.potions.poison) sleep('hexe');
      break;
    }

    case 'witch_poison': {
      if (ids.length > 1) return state;
      if (ids[0] && s.potions.poison) {
        s.potions.poison = false;
        s.nightData.poisoned = ids[0];
        s.log.push(`Hexe vergiftet ${nameOf(s, ids[0])}.`);
      }
      sleep('hexe');
      break;
    }

    case 'generic':
      if (step.role) sleep(step.role);
      break;

    case 'night_start':
    case 'bear':
      break;

    case 'dawn':
    case 'announce':
      finishStep(s, step.followups ?? []);
      return s;

    case 'captain_election': {
      if (ids.length !== 1) return state;
      s.captain = ids[0];
      s.log.push(`${nameOf(s, ids[0])} wird Hauptmann.`);
      break;
    }

    case 'successor': {
      if (ids.length !== 1) return state;
      s.captain = ids[0];
      s.log.push(`${nameOf(s, ids[0])} ist neuer Hauptmann.`);
      break;
    }

    case 'hunter': {
      if (ids.length !== 1) return state;
      const deaths: Death[] = [];
      const follow = kill(s, ids[0], 'hunter', deaths);
      const text = [`Der Jäger ${nameOf(s, step.pid)} schießt.`, ...deaths.map((d) => deathSentence(s, d))].join('\n');
      s.phaseDone += 1;
      s.queue.unshift(announce(s, text, deaths, follow));
      advance(s);
      return s;
    }

    case 'vote': {
      if (ids.length > 1) return state;
      const target = player(s, ids[0]);
      s.phaseDone += 1;
      if (!target) {
        s.log.push('Das Dorf verurteilt niemanden.');
        s.queue.unshift(announce(s, 'Heute wird niemand hingerichtet.', [], []));
      } else if (target.role === 'dorfdepp' && target.canVote && hasPower(s, target)) {
        s.idiotRevealed = true;
        target.canVote = false;
        s.log.push(`${target.name} ist der Dorfdepp und wird verschont.`);
        s.queue.unshift(
          announce(
            s,
            `${target.name} deckt die Karte auf: ${roleLabel('dorfdepp')}! Das Dorf verschont den Dorfdepp. Ab jetzt darf ${target.name} nicht mehr abstimmen.`,
            [],
            [],
          ),
        );
      } else {
        const deaths: Death[] = [];
        const follow = kill(s, target.id, 'vote', deaths);
        const text = deaths.map((d) => deathSentence(s, d)).join('\n');
        s.queue.unshift(announce(s, text, deaths, follow));
      }
      advance(s);
      return s;
    }
  }
  finishStep(s);
  return s;
}

// ---------------------------------------------------------------- Anzeige

function stepTitleEmoji(s: GameState, step: Step): { title: string; emoji: string } {
  const r = (id: RoleId) => ({ title: ROLES[id].name, emoji: ROLES[id].emoji });
  switch (step.kind) {
    case 'night_start':
      return { title: `Nacht ${s.night}`, emoji: '🌙' };
    case 'thief':
      return r('dieb');
    case 'cupid':
      return r('amor');
    case 'lovers':
      return { title: 'Die Verliebten', emoji: '💞' };
    case 'wildchild':
      return r('wildeskind');
    case 'seer':
    case 'seer_result':
      return r('seherin');
    case 'fox':
    case 'fox_result':
      return r('fuchs');
    case 'guard':
      return r('heiler');
    case 'wolves':
      return { title: 'Werwölfe', emoji: '🐺' };
    case 'urwolf':
      return r('urwolf');
    case 'whitewolf':
      return r('weisserwolf');
    case 'witch_heal':
    case 'witch_poison':
      return r('hexe');
    case 'generic':
      return r(step.role!);
    case 'dawn':
      return { title: `Tag ${s.day}`, emoji: '☀️' };
    case 'bear':
      return r('baerenfuehrer');
    case 'captain_election':
      return { title: 'Hauptmann-Wahl', emoji: '🎖️' };
    case 'vote':
      return { title: 'Abstimmung', emoji: '✋' };
    case 'announce':
      return { title: 'Verkündung', emoji: '📣' };
    case 'hunter':
      return r('jaeger');
    case 'successor':
      return { title: 'Neuer Hauptmann', emoji: '🎖️' };
    case 'game_over':
      return { title: 'Spielende', emoji: '🏁' };
  }
}

function stepIcon(s: GameState, step: Step): string | undefined {
  switch (step.kind) {
    case 'night_start':
      return 'nacht';
    case 'dawn':
      return 'tag';
    case 'thief':
      return 'dieb';
    case 'cupid':
      return 'amor';
    case 'lovers':
      return 'liebespaar';
    case 'wildchild':
      return 'wildeskind';
    case 'seer':
    case 'seer_result':
      return 'seherin';
    case 'fox':
    case 'fox_result':
      return 'fuchs';
    case 'guard':
      return 'heiler';
    case 'wolves':
      return 'werwolf';
    case 'urwolf':
      return 'urwolf';
    case 'whitewolf':
      return 'weisserwolf';
    case 'witch_heal':
    case 'witch_poison':
      return 'hexe';
    case 'generic':
      return step.role;
    case 'bear':
      return 'baerenfuehrer';
    case 'captain_election':
    case 'successor':
      return 'hauptmann';
    case 'vote':
      return 'hand';
    case 'hunter':
      return 'jaeger';
    case 'announce':
      return step.deaths?.length ? 'grab' : 'verkuendung';
    case 'game_over':
      return s.winner === 'werwolf' ? 'wolfmond' : s.winner === 'niemand' ? 'grab' : 'pokal';
  }
}

const NEXT: PromptInput = { type: 'next', label: 'Weiter' };

export function getPrompt(s: GameState): Prompt {
  const step = s.current;
  const { title, emoji } = stepTitleEmoji(s, step);
  const alive = alivePlayers(s);
  const aliveIds = alive.map((p) => p.id);
  const names = (ids: string[]) => joinNames(ids.map((id) => nameOf(s, id)));
  const holder = (role: RoleId) => aliveWithRole(s, role);
  const wake = (role: RoleId) => ROLES[role].night?.wake ?? '';

  let read = '';
  let hint: string | undefined;
  let big: Prompt['big'];
  let input: PromptInput = NEXT;

  switch (step.kind) {
    case 'night_start':
      read = 'Es wird Nacht im Dorf. Alle schließen die Augen.';
      hint = s.night === 1 ? 'Warte, bis wirklich alle die Augen geschlossen haben.' : undefined;
      break;

    case 'thief': {
      read = wake('dieb');
      const bothWolves = s.extraCards.every((r) => ROLES[r].team === 'werwolf');
      hint = `Dieb: ${holder('dieb')?.name}. Zeige ihm die beiden Karten.${bothWolves ? ' Beide sind Werwölfe – er muss einen nehmen.' : ''}`;
      input = {
        type: 'options',
        options: [
          ...s.extraCards.map((r, i) => ({ id: `card${i}`, label: `Nimmt ${ROLES[r].name}`, emoji: ROLES[r].emoji, icon: r })),
          ...(bothWolves ? [] : [{ id: 'keep', label: 'Tauscht nicht (wird Dorfbewohner)', emoji: '🙅', icon: 'karten-schloss' }]),
        ],
      };
      break;
    }

    case 'cupid':
      read = wake('amor');
      hint = `Amor: ${holder('amor')?.name}. Tippe die beiden Verliebten an.`;
      input = {
        type: 'players',
        min: 2,
        max: 2,
        candidates: aliveIds,
        confirm: (ids) => `${names(ids)} wurden als Liebespaar bestimmt.`,
      };
      break;

    case 'lovers':
      read = s.settings.loversShowCards
        ? 'Ich berühre jetzt die beiden Verliebten an der Schulter. Verliebte, öffnet eure Augen, erkennt euch und zeigt euch gegenseitig eure Karten. … Verliebte, schließt eure Augen.'
        : 'Ich berühre jetzt die beiden Verliebten an der Schulter. Verliebte, öffnet eure Augen und erkennt euch – eure Karten behaltet ihr für euch. … Verliebte, schließt eure Augen.';
      hint = `Berühre ${names(s.lovers ?? [])}.`;
      break;

    case 'wildchild': {
      const kids = alive.filter((p) => p.role === 'wildeskind');
      read = wake('wildeskind');
      hint = `Wildes Kind: ${groupNames(kids)}`;
      input = {
        type: 'players',
        min: 1,
        max: 1,
        candidates: aliveIds.filter((id) => !kids.some((k) => k.id === id)),
        confirm: (ids) => `${names(ids)} ist das Vorbild des wilden Kindes.`,
      };
      break;
    }

    case 'seer': {
      const seers = powered(s, 'seherin');
      read = wake('seherin');
      hint = `Seherin: ${groupNames(seers)}`;
      input = {
        type: 'players',
        min: 1,
        max: 1,
        candidates: aliveIds.filter((id) => !seers.some((x) => x.id === id)),
        confirm: (ids) => `Die Seherin sieht sich die Karte von ${names(ids)} an.`,
      };
      break;
    }
    case 'seer_result': {
      const t = player(s, step.pid)!;
      big = { emoji: ROLES[t.role].emoji, label: `${t.name}: ${ROLES[t.role].name}`, icon: t.role };
      hint = `Zeige der Seherin die Rolle von ${t.name}.${t.infected ? ' Achtung: infiziert – zählt als Werwolf.' : ''}${t.role === 'wildeskind' && s.wildChildTurned ? ' Das wilde Kind ist inzwischen ein Werwolf.' : ''}`;
      read = '';
      break;
    }

    case 'fox': {
      read = wake('fuchs');
      const foxNeed = Math.min(3, aliveIds.length);
      hint = `Fuchs: ${groupNames(powered(s, 'fuchs'))}. Er zeigt auf ${foxNeed} Spieler.`;
      input = {
        type: 'players',
        min: foxNeed,
        max: foxNeed,
        candidates: aliveIds,
        confirm: (ids) => `Der Fuchs schnüffelt bei ${names(ids)}.`,
      };
      break;
    }
    case 'fox_result':
      big = step.result
        ? { emoji: '👍', label: 'Ja – ein Werwolf ist dabei', icon: 'fuchs-ja' }
        : { emoji: '👎', label: 'Kein Werwolf dabei', icon: 'fuchs-nein' };
      hint = step.result
        ? 'Nicke dem Fuchs zu.'
        : 'Schüttle den Kopf. Der Fuchs verliert seine Gabe für den Rest des Spiels.';
      break;

    case 'guard': {
      read = wake('heiler');
      hint = `Heiler: ${groupNames(powered(s, 'heiler'))}.${s.guardLast ? ` Letzte Nacht geschützt: ${nameOf(s, s.guardLast)} (nicht erneut erlaubt).` : ''}`;
      input = {
        type: 'players',
        min: 1,
        max: 1,
        candidates: aliveIds.filter((id) => id !== s.guardLast),
        confirm: (ids) => `${names(ids)} wird diese Nacht beschützt.`,
      };
      break;
    }

    case 'wolves': {
      const wolves = alive.filter((p) => isWerewolf(s, p));
      read = wake('werwolf');
      const girls = powered(s, 'maedchen');
      hint = [
        `Werwölfe: ${wolves
          .map((p) => `${p.name}${p.infected ? ' (infiziert)' : p.role === 'wildeskind' ? ' (wildes Kind)' : p.role !== 'werwolf' ? ` (${ROLES[p.role].name})` : ''}`)
          .join(', ')}`,
        girls.length === 1
          ? `Das kleine Mädchen (${girls[0].name}) darf blinzeln.`
          : girls.length > 1
            ? `Die kleinen Mädchen (${joinNames(girls.map((g) => g.name))}) dürfen blinzeln.`
            : '',
      ]
        .filter(Boolean)
        .join('\n');
      input = {
        type: 'players',
        min: 1,
        max: 1,
        candidates: aliveIds,
        confirm: (ids) => `Die Werwölfe haben ${names(ids)} als Opfer gewählt.`,
      };
      break;
    }

    case 'urwolf': {
      read = wake('urwolf');
      hint = `Urwolf: ${groupNames(alive.filter((p) => p.role === 'urwolf'))}. Opfer: ${nameOf(s, s.nightData.wolfTarget)}. Wird infiziert, stirbt das Opfer nicht und ist ab sofort Werwolf. Berühre es später heimlich, damit es Bescheid weiß.`;
      input = {
        type: 'options',
        options: [
          { id: 'infect', label: `${nameOf(s, s.nightData.wolfTarget)} infizieren`, emoji: '🧪', icon: 'infizieren' },
          { id: 'no', label: 'Nicht infizieren', emoji: '✋', icon: 'hand', primary: true },
        ],
      };
      break;
    }

    case 'whitewolf': {
      const p = holder('weisserwolf')!;
      read = wake('weisserwolf');
      hint = `Weißer Werwolf: ${p.name}`;
      input = {
        type: 'players',
        min: 1,
        max: 1,
        candidates: aliveIds.filter((id) => id !== p.id && isWerewolf(s, player(s, id)!)),
        noneLabel: 'Niemand',
        confirm: (ids) => (ids.length ? `Der Weiße Werwolf tötet ${names(ids)}.` : 'Der Weiße Werwolf tötet niemanden.'),
      };
      break;
    }

    case 'witch_heal': {
      const witches = powered(s, 'hexe');
      const isWitch = (id: string | null) => witches.some((w) => w.id === id);
      const victim = wolfVictim(s);
      const lines = [wake('hexe')];
      if (victim) lines.push('Ich zeige dir das Opfer dieser Nacht.');
      else lines.push('In dieser Nacht gibt es kein Opfer.');
      const canHeal =
        s.potions.heal && !!victim && (s.settings.witchSelfHeal || !isWitch(victim));
      if (s.potions.heal && victim) lines.push('Willst du deinen Heiltrank benutzen?');
      read = lines.join(' ');
      hint = [
        victim ? `Hexe: ${groupNames(witches)}. Zeige auf ${nameOf(s, victim)}.` : `Hexe: ${groupNames(witches)}`,
        !s.potions.heal ? 'Heiltrank ist schon verbraucht.' : '',
        s.potions.heal && isWitch(victim) && !s.settings.witchSelfHeal
          ? 'Die Hexe darf sich laut Hausregel nicht selbst retten.'
          : '',
      ]
        .filter(Boolean)
        .join('\n');
      big = victim ? { emoji: '🎯', label: `Opfer: ${nameOf(s, victim)}`, icon: 'ziel' } : undefined;
      input = canHeal
        ? {
            type: 'options',
            options: [
              { id: 'heal', label: 'Heiltrank benutzen', emoji: '🧪', icon: 'heiltrank' },
              { id: 'no', label: 'Nicht heilen', emoji: '✋', icon: 'hand', primary: true },
            ],
          }
        : NEXT;
      break;
    }

    case 'witch_poison': {
      read = s.potions.poison
        ? 'Willst du deinen Gifttrank benutzen? Dann zeige auf einen Spieler.'
        : '';
      hint = s.potions.poison ? `Hexe: ${groupNames(powered(s, 'hexe'))}` : 'Gifttrank ist schon verbraucht.';
      input = s.potions.poison
        ? {
            type: 'players',
            min: 1,
            max: 1,
            candidates: aliveIds,
            noneLabel: 'Kein Gift',
            confirm: (ids) => (ids.length ? `${names(ids)} wird vergiftet.` : 'Die Hexe benutzt keinen Gifttrank.'),
          }
        : NEXT;
      break;
    }

    case 'generic':
      read = wake(step.role!);
      hint = `${ROLES[step.role!].name}: ${groupNames(alive.filter((p) => p.role === step.role))}`;
      break;

    case 'dawn':
    case 'announce':
    case 'bear':
      read = step.text ?? '';
      hint = step.hint || undefined;
      break;

    case 'captain_election':
      read = 'Das Dorf wählt nun einen Hauptmann. Seine Stimme zählt bei Abstimmungen doppelt. Stimmt per Handzeichen ab.';
      input = {
        type: 'players',
        min: 1,
        max: 1,
        candidates: aliveIds,
        confirm: (ids) => `${names(ids)} ist jetzt Hauptmann.`,
      };
      break;

    case 'vote': {
      read = 'Das Dorf berät sich. Wer ist verdächtig? Stimmt per Handzeichen ab, wer heute hingerichtet wird.';
      const noVote = alive.filter((p) => !p.canVote).map((p) => p.name);
      hint = [
        s.captain && player(s, s.captain)?.alive ? `Hauptmann ${nameOf(s, s.captain)}: Stimme zählt doppelt.` : '',
        noVote.length ? `Nicht stimmberechtigt: ${noVote.join(', ')}` : '',
      ]
        .filter(Boolean)
        .join('\n') || undefined;
      input = {
        type: 'players',
        min: 1,
        max: 1,
        candidates: aliveIds,
        noneLabel: 'Niemand',
        confirm: (ids) => (ids.length ? `${names(ids)} wurde vom Dorf verurteilt.` : 'Heute wird niemand verurteilt.'),
      };
      break;
    }

    case 'hunter': {
      const h = player(s, step.pid)!;
      read = `${h.name} war der Jäger und nimmt jemanden mit in den Tod. ${h.name}, zeige auf den Spieler, den du mitnimmst.`;
      input = {
        type: 'players',
        min: 1,
        max: 1,
        candidates: aliveIds,
        confirm: (ids) => `Der Jäger erschießt ${names(ids)}.`,
      };
      break;
    }

    case 'successor': {
      const c = player(s, step.pid)!;
      read = c.removed
        ? `${c.name} hat das Spiel verlassen. Das Dorf braucht einen neuen Hauptmann.`
        : `${c.name} war Hauptmann und bestimmt jetzt einen Nachfolger.`;
      hint = c.removed ? 'Wähle den neuen Hauptmann aus.' : undefined;
      input = {
        type: 'players',
        min: 1,
        max: 1,
        candidates: aliveIds.filter((id) => id !== c.id),
        confirm: (ids) => `${names(ids)} ist neuer Hauptmann.`,
      };
      break;
    }

    case 'game_over':
      read = s.winner ? WINNER_LABEL[s.winner] : '';
      break;
  }

  if (s.sleepText && step.kind !== 'urwolf') {
    read = read ? `${s.sleepText}\n\n${read}` : s.sleepText;
  }

  const total = s.phaseDone + s.queue.length + 1;
  return {
    kind: step.kind,
    phaseLabel: s.phase === 'night' ? `Nacht ${s.night}` : s.phase === 'day' ? `Tag ${s.day}` : 'Spielende',
    title,
    emoji,
    icon: stepIcon(s, step),
    read,
    hint,
    big,
    input,
    progress: s.phase === 'over' ? 1 : Math.min(1, s.phaseDone / total),
  };
}

// ---------------------------------------------------------------- Admin

function revalidateCurrent(s: GameState) {
  if (s.phase === 'over') return;
  const cur = s.current;
  if (cur.kind === 'hunter' || cur.kind === 'successor') {
    const p = player(s, cur.pid);
    if (!p || (cur.kind === 'hunter' && p.removed) || !isApplicable(s, cur)) advance(s);
    return;
  }
  const passive: StepKind[] = ['seer_result', 'fox_result', 'dawn', 'announce', 'night_start', 'game_over'];
  if (passive.includes(cur.kind)) return;
  if (!isApplicable(s, cur)) advance(s);
}

/** Spieler verlässt die Runde: weg OHNE Rolleneffekte. */
export function removePlayer(state: GameState, id: string): GameState {
  const s = clone(state);
  const p = player(s, id);
  if (!p || p.removed) return state;
  const wasAlive = p.alive;
  p.removed = true;
  p.alive = false;
  s.log.push(`${p.name} hat die Runde verlassen.`);
  if (s.lovers?.includes(id)) s.lovers = null;
  const n = s.nightData;
  if (n.wolfTarget === id) n.wolfTarget = null;
  if (n.protected === id) n.protected = null;
  if (n.infected === id) n.infected = null;
  if (n.poisoned === id) n.poisoned = null;
  if (n.whiteTarget === id) n.whiteTarget = null;
  if (s.guardLast === id) s.guardLast = null;
  if (s.tetanus?.id === id) s.tetanus = null;
  // offene Folgeschritte dieses Spielers verwerfen
  s.queue = s.queue.filter((st) => !(st.kind === 'hunter' && st.pid === id));
  if (s.phase === 'over') return s;

  const w = checkWinner(s);
  if (w) {
    endGame(s, w);
    return s;
  }
  if (s.captain === id) {
    s.captain = null;
    if (wasAlive) {
      s.queue.unshift(s.current);
      s.current = { kind: 'successor', pid: id };
      return s;
    }
  }
  if (s.current.kind === 'hunter' && s.current.pid === id) {
    advance(s);
    return s;
  }
  revalidateCurrent(s);
  return s;
}

/** Spieler manuell töten (mit Rolleneffekten: Liebespaar, Jäger, Hauptmann). */
export function killPlayer(state: GameState, id: string): GameState {
  const s = clone(state);
  const p = player(s, id);
  if (!p || !p.alive || s.phase === 'over') return state;
  const deaths: Death[] = [];
  const follow = kill(s, id, 'admin', deaths);
  if (follow.length || deaths.length > 1) {
    s.queue.unshift(announce(s, deaths.map((d) => deathSentence(s, d)).join('\n'), deaths, follow), s.current);
    advance(s);
    return s;
  }
  const w = checkWinner(s);
  if (w) {
    endGame(s, w);
    return s;
  }
  revalidateCurrent(s);
  return s;
}

export function revivePlayer(state: GameState, id: string): GameState {
  const s = clone(state);
  const p = player(s, id);
  if (!p || p.alive || p.removed) return state;
  p.alive = true;
  p.deathCause = undefined;
  s.log.push(`${p.name} wurde vom Erzähler wiederbelebt.`);
  if (s.phase === 'over') {
    const w = checkWinner(s);
    if (w) {
      s.winner = w;
      return s;
    }
    s.winner = null;
    s.nightData = emptyNight();
    if (s.night > s.day) startDay(s);
    else startNight(s);
  }
  return s;
}

export function changeRole(state: GameState, id: string, role: RoleId): GameState {
  const s = clone(state);
  const p = player(s, id);
  if (!p) return state;
  s.log.push(`Rolle von ${p.name}: ${ROLES[p.role].name} → ${ROLES[role].name}`);
  p.role = role;
  if (s.phase !== 'over') {
    const w = checkWinner(s);
    if (w) endGame(s, w);
  }
  return s;
}

/** Aktuellen Schritt überspringen, ohne Wirkung */
export function skipStep(state: GameState): GameState {
  const s = clone(state);
  if (s.phase === 'over') return state;
  s.sleepText = '';
  if (s.current.kind === 'dawn' || s.current.kind === 'announce') {
    s.queue.unshift(...(s.current.followups ?? []));
  }
  finishStep(s);
  return s;
}

/** Phase manuell wechseln */
export function setPhase(state: GameState, phase: 'night' | 'day'): GameState {
  const s = clone(state);
  s.winner = null;
  s.sleepText = '';
  if (phase === 'night') startNight(s);
  else {
    // Nacht-Daten nur auswerten, wenn wir gerade in einer Nacht sind
    if (s.phase !== 'night') s.nightData = emptyNight();
    startDay(s);
  }
  return s;
}

// ---------------------------------------------------------------- Undo

export interface GameStore {
  state: GameState;
  past: GameState[];
}

export const MAX_UNDO = 150;

export function createStore(state: GameState): GameStore {
  return { state, past: [] };
}

export function apply(store: GameStore, fn: (s: GameState) => GameState): GameStore {
  const next = fn(store.state);
  if (next === store.state) return store;
  return { state: next, past: [...store.past, store.state].slice(-MAX_UNDO) };
}

export function undo(store: GameStore): GameStore {
  if (!store.past.length) return store;
  return { state: store.past[store.past.length - 1], past: store.past.slice(0, -1) };
}
