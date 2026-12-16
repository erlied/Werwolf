import { useRef, useState } from 'react';
import { PresetSheet } from '../components/PresetSheet';
import { Icon } from '../components/Icon';
import cardArt from '../assets/card-art.webp';
import { Dialog } from '../components/Sheet';
import type { Roster } from '../storage';
import { isSecretPattern, validateSetup } from '../setup';
import { Presence } from '../components/Presence';

export function StartScreen({
  roster,
  setRoster,
  onPlayers,
  onSettings,
  onStart,
  resume,
  onResume,
  onDiscardResume,
}: {
  roster: Roster;
  setRoster: (r: Roster) => void;
  onPlayers: () => void;
  onSettings: () => void;
  onStart: () => void;
  resume: boolean;
  onResume: () => void;
  onDiscardResume: () => void;
}) {
  const [confirmDiscard, setConfirmDiscard] = useState(false);
  const [secret, setSecret] = useState(false);
  const taps = useRef<number[]>([]);
  const onArtTap = () => {
    const now = performance.now();
    taps.current = [...taps.current, now].slice(-6);
    if (isSecretPattern(taps.current)) {
      taps.current = [];
      setSecret(true);
    }
  };
  const v = validateSetup(roster);
  const active = roster.players.filter((p) => p.active).length;
  return (
    <main className="screen screen--petrol start">
      <div className="scroll" style={{ width: '100%' }}>
        <div className="start__art" onClick={onArtTap}>
          <img src={cardArt} alt="Wolf heult vor dem Vollmond im Wald" draggable={false} />
          {roster.preset.active && <span className="secret-dot" />}
        </div>
        <h1>Werwölfe</h1>
        <p className="start__sub">Erzähler-Hilfe für Düsterwald</p>

        {resume && (
          <div className="group resume">
            <div className="row">
              <Icon className="row__icon" name="play" emoji="⏯️" size={44} />
              <span className="row__label">Spiel fortsetzen?</span>
            </div>
            <div className="row" style={{ gap: 8 }}>
              <button className="btn btn--small btn--yellow" style={{ flex: 1 }} onClick={onResume}>
                Fortsetzen
              </button>
              <button className="btn btn--small btn--ghost" style={{ flex: 1 }} onClick={() => setConfirmDiscard(true)}>
                Verwerfen
              </button>
            </div>
          </div>
        )}

        <div className="group">
          <button className="row" onClick={onPlayers}>
            <Icon className="row__icon" name="dorf" emoji="👥" size={44} />
            <span className="row__label">Spieler ({active})</span>
            <span className="row__value">{v.cardCount} Rollen</span>
            <span className="chev" aria-hidden>
              ›
            </span>
          </button>
          <button className="row" onClick={onSettings}>
            <Icon className="row__icon" name="zahnrad" emoji="⚙️" size={44} />
            <span className="row__label">Erweitert</span>
            <span className="chev" aria-hidden>
              ›
            </span>
          </button>
        </div>
        {!v.ok && (
          <div className="warn" role="status">
            <span aria-hidden>⚠️</span>
            <span>{v.message}</span>
          </div>
        )}
      </div>
      <div className="footer">
        <button className="btn btn--yellow btn--block" onClick={onStart} disabled={!v.ok}>
          {resume ? 'Neues Spiel starten' : 'Spiel starten'}
        </button>
      </div>
      <Presence>
        {secret && <PresetSheet roster={roster} setRoster={setRoster} onClose={() => setSecret(false)} />}
      </Presence>
      <Presence>
        {confirmDiscard && (
          <Dialog
            title="Gespeichertes Spiel verwerfen?"
            text="Der Spielstand wird gelöscht und kann nicht wiederhergestellt werden. Die Spielerliste bleibt erhalten."
            confirmLabel="Verwerfen"
            danger
            onConfirm={() => {
              setConfirmDiscard(false);
              onDiscardResume();
            }}
            onCancel={() => setConfirmDiscard(false)}
          />
        )}
      </Presence>
    </main>
  );
}
