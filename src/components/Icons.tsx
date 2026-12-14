// Einfache Linien-Icons (eigene SVGs, kein Icon-Font)
const base = {
  viewBox: '0 0 24 24',
  fill: 'none',
  stroke: 'currentColor',
  strokeWidth: 2.6,
  strokeLinecap: 'round' as const,
  strokeLinejoin: 'round' as const,
  'aria-hidden': true,
};

export const IconBack = () => (
  <svg {...base}>
    <path d="M15 5l-7 7 7 7" />
  </svg>
);
export const IconUndo = () => (
  <svg {...base}>
    <path d="M9 14L4 9l5-5" />
    <path d="M4 9h10a6 6 0 010 12h-3" />
  </svg>
);
export const IconPause = () => (
  <svg viewBox="0 0 24 24" aria-hidden>
    <rect x="6" y="4" width="4.5" height="16" rx="1.5" fill="currentColor" />
    <rect x="13.5" y="4" width="4.5" height="16" rx="1.5" fill="currentColor" />
  </svg>
);
export const IconPlay = () => (
  <svg viewBox="0 0 24 24" aria-hidden>
    <path d="M7 4.5v15a1 1 0 001.5.86l12-7.5a1 1 0 000-1.72l-12-7.5A1 1 0 007 4.5z" fill="currentColor" />
  </svg>
);
export const IconInfo = () => (
  <svg {...base}>
    <circle cx="12" cy="12" r="9.5" />
    <path d="M12 11v6" />
    <path d="M12 7.2v.1" strokeWidth={3.2} />
  </svg>
);
export const IconAdmin = () => (
  <svg {...base}>
    <path d="M12 3l7.5 3v5.5c0 4.6-3.2 8.3-7.5 9.5-4.3-1.2-7.5-4.9-7.5-9.5V6L12 3z" />
    <path d="M9 12l2 2 4-4" />
  </svg>
);
export const IconGrip = () => (
  <svg {...base} strokeWidth={2.4}>
    <path d="M5 8h14M5 12h14M5 16h14" />
  </svg>
);
export const IconUp = () => (
  <svg {...base}>
    <path d="M6 14l6-6 6 6" />
  </svg>
);
export const IconTrash = () => (
  <svg {...base} strokeWidth={2.2}>
    <path d="M4 7h16M9 7V4.5h6V7M6.5 7l1 13h9l1-13" />
  </svg>
);
