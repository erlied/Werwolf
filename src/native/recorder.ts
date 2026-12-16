// Brücke zur nativen Videoaufnahme (nur in der iPhone-App, nicht im Browser).
import { Capacitor, registerPlugin, type PluginListenerHandle } from '@capacitor/core';

export type Camera = 'front' | 'back' | 'both';

export const CAMERA_LABEL: Record<Camera, string> = { front: 'Vorne', back: 'Hinten', both: 'Beide' };
export type Quality = '1080p30' | '1080p60' | '4k30' | '4k60' | '4k120';

export const QUALITY_LABEL: Record<Quality, string> = {
  '1080p30': '1080p · 30',
  '1080p60': '1080p · 60',
  '4k30': '4K · 30',
  '4k60': '4K · 60',
  '4k120': '4K · 120',
};

export interface RecordingSettings {
  camera: Camera;
  quality: Quality;
}

interface RecorderPlugin {
  formats(opts: { camera: Camera }): Promise<{ formats: Quality[] }>;
  start(opts: { camera: Camera; quality: Quality }): Promise<{ recording: boolean }>;
  stop(): Promise<{ recording: boolean }>;
  status(): Promise<{ recording: boolean; zoomInfo?: string; zoomPresses?: number; volumeKeys?: string | boolean }>;
  setConfig(opts: { camera: Camera; quality: Quality; unlocked: boolean }): Promise<void>;
  haptic(opts: { kind: HapticKind }): Promise<void>;
  addListener(
    event: 'state',
    cb: (d: { recording: boolean; reason?: string }) => void,
  ): Promise<PluginListenerHandle>;
  addListener(event: 'saved', cb: (d: { ok: boolean; error: string }) => void): Promise<PluginListenerHandle>;
}

const Recorder = registerPlugin<RecorderPlugin>('Recorder');

export const isNativeApp = (): boolean => Capacitor.isNativePlatform();

const KEY = 'werwolf.recording.v1';
export const DEFAULT_RECORDING: RecordingSettings = { camera: 'back', quality: '4k30' };

// ---------------------------------------------------------------- Freischaltung per Code

const UNLOCK_KEY = 'werwolf.camera.unlocked';
const UNLOCK_CODE = '0300';

export function isCameraUnlocked(): boolean {
  try {
    return localStorage.getItem(UNLOCK_KEY) === '1';
  } catch {
    return false;
  }
}

/** Prüft den Code und schaltet die Kamera dauerhaft frei */
export function unlockCamera(code: string): boolean {
  if (code.trim() !== UNLOCK_CODE) return false;
  try {
    localStorage.setItem(UNLOCK_KEY, '1');
  } catch {
    /* egal */
  }
  void syncNativeConfig();
  return true;
}

/** Gibt Kamera, Qualität und Freischaltung an die iPhone-App weiter (für die Action-Taste) */
export async function syncNativeConfig(): Promise<void> {
  if (!isNativeApp()) return;
  const s = loadRecordingSettings();
  try {
    await Recorder.setConfig({ camera: s.camera, quality: s.quality, unlocked: isCameraUnlocked() });
  } catch {
    /* ältere App-Version */
  }
}

export function loadRecordingSettings(): RecordingSettings {
  try {
    const raw = localStorage.getItem(KEY);
    if (raw) return { ...DEFAULT_RECORDING, ...JSON.parse(raw) };
  } catch {
    /* ignorieren */
  }
  return { ...DEFAULT_RECORDING };
}

export function saveRecordingSettings(s: RecordingSettings) {
  try {
    localStorage.setItem(KEY, JSON.stringify(s));
  } catch {
    /* egal */
  }
  void syncNativeConfig();
}

export async function availableQualities(camera: Camera): Promise<Quality[]> {
  if (!isNativeApp()) return [];
  try {
    return (await Recorder.formats({ camera })).formats;
  } catch {
    return [];
  }
}

let recording = false;
const listeners = new Set<(r: boolean) => void>();
function setRecording(r: boolean) {
  recording = r;
  listeners.forEach((l) => l(r));
}

export function onRecordingChange(cb: (r: boolean) => void): () => void {
  listeners.add(cb);
  return () => listeners.delete(cb);
}

/** Diagnose der letzten Aufnahme (Zoom-Status, empfangene Lautstärketasten) */
export async function recorderDiagnostics(): Promise<{ zoomInfo: string; zoomPresses: number; volumeKeys: string } | null> {
  if (!isNativeApp()) return null;
  try {
    const d = await Recorder.status();
    return { zoomInfo: d.zoomInfo ?? '–', zoomPresses: d.zoomPresses ?? 0, volumeKeys: typeof d.volumeKeys === 'string' ? d.volumeKeys : d.volumeKeys ? 'ja' : 'nein' };
  } catch {
    return null;
  }
}

export function isRecording() {
  return recording;
}

// ---------------------------------------------------------------- Haptik

/**
 * Bedeutungen (immer gleich verwenden):
 * selection – Auswahl ändert sich (Spieler antippen, Schalter)
 * light     – etwas rastet ein (Karte aufgedeckt, Blatt, Ziehen beginnt)
 * medium    – Schritt bestätigt
 * success   – Spielende
 */
export type HapticKind = 'selection' | 'light' | 'medium' | 'success';

/** Nur in der iPhone-App; während einer Aufnahme still, damit das Mikrofon nichts hört */
export function haptic(kind: HapticKind): void {
  if (!isNativeApp() || recording) return;
  Recorder.haptic({ kind }).catch(() => {
    /* ältere App-Version */
  });
}

if (isNativeApp()) {
  Recorder.addListener('state', (d) => setRecording(d.recording));
  Recorder.status()
    .then((d) => setRecording(d.recording))
    .catch(() => {});
}

/** Startet oder stoppt die Aufnahme mit den gespeicherten Einstellungen */
export async function toggleRecording(): Promise<void> {
  if (!isNativeApp()) return;
  try {
    if (recording) {
      await Recorder.stop();
      setRecording(false);
    } else {
      const s = loadRecordingSettings();
      const ok = await availableQualities(s.camera);
      const quality = ok.includes(s.quality) ? s.quality : (ok[ok.length - 1] ?? '1080p30');
      await Recorder.start({ camera: s.camera, quality });
      setRecording(true);
    }
  } catch (e) {
    console.error('Aufnahme fehlgeschlagen', e);
  }
}

/** Erkennt „zwei Finger, dreimal tippen“ irgendwo auf dem Bildschirm */
export function installTwoFingerTripleTap(onTrigger: () => void): () => void {
  let taps: number[] = [];
  let maxTouches = 0;
  let downAt = 0;
  const start = (e: TouchEvent) => {
    if (maxTouches === 0) downAt = performance.now();
    maxTouches = Math.max(maxTouches, e.touches.length);
  };
  const end = (e: TouchEvent) => {
    if (e.touches.length > 0) return;
    const now = performance.now();
    if (maxTouches === 2 && now - downAt < 400) {
      taps = [...taps.filter((t) => now - t < 1300), now];
      if (taps.length >= 3) {
        taps = [];
        onTrigger();
      }
    } else {
      taps = [];
    }
    maxTouches = 0;
  };
  window.addEventListener('touchstart', start, { passive: true });
  window.addEventListener('touchend', end, { passive: true });
  window.addEventListener('touchcancel', end, { passive: true });
  return () => {
    window.removeEventListener('touchstart', start);
    window.removeEventListener('touchend', end);
    window.removeEventListener('touchcancel', end);
  };
}
