import { iconUrl } from '../icons';

/** Zeigt das Bild-Icon zu einem Schlüssel, sonst das Emoji. Rein dekorativ (aria-hidden). */
export function Icon({
  name,
  emoji,
  size,
  className,
}: {
  name?: string;
  emoji?: string;
  size: number;
  className?: string;
}) {
  const url = iconUrl(name);
  if (url) {
    return (
      <img
        className={`icon-img${className ? ` ${className}` : ''}`}
        src={url}
        width={size}
        height={size}
        alt=""
        aria-hidden
        draggable={false}
      />
    );
  }
  return (
    <span className={className} style={{ fontSize: size * 0.82, lineHeight: 1 }} aria-hidden>
      {emoji}
    </span>
  );
}
