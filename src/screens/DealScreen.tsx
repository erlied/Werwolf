import { useEffect, useRef, useState, type CSSProperties, type PointerEvent } from 'react';
import { Icon } from '../components/Icon';
import cardArt from '../assets/card-art.webp';
import { IconBack, IconUp } from '../components/Icons';
import { ROLES, TEAM_LABEL } from '../game/roles';
import type { GameState } from '../game/engine';
import { haptic } from '../native/recorder';
import { RollNumber } from './SetupScreen';

/** Ab dieser Geschwindigkeit (px/ms) gilt ein Wisch als Schnippen */
const FLICK_SPEED = 0.5;
/** Hat der Finger länger geruht, zählt die Geschwindigkeit nicht mehr */
const FLICK_WINDOW = 100;

/** Vorderseite der vorigen Karte, die beim Weitergeben noch kurz hinausgleitet (nie die Rolle!) */
type Ghost = { n: number; name: string; y: number; dir: 'next' | 'prev' };

export function DealScreen({
  state,
  index,
  onIndex,
  onDone,
  onAbort,
}: {
  state: GameState;
  index: number;
  onIndex: (i: number) => void;
  onDone: () => void;
  onAbort: () => void;
}) {
  const players = state.players.filter((p) => !p.removed);
  const p = players[Math.min(index, players.length - 1)];
  const role = ROLES[p.startRole];
  const [drag, setDrag] = useState(0);
  const [dragging, setDragging] = useState(false);
  const [lifted, setLifted] = useState(false);
  const [seen, setSeen] = useState(false);
  const [shownIndex, setShownIndex] = useState(index);
  const [ghost, setGhost] = useState<Ghost | null>(null);
  const start = useRef<{ y: number; base: number; moved: boolean } | null>(null);
  const samples = useRef<{ y: number; t: number }[]>([]);
  const cardRef = useRef<HTMLDivElement>(null);

  // Kartenwechsel noch während des Renderns zurücksetzen: Die neue Karte liegt so
  // schon im allerersten Bild unten – die Rolle des nächsten Spielers blitzt nie auf.
  if (index !== shownIndex) {
    const prev = players[Math.min(shownIndex, players.length - 1)];
    setShownIndex(index);
    setGhost({ n: (ghost?.n ?? 0) + 1, name: prev?.name ?? '', y: drag, dir: index > shownIndex ? 'next' : 'prev' });
    setDrag(0);
    setDragging(false);
    setLifted(false);
    setSeen(false);
  }

  useEffect(() => {
    start.current = null;
  }, [index]);

  // Geisterkarte nach dem Hinausgleiten entfernen
  useEffect(() => {
    if (!ghost) return;
    const t = window.setTimeout(() => setGhost((g) => (g?.n === ghost.n ? null : g)), 320);
    return () => window.clearTimeout(t);
  }, [ghost]);

  const maxLift = () => (cardRef.current?.offsetHeight ?? 400) * 0.9;

  /** Karte anheben (bleibt oben) oder hinlegen */
  const setUp = (next: boolean) => {
    setLifted(next);
    setDrag(next ? -maxLift() : 0);
    if (next) {
      setSeen(true);
      haptic('light');
    }
  };

  const down = (e: PointerEvent<HTMLDivElement>) => {
    e.currentTarget.setPointerCapture(e.pointerId);
    start.current = { y: e.clientY, base: lifted ? -maxLift() : 0, moved: false };
    samples.current = [{ y: e.clientY, t: performance.now() }];
    setDragging(true);
  };
  const move = (e: PointerEvent<HTMLDivElement>) => {
    if (!start.current) return;
    const now = performance.now();
    samples.current.push({ y: e.clientY, t: now });
    // Nur die letzten Bewegungen merken
    while (samples.current.length > 2 && now - samples.current[0].t > FLICK_WINDOW) samples.current.shift();
    const dy = e.clientY - start.current.y;
    if (Math.abs(dy) > 6) start.current.moved = true;
    const y = Math.max(-maxLift(), Math.min(0, start.current.base + dy));
    setDrag(y);
    if (y < -maxLift() * 0.45) setSeen(true);
  };
  /** Geschwindigkeit beim Loslassen in px/ms (negativ = nach oben) */
  const velocity = () => {
    const s = samples.current;
    samples.current = [];
    if (s.length < 2) return 0;
    const last = s[s.length - 1];
    if (performance.now() - last.t > FLICK_WINDOW) return 0;
    const first = s.find((x) => last.t - x.t <= FLICK_WINDOW) ?? s[0];
    const dt = last.t - first.t;
    return dt > 0 ? (last.y - first.y) / dt : 0;
  };
  const up = () => {
    const s = start.current;
    start.current = null;
    setDragging(false);
    if (!s) return;
    const v = velocity();
    if (!s.moved) {
      // Tippen hebt die Karte an bzw. legt sie wieder hin
      setUp(!lifted);
      return;
    }
    // Schnell nach oben geschnippt: Karte bleibt oben
    if (v < -FLICK_SPEED) {
      setUp(true);
      return;
    }
    // Loslassen oder nach unten geschnippt: Karte fällt zurück
    setUp(false);
  };

  const pass = () => {
    if (index + 1 >= players.length) onDone();
    else onIndex(index + 1);
  };

  return (
    <main className="screen screen--green">
      <header className="topbar">
        <button
          className="icon-btn"
          style={{ background: 'rgba(16,53,28,0.1)' }}
          aria-label={index === 0 ? 'Abbrechen' : 'Vorherige Karte'}
          onClick={() => (index === 0 ? onAbort() : onIndex(index - 1))}
        >
          <IconBack />
        </button>
        <div className="deal__top" style={{ flex: 1 }}>
          <div className="deal__count">
            <span className="sr-only">
              Karte {index + 1} von {players.length}
            </span>
            <span aria-hidden>
              Karte <RollNumber value={index + 1} /> von {players.length}
            </span>
          </div>
        </div>
        <span className="topbar__spacer" />
      </header>
      <p className="deal__hint" style={{ textAlign: 'center' }}>
        Gib das Handy an <b>{p.name}</b>. Zieh die Karte nach oben, um deine Rolle zu sehen. Achte darauf, dass niemand
        sonst sie sieht!
      </p>

      <div className="deal__stage">
        {ghost && (
          <div
            key={ghost.n}
            className={`deal-ghost deal-ghost--${ghost.dir}`}
            aria-hidden
            style={{ '--y': `${ghost.y}px`, '--r': `${ghost.y / 60}deg` } as CSSProperties}
          >
            <img className="deal-card__art" src={cardArt} alt="" draggable={false} />
            <div className="deal-card__name">{ghost.name}</div>
          </div>
        )}
        <div className={`deal__slot${ghost ? ` deal__slot--${ghost.dir}` : ''}`} key={p.id}>
          <div className="role-under" aria-hidden={!seen && !lifted}>
            <Icon className="role-under__icon" name={role.id} emoji={role.emoji} size={120} />
            <div className="role-under__name">{role.name}</div>
            <div className="role-under__team">Team {TEAM_LABEL[role.team]}</div>
            <div className="role-under__desc">{role.short}</div>
          </div>
          <div
            ref={cardRef}
            className="deal-card"
            role="button"
            tabIndex={0}
            aria-label={`Karte von ${p.name}. Nach oben ziehen oder tippen, um die Rolle zu sehen.`}
            onPointerDown={down}
            onPointerMove={move}
            onPointerUp={up}
            onPointerCancel={() => {
              // Abgebrochene Gesten zählen nie als Schnippen
              samples.current = [];
              up();
            }}
            onKeyDown={(e) => {
              if (e.key === 'Enter' || e.key === ' ') {
                e.preventDefault();
                setUp(!lifted);
              }
            }}
            style={{
              transform: `translateY(${drag}px) rotate(${drag / 60}deg)`,
              transition: dragging ? 'none' : 'transform var(--dur-slow) var(--spring)',
            }}
          >
            <img className="deal-card__art" src={cardArt} alt="" draggable={false} />
            <div className="deal-card__name">{p.name}</div>
            <div className="deal-card__swipe" aria-hidden>
              <IconUp />
              nach oben ziehen
            </div>
          </div>
        </div>
      </div>

      <div className="deal__footer">
        <button className="btn btn--yellow btn--block" onClick={pass} disabled={!seen}>
          {index + 1 >= players.length ? 'Fertig' : 'Weitergeben'}
        </button>
      </div>
    </main>
  );
}
