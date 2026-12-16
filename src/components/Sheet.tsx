import { useEffect, useRef, useState, type PointerEvent, type ReactNode } from 'react';
import { haptic } from '../native/recorder';

export function Sheet({
  title,
  onClose,
  children,
  full,
  doneLabel = 'Fertig',
}: {
  title: string;
  onClose: () => void;
  children: ReactNode;
  full?: boolean;
  doneLabel?: string;
}) {
  const [dy, setDy] = useState(0);
  const [dragging, setDragging] = useState(false);
  // Der Finger, der das Blatt geöffnet hat, darf es nicht gleich wieder schließen
  const openedAt = useRef(performance.now());
  const closeFromBackdrop = () => {
    if (performance.now() - openedAt.current > 500) onClose();
  };
  const sheetRef = useRef<HTMLElement>(null);
  const drag = useRef<{
    id: number;
    y: number;
    last: number;
    samples: { y: number; t: number }[];
    armed: boolean;
  } | null>(null);
  useEffect(() => {
    const onKey = (e: KeyboardEvent) => e.key === 'Escape' && onClose();
    window.addEventListener('keydown', onKey);
    return () => window.removeEventListener('keydown', onKey);
  }, [onClose]);

  // Nach unten wischen (am Griff oder Kopf) schließt das Blatt – wie bei iOS:
  // weit genug ziehen oder kurz nach unten schubsen; nach oben gibt es nur Widerstand.
  const CLOSE_AT = 110;
  const FLICK_MS = 80;
  const down = (e: PointerEvent<HTMLDivElement>) => {
    if (drag.current) return; // zweiter Finger
    if ((e.target as HTMLElement).closest('button')) return;
    drag.current = { id: e.pointerId, y: e.clientY, last: 0, samples: [{ y: 0, t: e.timeStamp }], armed: false };
    e.currentTarget.setPointerCapture(e.pointerId);
    setDragging(true);
  };
  const move = (e: PointerEvent<HTMLDivElement>) => {
    const d = drag.current;
    if (!d || e.pointerId !== d.id) return;
    const raw = e.clientY - d.y;
    // Gummiband nach oben: anfangs wie der Finger, dann immer zäher, höchstens 40 px
    const next = raw >= 0 ? raw : -40 * (1 - Math.exp(raw / 40));
    d.last = next;
    d.samples.push({ y: next, t: e.timeStamp });
    while (d.samples.length > 2 && e.timeStamp - d.samples[0].t > FLICK_MS) d.samples.shift();
    if (next > CLOSE_AT && !d.armed) {
      d.armed = true;
      haptic('light');
    } else if (next < CLOSE_AT) d.armed = false;
    setDy(next);
  };
  const end = (e: PointerEvent<HTMLDivElement>, cancelled: boolean) => {
    const d = drag.current;
    if (!d || e.pointerId !== d.id) return;
    drag.current = null;
    setDragging(false);
    // Tempo über die letzten ~80 ms gemittelt (ein einzelnes Zittern zählt nicht als Schubs)
    const first = d.samples[0];
    const lastS = d.samples[d.samples.length - 1];
    const span = lastS.t - first.t;
    const recent = e.timeStamp - lastS.t < 100;
    const v = span >= 30 && recent ? (lastS.y - first.y) / span : 0;
    const flick = v > 0.6;
    if (!cancelled && (d.last > CLOSE_AT || (d.last > 24 && flick))) onClose();
    else setDy(0);
  };
  const up = (e: PointerEvent<HTMLDivElement>) => end(e, false);
  const cancel = (e: PointerEvent<HTMLDivElement>) => end(e, true);

  const height = sheetRef.current?.offsetHeight ?? 600;
  const dim = dy > 0 ? Math.max(0, 1 - dy / height) : 1;

  return (
    <>
      <div
        className="backdrop"
        onClick={closeFromBackdrop}
        style={dy > 0 ? { opacity: dim, transition: dragging ? 'none' : undefined } : undefined}
      />
      <section
        ref={sheetRef}
        className={`sheet${full ? ' sheet--full' : ''}`}
        role="dialog"
        aria-modal="true"
        aria-label={title}
        style={{
          transform: dy ? `translateY(${dy}px)` : undefined,
          transition: dragging ? 'none' : 'transform var(--dur-slow) var(--snappy)',
        }}
      >
        <div className="sheet__drag" onPointerDown={down} onPointerMove={move} onPointerUp={up} onPointerCancel={cancel}>
          <div className="sheet__grabber" />
          <div className="sheet__head">
            <h2>{title}</h2>
            <button className="sheet__done" onClick={onClose}>
              {doneLabel}
            </button>
          </div>
        </div>
        <div className="sheet__body">{children}</div>
      </section>
    </>
  );
}

export function Dialog({
  title,
  text,
  confirmLabel,
  cancelLabel = 'Abbrechen',
  danger,
  onConfirm,
  onCancel,
}: {
  title: string;
  text?: string;
  confirmLabel: string;
  cancelLabel?: string;
  danger?: boolean;
  onConfirm: () => void;
  onCancel: () => void;
}) {
  return (
    <>
      <div className="backdrop dialog-backdrop" onClick={onCancel} />
      <div className="dialog" role="alertdialog" aria-modal="true" aria-label={title}>
        <h3>{title}</h3>
        {text && <p>{text}</p>}
        <div className="dialog__actions">
          <button className="btn btn--small btn--block btn--yellow" onClick={onConfirm} autoFocus={!danger}>
            {confirmLabel}
          </button>
          <button className="btn btn--small btn--block btn--ghost" onClick={onCancel}>
            {cancelLabel}
          </button>
        </div>
      </div>
    </>
  );
}
