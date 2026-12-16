import { useEffect, useRef, useState, type ReactNode } from 'react';

/** Dauer des Ausblendens in ms (passt zu --dur in motion.css) */
export const LEAVE_MS = 300;

/**
 * Hält Blätter, Dialoge und Overlays nach dem Schließen noch kurz sichtbar,
 * damit sie weich verschwinden statt schlagartig.
 *
 * Verwendung: <Presence>{offen && <Sheet … />}</Presence>
 * Während des Ausblendens trägt die Hülle data-leaving (Styles in motion.css).
 */
export function Presence({ children }: { children: ReactNode }) {
  const show = children !== null && children !== undefined && children !== false;
  const last = useRef<ReactNode>(null);
  if (show) last.current = children;
  const [gone, setGone] = useState(!show);

  useEffect(() => {
    if (show) {
      setGone(false);
      return;
    }
    const t = window.setTimeout(() => {
      last.current = null;
      setGone(true);
    }, LEAVE_MS);
    return () => window.clearTimeout(t);
  }, [show]);

  if (!show && (gone || last.current === null)) return null;
  return (
    <div className="presence" data-leaving={show ? undefined : ''}>
      {show ? children : last.current}
    </div>
  );
}
