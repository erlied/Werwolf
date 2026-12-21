import { useLayoutEffect, useRef, useState } from 'react';
import { haptic } from '../native/recorder';
import { orderByTaps } from '../setup';
import type { Roster } from '../storage';
import { Sheet } from './Sheet';

/**
 * Reihenfolge durch Antippen: Der erste Tipp wird Platz 1, der zweite Platz 2 …
 * Angetippte rutschen nach oben, nochmal tippen nimmt jemanden wieder heraus.
 * Jeder Tipp wird sofort übernommen.
 */
export function OrderSheet({
  roster,
  setRoster,
  onClose,
}: {
  roster: Roster;
  setRoster: (r: Roster) => void;
  onClose: () => void;
}) {
  // Reihenfolge beim Öffnen: Wer noch nicht dran war, bleibt darin stehen
  const [before] = useState(roster.players);
  const [taps, setTaps] = useState<string[]>([]);
  const players = orderByTaps(before, taps).filter((p) => p.active);
  const listRef = useRef<HTMLDivElement>(null);
  const tops = useRef(new Map<string, number>());

  // Zeilen gleiten von ihrer alten an die neue Stelle
  useLayoutEffect(() => {
    const still = window.matchMedia('(prefers-reduced-motion: reduce)').matches;
    const ease = getComputedStyle(document.documentElement).getPropertyValue('--ease-out').trim() || 'ease-out';
    for (const el of listRef.current?.querySelectorAll<HTMLElement>('[data-id]') ?? []) {
      const id = el.dataset.id!;
      const old = tops.current.get(id);
      const top = el.offsetTop;
      tops.current.set(id, top);
      if (still || old === undefined || old === top) continue;
      el.animate([{ transform: `translateY(${old - top}px)` }, { transform: 'none' }], { duration: 250, easing: ease });
    }
  }, [taps]);

  const change = (next: string[]) => {
    haptic('selection');
    setTaps(next);
    setRoster({ ...roster, players: orderByTaps(before, next) });
  };

  const done = taps.length === players.length;
  return (
    <Sheet title="Reihenfolge" onClose={onClose} full>
      <p className="hint-text" role="status">
        {done
          ? 'Alle haben einen Platz.'
          : `Tippe an, wer auf Platz ${taps.length + 1} sitzt. Es geht im Uhrzeigersinn weiter.`}
      </p>
      <div className="group order-list" ref={listRef}>
        {players.map((p) => {
          const place = taps.indexOf(p.id) + 1;
          return (
            <button
              key={p.id}
              data-id={p.id}
              className="row"
              aria-pressed={place > 0}
              aria-label={place ? `${p.name}, Platz ${place}` : p.name}
              onClick={() => change(place ? taps.filter((id) => id !== p.id) : [...taps, p.id])}
            >
              <span className={`order-num${place ? ' order-num--set' : ''}`}>{place || ''}</span>
              <span className="row__label">{p.name}</span>
            </button>
          );
        })}
      </div>
      <button className="btn btn--small btn--ghost btn--block" onClick={() => change([])} disabled={!taps.length}>
        Von vorne
      </button>
    </Sheet>
  );
}
