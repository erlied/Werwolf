import { useState } from 'react';
import {
  CAUSE_LABEL,
  changeRole,
  isWerewolf,
  killPlayer,
  nameOf,
  removePlayer,
  revivePlayer,
  setPhase,
  skipStep,
  type GameState,
  type GameStore,
  type Player,
} from '../game/engine';
import { ROLE_LIST, ROLES, type RoleId } from '../game/roles';
import { Dialog, Sheet } from './Sheet';
import { Icon } from './Icon';
import { Presence } from './Presence';

type Pending =
  | { kind: 'remove'; p: Player }
  | { kind: 'kill'; p: Player }
  | { kind: 'phase'; to: 'night' | 'day' }
  | { kind: 'abort' }
  | null;

export function AdminPanel({
  store,
  update,
  undo,
  onClose,
  onAbortRound,
}: {
  store: GameStore;
  update: (fn: (s: GameState) => GameState) => void;
  undo: () => void;
  onClose: () => void;
  onAbortRound: () => void;
}) {
  const s = store.state;
  const [pending, setPending] = useState<Pending>(null);
  const [showLog, setShowLog] = useState(false);
  const over = s.phase === 'over';
  const otherPhase = s.phase === 'night' ? 'day' : 'night';

  const status = [
    s.players.some((p) => p.role === 'hexe')
      ? `🧪 Hexe: Heiltrank ${s.potions.heal ? 'da' : 'weg'}, Gifttrank ${s.potions.poison ? 'da' : 'weg'}`
      : '',
    s.lovers ? `❤️ Liebespaar: ${nameOf(s, s.lovers[0])} & ${nameOf(s, s.lovers[1])}` : '',
    s.captain ? `🎖️ Hauptmann: ${nameOf(s, s.captain)}` : '',
    s.players.some((p) => p.role === 'urwolf') ? `🐺 Urwolf: Infektion ${s.urwolfUsed ? 'benutzt' : 'noch frei'}` : '',
    s.players.some((p) => p.role === 'fuchs') ? `🦊 Fuchs: ${s.foxActive ? 'hat seine Gabe' : 'Gabe verloren'}` : '',
    s.wildChildModel ? `🧒 Vorbild: ${nameOf(s, s.wildChildModel)}${s.wildChildTurned ? ' (tot – Kind ist Werwolf)' : ''}` : '',
    s.powersLost ? '👵 Die Alte ist tot: Dorf-Fähigkeiten weg' : '',
    s.tetanus ? `⚔️ ${nameOf(s, s.tetanus.id)} stirbt am rostigen Schwert` : '',
  ].filter(Boolean);

  const act = (fn: (st: GameState) => GameState) => {
    update(fn);
    setPending(null);
  };

  return (
    <Sheet title="Erzähler-Menü" onClose={onClose} full>
      <h3 className="section-title" style={{ marginTop: 8 }}>
        Spielsteuerung
      </h3>
      <div className="admin-actions">
        <button className="btn btn--ghost" onClick={undo} disabled={store.past.length === 0}>
          ↩︎ Schritt zurück
        </button>
        <button className="btn btn--ghost" onClick={() => update(skipStep)} disabled={over}>
          ⏭ Überspringen
        </button>
        <button className="btn btn--ghost" onClick={() => setPending({ kind: 'phase', to: otherPhase })}>
          {otherPhase === 'night' ? '🌙 Zur Nacht' : '☀️ Zum Tag'}
        </button>
        <button className="btn btn--ghost" onClick={() => setPending({ kind: 'abort' })}>
          ✖︎ Runde beenden
        </button>
      </div>

      {status.length > 0 && (
        <>
          <h3 className="section-title">Status</h3>
          <div className="log" style={{ fontSize: 15 }}>
            {status.join('\n')}
          </div>
        </>
      )}

      <h3 className="section-title">Alle Rollen auf einen Blick</h3>
      <div className="overview">
        {s.players.map((p) => (
          <div
            key={p.id}
            className={`overview__item${!p.alive ? ' overview__item--dead' : ''}`}
            title={ROLES[p.role].name}
          >
            {p.removed ? <Icon name="tuer" emoji="🚪" size={30} /> : <Icon name={p.role} emoji={ROLES[p.role].emoji} size={30} />}
            <span>
              {p.name}
              <span className="sr-only">: {ROLES[p.role].name}</span>
            </span>
          </div>
        ))}
      </div>

      <h3 className="section-title">Spieler bearbeiten</h3>
      {s.players.map((p) => {
        const r = ROLES[p.role];
        const state = p.removed
          ? 'hat die Runde verlassen'
          : p.alive
            ? 'lebt'
            : `tot – ${p.deathCause ? CAUSE_LABEL[p.deathCause] : ''}`;
        return (
          <div
            key={p.id}
            className={`admin-player${p.removed ? ' admin-player--removed' : !p.alive ? ' admin-player--dead' : ''}`}
          >
            <div className="admin-player__top">
              <Icon className="avatar" name={p.alive ? p.role : 'grab'} emoji={p.alive ? r.emoji : '💀'} size={44} />
              <div className="admin-player__name">
                {p.name}{' '}
                <span className="badges">
                  {s.captain === p.id && <span aria-label="Hauptmann">🎖️</span>}
                  {s.lovers?.includes(p.id) && <span aria-label="verliebt">❤️</span>}
                  {p.infected && <span aria-label="infiziert">🧪</span>}
                  {!p.canVote && <span aria-label="darf nicht abstimmen">🚫</span>}
                </span>
                <div className="admin-player__meta">
                  {r.emoji} {r.name}
                  {p.startRole !== p.role ? ` (vorher ${ROLES[p.startRole].name})` : ''}
                  {isWerewolf(s, p) && r.team !== 'werwolf' && p.role !== 'weisserwolf' ? ' · zählt als Werwolf' : ''}
                  {' · '}
                  {state}
                </div>
              </div>
            </div>
            {!p.removed && (
              <div className="admin-player__btns">
                <select
                  className="role-select"
                  aria-label={`Rolle von ${p.name} ändern`}
                  value={p.role}
                  onChange={(e) => update((st) => changeRole(st, p.id, e.target.value as RoleId))}
                >
                  {ROLE_LIST.map((x) => (
                    <option key={x.id} value={x.id}>
                      {x.emoji} {x.name}
                    </option>
                  ))}
                </select>
                {p.alive ? (
                  <button className="btn btn--ghost" onClick={() => setPending({ kind: 'kill', p })} disabled={over}>
                    <Icon className="btn-icon" name="grab" emoji="💀" size={26} /> Töten
                  </button>
                ) : (
                  <button className="btn btn--ghost" onClick={() => update((st) => revivePlayer(st, p.id))}>
                    <Icon className="btn-icon" name="wiederbeleben" emoji="✨" size={26} /> Wiederbeleben
                  </button>
                )}
                <button className="btn btn--ghost" onClick={() => setPending({ kind: 'remove', p })}>
                  <Icon className="btn-icon" name="tuer" emoji="🚪" size={26} /> Entfernen
                </button>
              </div>
            )}
          </div>
        );
      })}

      <h3 className="section-title">Verlauf</h3>
      <button className="btn btn--ghost btn--small btn--block" onClick={() => setShowLog(!showLog)}>
        {showLog ? 'Verlauf ausblenden' : 'Verlauf anzeigen'}
      </button>
      {showLog && (
        <div className="log" style={{ marginTop: 8 }}>
          {s.log.join('\n')}
        </div>
      )}

      <Presence>
        {pending?.kind === 'remove' && (
          <Dialog
            title={`${pending.p.name} aus der Runde entfernen?`}
            text="Für alle, die nach Hause müssen: Die Person ist einfach weg – ohne Rolleneffekte und ohne Verkündung. In der gespeicherten Spielerliste bleibt der Name stehen."
            confirmLabel="Entfernen"
            danger
            onConfirm={() => act((st) => removePlayer(st, pending.p.id))}
            onCancel={() => setPending(null)}
          />
        )}
      </Presence>
      <Presence>
        {pending?.kind === 'kill' && (
          <Dialog
            title={`${pending.p.name} töten?`}
            text="Mit allen Folgen: Liebespartner stirbt mit, Jäger schießt, Hauptmann bestimmt Nachfolger."
            confirmLabel="Töten"
            danger
            onConfirm={() => act((st) => killPlayer(st, pending.p.id))}
            onCancel={() => setPending(null)}
          />
        )}
      </Presence>
      <Presence>
        {pending?.kind === 'phase' && (
          <Dialog
            title={pending.to === 'night' ? 'Zur Nacht wechseln?' : 'Zum Tag wechseln?'}
            text={
              pending.to === 'night'
                ? 'Der Rest des Tages wird übersprungen und eine neue Nacht beginnt.'
                : 'Der Rest der Nacht wird übersprungen. Bisherige Nacht-Aktionen werden ausgewertet.'
            }
            confirmLabel="Wechseln"
            onConfirm={() => {
              act((st) => setPhase(st, pending.to));
              onClose();
            }}
            onCancel={() => setPending(null)}
          />
        )}
      </Presence>
      <Presence>
        {pending?.kind === 'abort' && (
          <Dialog
            title="Runde beenden?"
            text="Der Spielstand wird gelöscht und kann nicht wiederhergestellt werden. Die Spielerliste bleibt erhalten."
            confirmLabel="Runde beenden"
            danger
            onConfirm={() => {
              setPending(null);
              onAbortRound();
            }}
            onCancel={() => setPending(null)}
          />
        )}
      </Presence>
    </Sheet>
  );
}
