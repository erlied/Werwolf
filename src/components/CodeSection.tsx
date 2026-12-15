import { useState, type FormEvent } from 'react';
import { isCameraUnlocked, isNativeApp, unlockCamera } from '../native/recorder';

/** Code-Feld unten im Geheimmenü: schaltet die Kamera-Funktion dauerhaft frei */
export function CodeSection() {
  const [unlocked, setUnlocked] = useState(isCameraUnlocked);
  const [code, setCode] = useState('');
  const [wrong, setWrong] = useState(false);

  const submit = (e: FormEvent) => {
    e.preventDefault();
    if (unlockCamera(code)) {
      setUnlocked(true);
      setWrong(false);
    } else {
      setWrong(true);
    }
    setCode('');
  };

  // Kamera gibt es nur in der iPhone-App – auf der Webseite erscheint nichts davon
  if (!isNativeApp()) return null;

  if (unlocked) {
    return (
      <>
        <h3 className="section-title">Kamera</h3>
        <p className="hint-text">
          Freigeschaltet. Einstellungen: mit 2 Fingern 3× tippen (nur wenn keine Aufnahme läuft). Start/Stopp:
          Action-Taste.
        </p>
      </>
    );
  }

  return (
    <>
      <h3 className="section-title">Code</h3>
      <form className="add-row" style={{ padding: 0 }} onSubmit={submit}>
        <input
          className="text-input"
          value={code}
          onChange={(e) => {
            setCode(e.target.value);
            setWrong(false);
          }}
          placeholder="Code"
          aria-label="Code"
          inputMode="numeric"
          autoComplete="off"
          maxLength={8}
        />
        <button className="btn btn--small btn--yellow" type="submit" disabled={!code.trim()}>
          OK
        </button>
      </form>
      {wrong && <p className="hint-text">Falscher Code.</p>}
    </>
  );
}
