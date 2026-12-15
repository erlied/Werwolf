import { useEffect, useState } from 'react';
import { Icon } from './Icon';
import { Sheet } from './Sheet';
import {
  CAMERA_LABEL,
  QUALITY_LABEL,
  availableQualities,
  loadRecordingSettings,
  recorderDiagnostics,
  saveRecordingSettings,
  type Camera,
  type Quality,
  type RecordingSettings,
} from '../native/recorder';

/** Kamera-Einstellungen (öffnen mit 2 Fingern, 3× tippen – nur wenn keine Aufnahme läuft) */
export function CameraSheet({ onClose }: { onClose: () => void }) {
  const [s, setS] = useState<RecordingSettings>(loadRecordingSettings);
  const [qualities, setQualities] = useState<Quality[] | null>(null);
  const [diag, setDiag] = useState<Awaited<ReturnType<typeof recorderDiagnostics>>>(null);
  useEffect(() => {
    recorderDiagnostics().then(setDiag);
  }, []);

  useEffect(() => {
    let alive = true;
    setQualities(null);
    availableQualities(s.camera).then((q) => alive && setQualities(q));
    return () => {
      alive = false;
    };
  }, [s.camera]);

  const update = (next: RecordingSettings) => {
    setS(next);
    saveRecordingSettings(next);
  };
  // Nicht unterstützte Qualität automatisch auf die beste mögliche setzen
  useEffect(() => {
    if (qualities && qualities.length && !qualities.includes(s.quality)) {
      update({ ...s, quality: qualities[qualities.length - 1] });
    }
  }, [qualities]); // eslint-disable-line react-hooks/exhaustive-deps

  return (
    <Sheet title="Kamera" onClose={onClose}>
      <h3 className="section-title" style={{ marginTop: 4 }}>
        Kamera
      </h3>
      <div className="segmented segmented--3" role="radiogroup" aria-label="Kamera">
        {(['front', 'back', 'both'] as Camera[]).map((c) => (
          <button key={c} role="radio" aria-checked={s.camera === c} className="segmented__item" onClick={() => update({ ...s, camera: c })}>
            {CAMERA_LABEL[c]}
          </button>
        ))}
      </div>

      <h3 className="section-title">Qualität</h3>
      <div className="quality-grid" role="radiogroup" aria-label="Qualität">
        {qualities === null && (
          <p className="hint-text" style={{ display: 'flex', alignItems: 'center', gap: 8, gridColumn: '1 / -1' }}>
            <Icon name="sanduhr" emoji="⏳" size={28} /> Kamera wird geprüft …
          </p>
        )}
        {qualities?.length === 0 && (
          <p className="hint-text" style={{ gridColumn: '1 / -1' }}>
            Mit dieser Kamera-Auswahl kann dieses iPhone nicht aufnehmen.
          </p>
        )}
        {qualities?.map((q) => (
          <button
            key={q}
            role="radio"
            aria-checked={s.quality === q}
            className={`role-pick__item quality-item${s.quality === q ? ' role-pick__item--on' : ''}`}
            onClick={() => update({ ...s, quality: q })}
          >
            {QUALITY_LABEL[q]}
          </button>
        ))}
      </div>

      <p className="hint-text">
        {s.camera === 'both' && 'Beide: vorne und hinten werden als zwei getrennte Videos gespeichert. '}
        {s.camera === 'front' && 'Vorne wird automatisch der weiteste Bildausschnitt benutzt. '}
        {s.camera === 'back' &&
          'Hinten während der Aufnahme: Leiser-Taste = 0,5×, Lauter-Taste = 1× (1× bzw. 2× leichtes Tippen). Bei 4K/120 schaltet Leiser auf 4K/60 mit 0,5× um und Lauter zurück auf 4K/120 – jeweils als neue Datei. '}
        Videos landen automatisch in Fotos, alle 10 Minuten als neue Datei.
      </p>

      {diag && (
        <>
          <h3 className="section-title">Letzte Aufnahme (Diagnose)</h3>
          <div className="log" style={{ fontSize: 14 }}>
            {`Zoom: ${diag.zoomInfo}\nLautstärketasten empfangen: ${diag.zoomPresses}×\nTasten-Abfangen eingerichtet: ${diag.volumeKeys ? 'ja' : 'nein'}`}
          </div>
        </>
      )}

      <h3 className="section-title">Start und Stopp</h3>
      <p className="hint-text">
        Mit der Action-Taste: iPhone-Einstellungen → Action-Taste → „Kurzbefehl“ → App „Werwölfe“ → „Aufnahme“.
        Start = 1× Vibration, Stopp = 2× Vibration. Verlässt du die App, wird gespeichert und die Aufnahme endet.
      </p>
    </Sheet>
  );
}
