import { useEffect, useState } from 'react';
import { Icon } from './Icon';
import {
  CAMERA_LABEL,
  QUALITY_LABEL,
  availableQualities,
  isNativeApp,
  isRecording,
  loadRecordingSettings,
  onRecordingChange,
  saveRecordingSettings,
  toggleRecording,
  type Camera,
  type Quality,
  type RecordingSettings,
} from '../native/recorder';

/** Aufnahme-Einstellungen im Geheimmenü */
export function RecordingSection() {
  const native = isNativeApp();
  const [s, setS] = useState<RecordingSettings>(loadRecordingSettings);
  const [qualities, setQualities] = useState<Quality[]>([]);
  const [rec, setRec] = useState(isRecording());

  useEffect(() => onRecordingChange(setRec), []);
  useEffect(() => {
    let alive = true;
    availableQualities(s.camera).then((q) => alive && setQualities(q));
    return () => {
      alive = false;
    };
  }, [s.camera]);

  const update = (next: RecordingSettings) => {
    setS(next);
    saveRecordingSettings(next);
  };

  if (!native) {
    return (
      <>
        <h3 className="section-title">Aufnahme</h3>
        <p className="hint-text">Videoaufnahme gibt es nur in der iPhone-App, nicht im Browser.</p>
      </>
    );
  }

  const quality = qualities.includes(s.quality) ? s.quality : qualities[qualities.length - 1];

  return (
    <>
      <h3 className="section-title">Aufnahme</h3>
      <div className="group">
        <button className="row" role="switch" aria-checked={s.gesture} onClick={() => update({ ...s, gesture: !s.gesture })}>
          <span className="row__icon" aria-hidden style={{ fontSize: 26 }}>
            🎥
          </span>
          <span className="row__label">
            3 Finger, 3× tippen
            <span className="hint-text" style={{ display: 'block', margin: '2px 0 0' }}>
              Startet und stoppt die Aufnahme überall in der App.
            </span>
          </span>
          <span className="switch" aria-hidden aria-checked={s.gesture} />
        </button>
      </div>

      <h3 className="section-title">Kamera</h3>
      <div className="segmented segmented--3" role="radiogroup" aria-label="Kamera">
        {(['front', 'back', 'both'] as Camera[]).map((c) => (
          <button
            key={c}
            role="radio"
            aria-checked={s.camera === c}
            className="segmented__item"
            disabled={rec}
            onClick={() => update({ ...s, camera: c })}
          >
            {CAMERA_LABEL[c]}
          </button>
        ))}
      </div>

      <h3 className="section-title">Qualität</h3>
      <div className="quality-grid" role="radiogroup" aria-label="Qualität">
        {qualities.length === 0 && (
          <p className="hint-text" style={{ display: 'flex', alignItems: 'center', gap: 8 }}>
            <Icon name="sanduhr" emoji="⏳" size={28} /> Kamera wird geprüft …
          </p>
        )}
        {qualities.map((q) => (
          <button
            key={q}
            role="radio"
            aria-checked={quality === q}
            className={`role-pick__item quality-item${quality === q ? ' role-pick__item--on' : ''}`}
            disabled={rec}
            onClick={() => update({ ...s, quality: q })}
          >
            {QUALITY_LABEL[q]}
          </button>
        ))}
      </div>

      <button className="btn btn--small btn--block btn--ghost" style={{ marginTop: 12 }} onClick={() => void toggleRecording()}>
        {rec ? '⏹ Aufnahme stoppen' : '⏺ Aufnahme jetzt starten'}
      </button>
      <p className="hint-text">
        {s.camera === 'both' && 'Beide: vorne und hinten werden als zwei getrennte Videos gespeichert. '}
        {s.camera === 'front' && 'Vorne wird automatisch der weiteste Bildausschnitt benutzt. '}
        Videos landen automatisch in Fotos, alle 10 Minuten als neue Datei. Verlässt du die App, wird gespeichert und die
        Aufnahme endet. Start: 1× Vibration, Stopp: 2× Vibration.
      </p>
    </>
  );
}
