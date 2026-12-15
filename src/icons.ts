// Bild-Icons (eigene, mit ChatGPT erstellte Grafiken). Fehlt ein Icon, zeigt die UI das Emoji.
const files = import.meta.glob('./assets/icons/*.webp', { eager: true, import: 'default' }) as Record<string, string>;

export const ICONS: Record<string, string> = Object.fromEntries(
  Object.entries(files).map(([path, url]) => [path.replace(/^.*\/(.+)\.webp$/, '$1'), url]),
);

export function iconUrl(key: string | undefined): string | undefined {
  return key ? ICONS[key] : undefined;
}
