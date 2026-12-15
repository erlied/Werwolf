import { useState } from 'react';
import { ROLES, type RoleId } from '../game/roles';
import type { Roster } from '../storage';
import { freeRolesFor, validPreset } from '../setup';
import { Sheet } from './Sheet';
import { Icon } from './Icon';
import { RecordingSection } from './RecordingSection';

/** Geheimes Menü: Rollen für einzelne Personen voreinstellen (nur nächste Runde) */
export function PresetSheet({
  roster,
  setRoster,
  onClose,
}: {
  roster: Roster;
  setRoster: (r: Roster) => void;
  onClose: () => void;
}) {
  const [picking, setPicking] = useState<string | null>(null);
  const preset = roster.preset;
  const valid = validPreset(roster);
  const players = roster.players.filter((p) => p.active);

  const setMode = (active: boolean) => setRoster({ ...roster, preset: { ...preset, active } });
  const assign = (pid: string, role: RoleId | null) => {
    const roles = { ...valid };
    if (role) roles[pid] = role;
    else delete roles[pid];
    setRoster({ ...roster, preset: { ...preset, roles } });
    setPicking(null);
  };

  const pickPlayer = players.find((p) => p.id === picking);

  return (
    <Sheet title={pickPlayer ? `Rolle für ${pickPlayer.name}` : 'Voreinstellung'} onClose={onClose} full>
      {!pickPlayer && (
        <>
          <div className="segmented" role="radiogroup" aria-label="Rollenverteilung">
            <button role="radio" aria-checked={!preset.active} className="segmented__item" onClick={() => setMode(false)}>
              <Icon className="seg-icon" name="wuerfel" emoji="🎲" size={26} /> Zufall
            </button>
            <button role="radio" aria-checked={preset.active} className="segmented__item" onClick={() => setMode(true)}>
              <Icon className="seg-icon" name="schluessel" emoji="📌" size={26} /> Voreingestellt
            </button>
          </div>
          <p className="hint-text">
            {preset.active
              ? 'Gilt nur für die nächste Runde. Danach steht es automatisch wieder auf Zufall.'
              : 'Aus: Alle Rollen werden zufällig verteilt. Deine Zuteilung bleibt gespeichert.'}
          </p>

          <h3 className="section-title">Personen ({players.length})</h3>
          <div className={`group${preset.active ? '' : ' group--muted'}`}>
            {players.length === 0 && <div className="row">Noch keine Spieler.</div>}
            {players.map((p) => {
              const r = valid[p.id];
              return (
                <button key={p.id} className="row" onClick={() => setPicking(p.id)}>
                  {r ? (
                    <Icon className="row__icon" name={r} emoji={ROLES[r].emoji} size={44} />
                  ) : (
                    <Icon className="row__icon" name="wuerfel" emoji="🎲" size={44} />
                  )}
                  <span className="row__label">{p.name}</span>
                  <span className="row__value">{r ? ROLES[r].name : 'Zufall'}</span>
                  <span className="chev" aria-hidden>
                    ›
                  </span>
                </button>
              );
            })}
          </div>
          <p className="hint-text">Wählbar sind nur Rollen, die in „Spieler &amp; Rollen“ aktiv und noch frei sind.</p>
          <RecordingSection />
        </>
      )}

      {pickPlayer && (
        <>
          <div className="role-pick">
            <button
              className={`role-pick__item${!valid[pickPlayer.id] ? ' role-pick__item--on' : ''}`}
              onClick={() => assign(pickPlayer.id, null)}
            >
              <Icon name="wuerfel" emoji="🎲" size={56} />
              Zufall
            </button>
            {freeRolesFor(roster, pickPlayer.id).map((id) => (
              <button
                key={id}
                className={`role-pick__item${valid[pickPlayer.id] === id ? ' role-pick__item--on' : ''}`}
                onClick={() => assign(pickPlayer.id, id)}
              >
                <Icon name={id} emoji={ROLES[id].emoji} size={56} />
                {ROLES[id].name}
              </button>
            ))}
          </div>
          <button className="btn btn--ghost btn--small btn--block" style={{ marginTop: 12 }} onClick={() => setPicking(null)}>
            Zurück zur Liste
          </button>
        </>
      )}
    </Sheet>
  );
}
