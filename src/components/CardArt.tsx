// Eigenes Kartenmotiv: heulender Wolf vor dem Vollmond im Wald.

export const WOLF_PATH =
  'M64 250 C54 232 54 206 66 190 C76 176 90 168 99 160 L104 151 L99 147 L107 141 L103 135 L110 129 L111 115 L107 94 L119 104 L127 98 L150 77 L155 81 L141 99 L152 94 L147 102 L137 112 L140 120 L135 124 L142 130 L137 136 L144 144 C147 162 144 190 139 206 L140 246 L150 250 L128 250 L127 224 L113 231 L116 250 Z';
export const TAIL_PATH = 'M68 246 C44 253 26 243 20 226 C28 231 36 233 43 231 C40 237 52 241 64 236 Z';

const TREES: { x: number; h: number; w: number }[] = [
  { x: 8, h: 120, w: 34 },
  { x: 30, h: 92, w: 30 },
  { x: 176, h: 128, w: 38 },
  { x: 196, h: 96, w: 30 },
  { x: 158, h: 82, w: 26 },
  { x: -4, h: 80, w: 28 },
];

function Tree({ x, h, w, base }: { x: number; h: number; w: number; base: number }) {
  const tiers = 4;
  const parts = [];
  for (let i = 0; i < tiers; i++) {
    const top = base - h + (i * h) / (tiers + 0.6);
    const bottom = top + h / 2.2;
    const half = (w / 2) * (0.55 + (i / tiers) * 0.6);
    parts.push(`M${x} ${top} L${x + half} ${bottom} L${x - half} ${bottom} Z`);
  }
  parts.push(`M${x - 2} ${base - 12} h4 v14 h-4 Z`);
  return <path d={parts.join(' ')} />;
}

const STARS = [
  [22, 30, 1.4],
  [48, 64, 1],
  [36, 120, 1.1],
  [180, 40, 1.5],
  [190, 96, 1],
  [160, 22, 1],
  [12, 88, 1],
  [70, 18, 1.2],
];

export function CardArt({ className, title }: { className?: string; title?: string }) {
  return (
    <svg
      className={className}
      viewBox="0 0 200 280"
      role={title ? 'img' : undefined}
      aria-hidden={title ? undefined : true}
      aria-label={title}
      preserveAspectRatio="xMidYMid slice"
    >
      <defs>
        <linearGradient id="ca-sky" x1="0" y1="0" x2="0" y2="1">
          <stop offset="0" stopColor="#0b2230" />
          <stop offset="0.6" stopColor="#174a5a" />
          <stop offset="1" stopColor="#1f5f6b" />
        </linearGradient>
        <radialGradient id="ca-glow" cx="0.5" cy="0.5" r="0.5">
          <stop offset="0.55" stopColor="#ffe9a6" stopOpacity="0.55" />
          <stop offset="1" stopColor="#ffe9a6" stopOpacity="0" />
        </radialGradient>
        <radialGradient id="ca-moon" cx="0.42" cy="0.4" r="0.6">
          <stop offset="0" stopColor="#fff8d6" />
          <stop offset="1" stopColor="#f3d77a" />
        </radialGradient>
      </defs>
      <rect width="200" height="280" fill="url(#ca-sky)" />
      {STARS.map(([x, y, r], i) => (
        <circle key={i} cx={x} cy={y} r={r} fill="#fff" opacity="0.85" />
      ))}
      <circle cx="122" cy="112" r="86" fill="url(#ca-glow)" />
      <circle cx="122" cy="112" r="56" fill="url(#ca-moon)" />
      <circle cx="104" cy="96" r="8" fill="#e8c766" opacity="0.45" />
      <circle cx="140" cy="128" r="11" fill="#e8c766" opacity="0.35" />
      <circle cx="132" cy="88" r="5" fill="#e8c766" opacity="0.4" />
      {/* Wald hinten */}
      <g fill="#0f3440">
        {TREES.map((t, i) => (
          <Tree key={i} x={t.x + 6} h={t.h * 0.8} w={t.w} base={232} />
        ))}
      </g>
      {/* Hügel */}
      <path d="M0 236 C40 224 70 230 100 238 C140 226 170 222 200 230 V280 H0 Z" fill="#0a2630" />
      {/* Wald vorne */}
      <g fill="#071a21">
        {TREES.map((t, i) => (
          <Tree key={i} x={t.x} h={t.h} w={t.w} base={262} />
        ))}
      </g>
      {/* Fels + Wolf */}
      <path d="M44 262 C52 246 80 242 104 246 C130 242 156 248 164 262 Z" fill="#061419" />
      <g fill="#061419" transform="translate(-4 0)">
        <path d={TAIL_PATH} />
        <path d={WOLF_PATH} />
      </g>
      <rect y="262" width="200" height="18" fill="#061419" />
    </svg>
  );
}
