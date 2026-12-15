import { useEffect, useRef, useState, type PointerEvent, type ReactNode } from 'react';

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
  // Der Finger, der das Blatt geöffnet hat, darf es nicht gleich wieder schließen
  const openedAt = useRef(performance.now());
  const closeFromBackdrop = () => {
    if (performance.now() - openedAt.current > 500) onClose();
  };
  const start = useRef<number | null>(null);
  useEffect(() => {
    const onKey = (e: KeyboardEvent) => e.key === 'Escape' && onClose();
    window.addEventListener('keydown', onKey);
    return () => window.removeEventListener('keydown', onKey);
  }, [onClose]);

  // Nach unten wischen (am Griff oder Kopf) schließt das Blatt
  const down = (e: PointerEvent<HTMLDivElement>) => {
    if ((e.target as HTMLElement).closest('button')) return;
    start.current = e.clientY;
    e.currentTarget.setPointerCapture(e.pointerId);
  };
  const move = (e: PointerEvent<HTMLDivElement>) => {
    if (start.current !== null) setDy(Math.max(0, e.clientY - start.current));
  };
  const up = () => {
    if (start.current === null) return;
    start.current = null;
    if (dy > 90) onClose();
    else setDy(0);
  };

  return (
    <>
      <div className="backdrop" onClick={closeFromBackdrop} />
      <section
        className={`sheet${full ? ' sheet--full' : ''}`}
        role="dialog"
        aria-modal="true"
        aria-label={title}
        style={dy ? { transform: `translateY(${dy}px)`, transition: 'none' } : { transition: 'transform 0.3s' }}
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
