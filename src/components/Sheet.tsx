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
    y: number;
    t: number;
    v: number;
    last: number;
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
  const down = (e: PointerEvent<HTMLDivElement>) => {
    if ((e.target as HTMLElement).closest('button')) return;
    drag.current = {
      y: e.clientY,
      t: e.timeStamp,
      v: 0,
      last: 0,
      armed: false,
    };
    e.currentTarget.setPointerCapture(e.pointerId);
    setDragging(true);
  };
  const move = (e: PointerEvent<HTMLDivElement>) => {
    const d = drag.current;
    if (!d) return;
    const raw = e.clientY - d.y;
    const next = raw >= 0 ? raw : -Math.sqrt(-raw) * 2.5; // Gummiband nach oben
    const dt = Math.max(1, e.timeStamp - d.t);
    d.v = (next - d.last) / dt; // px pro ms
    d.t = e.timeStamp;
    d.last = next;
    if (next > CLOSE_AT && !d.armed) {
      d.armed = true;
      haptic('light');
    } else if (next < CLOSE_AT) d.armed = false;
    setDy(next);
  };
  const up = (e: PointerEvent<HTMLDivElement>) => {
    const d = drag.current;
    if (!d) return;
    drag.current = null;
    setDragging(false);
    const flick = e.timeStamp - d.t < 100 && d.v > 0.6; // schneller Schubs nach unten
    if (d.last > CLOSE_AT || (d.last > 24 && flick)) onClose();
    else setDy(0);
  };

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
        <div className="sheet__drag" onPointerDown={down} onPointerMove={move} onPointerUp={up} onPointerCancel={up}>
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
