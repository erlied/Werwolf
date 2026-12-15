import { useEffect, useRef, useState, type PointerEvent } from 'react';
import { Icon } from '../components/Icon';
import cardArt from '../assets/card-art.webp';
import { IconBack, IconUp } from '../components/Icons';
import { ROLES, TEAM_LABEL } from '../game/roles';
import type { GameState } from '../game/engine';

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
  const start = useRef<{ y: number; base: number; moved: boolean } | null>(null);
  const cardRef = useRef<HTMLDivElement>(null);

  useEffect(() => {
    setDrag(0);
    setLifted(false);
    setSeen(false);
  }, [index]);

  const maxLift = () => (cardRef.current?.offsetHeight ?? 400) * 0.78;

  const down = (e: PointerEvent<HTMLDivElement>) => {
    e.currentTarget.setPointerCapture(e.pointerId);
    start.current = { y: e.clientY, base: lifted ? -maxLift() : 0, moved: false };
    setDragging(true);
  };
  const move = (e: PointerEvent<HTMLDivElement>) => {
    if (!start.current) return;
    const dy = e.clientY - start.current.y;
    if (Math.abs(dy) > 6) start.current.moved = true;
    const y = Math.max(-maxLift(), Math.min(0, start.current.base + dy));
    setDrag(y);
    if (y < -maxLift() * 0.45) setSeen(true);
  };
  const up = () => {
    const s = start.current;
    start.current = null;
    setDragging(false);
    if (!s) return;
    if (!s.moved) {
      // Tippen hebt die Karte an bzw. legt sie wieder hin
      const next = !lifted;
      setLifted(next);
      setDrag(next ? -maxLift() : 0);
      if (next) setSeen(true);
      return;
    }
    // Loslassen: Karte fällt zurück
    setLifted(false);
    setDrag(0);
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
            Karte {index + 1} von {players.length}
          </div>
        </div>
        <span className="topbar__spacer" />
      </header>
      <p className="deal__hint" style={{ textAlign: 'center' }}>
        Gib das Handy an <b>{p.name}</b>. Zieh die Karte nach oben, um deine Rolle zu sehen. Achte darauf, dass niemand
        sonst sie sieht!
      </p>

      <div className="deal__stage" key={p.id}>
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
          onPointerCancel={up}
          onKeyDown={(e) => {
            if (e.key === 'Enter' || e.key === ' ') {
              e.preventDefault();
              const next = !lifted;
              setLifted(next);
              setDrag(next ? -maxLift() : 0);
              if (next) setSeen(true);
            }
          }}
          style={{
            transform: `translateY(${drag}px) rotate(${drag / 60}deg)`,
            transition: dragging ? 'none' : 'transform 0.45s cubic-bezier(0.175, 0.885, 0.32, 1.275)',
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

      <div className="deal__footer">
        <button className="btn btn--yellow btn--block" onClick={pass} disabled={!seen}>
          {index + 1 >= players.length ? 'Fertig' : 'Weitergeben'}
        </button>
      </div>
    </main>
  );
}
