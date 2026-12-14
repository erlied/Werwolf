import type { Settings } from '../game/engine';
import { IconBack } from '../components/Icons';

const OPTIONS: { key: keyof Settings; emoji: string; label: string; hint: string }[] = [
  {
    key: 'revealRoles',
    emoji: '🃏',
    label: 'Rolle der Toten aufdecken',
    hint: 'Beim Verkünden eines Todes wird auch die Rolle genannt.',
  },
  {
    key: 'witchSelfHeal',
    emoji: '🧙‍♀️',
    label: 'Hexe darf sich selbst retten',
    hint: 'Ist die Hexe das Opfer, darf sie ihren Heiltrank für sich benutzen.',
  },
  {
    key: 'captainElection',
    emoji: '🎖️',
    label: 'Hauptmann-Wahl',
    hint: 'Am ersten Tag wählt das Dorf einen Hauptmann mit doppelter Stimme.',
  },
];

export function SettingsScreen({
  settings,
  onChange,
  onBack,
}: {
  settings: Settings;
  onChange: (s: Settings) => void;
  onBack: () => void;
}) {
  return (
    <main className="screen screen--petrol">
      <header className="topbar">
        <button className="icon-btn" aria-label="Zurück" onClick={onBack}>
          <IconBack />
        </button>
        <h1>Erweitert</h1>
        <span className="topbar__spacer" />
      </header>
      <div className="scroll">
        <h2 className="section-title">Hausregeln</h2>
        <div className="group">
          {OPTIONS.map((o) => (
            <button
              key={o.key}
              className="row"
              role="switch"
              aria-checked={settings[o.key]}
              onClick={() => onChange({ ...settings, [o.key]: !settings[o.key] })}
            >
              <span className="row__emoji" aria-hidden>
                {o.emoji}
              </span>
              <span className="row__label">
                {o.label}
                <span className="hint-text" style={{ display: 'block', margin: '2px 0 0' }}>
                  {o.hint}
                </span>
              </span>
              <span className="switch" aria-hidden aria-checked={settings[o.key]} />
            </button>
          ))}
        </div>
        <p className="hint-text" style={{ marginTop: 24 }}>
          Alles bleibt auf diesem Gerät gespeichert. Die App braucht kein Internet, keine Anmeldung und sammelt keine
          Daten.
        </p>
      </div>
    </main>
  );
}
