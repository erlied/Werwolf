import { useEffect, useRef, type CSSProperties } from 'react';
import { finalTeam, WINNER_LABEL, type GameState, type Winner } from '../game/engine';
import { ROLES } from '../game/roles';
import { Icon } from '../components/Icon';
import { haptic } from '../native/recorder';

/** Zeilen blenden gestaffelt ein – zusammen höchstens 0,3 s Versatz, egal wie viele Spieler */
const ROW_STAGGER_MS = 40;
const ROW_STAGGER_MAX_MS = 300;

const WIN_EMOJI: Record<Winner, string> = {
  dorf: '🏡',
  werwolf: '🐺',
  liebespaar: '💞',
  weisserwolf: '🤍',
  niemand: '🪦',
};

const WIN_ICON: Record<Winner, string> = {
  dorf: 'dorf',
  werwolf: 'wolfmond',
  liebespaar: 'liebespaar',
  weisserwolf: 'weisserwolf',
  niemand: 'grab',
};

function isWinner(s: GameState, id: string): boolean {
  const p = s.players.find((x) => x.id === id)!;
  if (p.removed) return false;
  const team = finalTeam(s, p);
  switch (s.winner) {
    case 'dorf':
      return team === 'dorf';
    case 'werwolf':
      return team === 'werwolf';
    case 'liebespaar':
      return team === 'liebespaar';
    case 'weisserwolf':
      return p.role === 'weisserwolf';
    default:
      return false;
  }
}

export function EndScreen({
  state,
  onNewRound,
  onHome,
  onUndo,
}: {
  state: GameState;
  onNewRound: () => void;
  onHome: () => void;
  onUndo: () => void;
}) {
  const w = state.winner ?? 'niemand';
  const sorted = [...state.players].sort((a, b) => Number(isWinner(state, b.id)) - Number(isWinner(state, a.id)));
  const step = Math.min(ROW_STAGGER_MS, ROW_STAGGER_MAX_MS / Math.max(1, sorted.length - 1));
  // Spielende einmal spürbar machen (Ref schützt vor doppeltem Effekt im StrictMode)
  const buzzed = useRef(false);
  useEffect(() => {
    if (buzzed.current) return;
    buzzed.current = true;
    haptic('success');
  }, []);
  return (
    <main className={`screen ${w === 'werwolf' || w === 'weisserwolf' ? 'screen--night' : 'screen--day'}`}>
      <div className="scroll">
        <div className="end__head">
          <Icon className="end__icon" name={WIN_ICON[w]} emoji={WIN_EMOJI[w]} size={150} />
          <h1>{WINNER_LABEL[w]}</h1>
          <p className="hint-text" style={{ textAlign: 'center' }}>
            Nach {state.night} {state.night === 1 ? 'Nacht' : 'Nächten'} · Alle Rollen:
          </p>
        </div>
        <div className="group" style={{ background: 'rgba(0,0,0,0.2)' }}>
          {sorted.map((p, i) => {
            const r = ROLES[p.role];
            const win = isWinner(state, p.id);
            return (
              <div
                key={p.id}
                className={`end-row${win ? ' end-row--winner' : ''}`}
                style={{ '--row-delay': `${Math.round(i * step)}ms` } as CSSProperties}
              >
                <Icon className="avatar" name={p.role} emoji={r.emoji} size={44} />
                <div>
                  <div className="end-row__name">
                    {p.name} {state.lovers?.includes(p.id) && <span aria-label="verliebt">❤️</span>}
                    {state.captain === p.id && <span aria-label="Hauptmann">🎖️</span>}
                  </div>
                  <div className="end-row__role">
                    {r.name}
                    {p.startRole !== p.role ? ` (war ${ROLES[p.startRole].name})` : ''}
                    {p.infected ? ' · infiziert' : ''}
                  </div>
                </div>
                <div className="end-row__status">
                  {win ? '🏆 Sieger' : ''}
                  <div>{p.removed ? 'verlassen' : p.alive ? 'lebt' : 'tot'}</div>
                </div>
              </div>
            );
          })}
        </div>
        <button className="btn btn--ghost btn--small btn--block" style={{ marginTop: 16 }} onClick={onUndo}>
          ↩︎ Letzten Schritt zurücknehmen
        </button>
      </div>
      <div className="footer" style={{ display: 'flex', flexDirection: 'column', gap: 8 }}>
        <button className="btn btn--yellow btn--block" onClick={onNewRound}>
          Neue Runde
        </button>
        <button className="btn btn--ghost btn--block btn--small" onClick={onHome}>
          Zur Startseite
        </button>
      </div>
    </main>
  );
}
