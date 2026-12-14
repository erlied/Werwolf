import { useEffect, type ReactNode } from 'react';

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
  useEffect(() => {
    const onKey = (e: KeyboardEvent) => e.key === 'Escape' && onClose();
    window.addEventListener('keydown', onKey);
    return () => window.removeEventListener('keydown', onKey);
  }, [onClose]);
  return (
    <>
      <div className="backdrop" onClick={onClose} />
      <section className={`sheet${full ? ' sheet--full' : ''}`} role="dialog" aria-modal="true" aria-label={title}>
        <div className="sheet__grabber" />
        <div className="sheet__head">
          <h2>{title}</h2>
          <button className="sheet__done" onClick={onClose}>
            {doneLabel}
          </button>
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
          <button className={`btn btn--small btn--block ${danger ? 'btn--danger' : 'btn--yellow'}`} onClick={onConfirm} autoFocus>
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
