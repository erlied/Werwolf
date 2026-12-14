import { IconBack } from '../components/Icons';

export function ReadyScreen({ onStart, onBack }: { onStart: () => void; onBack: () => void }) {
  return (
    <main className="screen screen--night">
      <header className="topbar">
        <button className="icon-btn" aria-label="Zurück zum Verteilen" onClick={onBack}>
          <IconBack />
        </button>
        <span style={{ flex: 1 }} />
      </header>
      <div className="ready" style={{ flex: 1, display: 'flex', flexDirection: 'column' }}>
        <div className="ready__emoji" aria-hidden>
          🌕
        </div>
        <h1>Alle bereit?</h1>
        <p>Das Spiel beginnt gleich.</p>
        <p style={{ fontSize: 15, opacity: 0.7 }}>Ab jetzt hat nur noch der Erzähler das Handy.</p>
      </div>
      <div className="footer">
        <button className="btn btn--yellow btn--block" onClick={onStart}>
          Start
        </button>
      </div>
    </main>
  );
}
