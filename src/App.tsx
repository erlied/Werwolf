import { useCallback, useEffect, useRef, useState } from 'react';
import { flushSync } from 'react-dom';
import { fitRoles } from './game/roles';
import { installTwoFingerTripleTap, isCameraUnlocked, isNativeApp, isRecording, syncNativeConfig } from './native/recorder';
import { CameraSheet } from './components/CameraSettings';
import { apply, createStore, newGame, undo as undoStore, type GameState } from './game/engine';
import {
  clearSession,
  loadRoster,
  loadSession,
  saveRoster,
  saveSession,
  type Roster,
  type Session,
} from './storage';
import { orderedDeck, validateSetup } from './setup';
import { StartScreen } from './screens/StartScreen';
import { SetupScreen } from './screens/SetupScreen';
import { SettingsScreen } from './screens/SettingsScreen';
import { DealScreen } from './screens/DealScreen';
import { ReadyScreen } from './screens/ReadyScreen';
import { GameScreen } from './screens/GameScreen';
import { EndScreen } from './screens/EndScreen';
import { Presence } from './components/Presence';

type MenuScreen = 'start' | 'setup' | 'settings';
/** Richtung der letzten Navigation: vorwärts (von rechts) oder zurück (von links) */
type NavDir = 'none' | 'fwd' | 'back';

function prefersReducedMotion(): boolean {
  return typeof matchMedia === 'function' && matchMedia('(prefers-reduced-motion: reduce)').matches;
}

export function App() {
  const [roster, setRoster] = useState<Roster>(loadRoster);
  const [menu, setMenu] = useState<MenuScreen>('start');
  const [session, setSession] = useState<Session | null>(null);
  // Nur zusammen mit einem Screen-Wechsel ändern (gleicher Commit), sonst startet die Einblendung neu
  const [dir, setDir] = useState<NavDir>('none');
  const vtPending = useRef(false);
  const [saved, setSaved] = useState<Session | null>(() => {
    const s = loadSession();
    if (s && s.store.state.phase === 'over') {
      clearSession();
      return null;
    }
    return s;
  });

  useEffect(() => saveRoster(roster), [roster]);
  // Rollen automatisch an die Zahl der Mitspieler anpassen
  const activeCount = roster.players.filter((p) => p.active).length;
  const prevCount = useRef(activeCount);
  useEffect(() => {
    if (prevCount.current === activeCount) return;
    prevCount.current = activeCount;
    if (activeCount < 4) return;
    setRoster((r) => {
      const base = r.roleBase ?? r.roles;
      return { ...r, roleBase: base, roles: fitRoles(base, activeCount) };
    });
  }, [activeCount]);
  // Kamera-Einstellungen: zwei Finger, dreimal tippen (nur iPhone-App, nach Freischaltung, nicht während der Aufnahme)
  const [cameraSheet, setCameraSheet] = useState(false);
  useEffect(() => {
    if (!isNativeApp()) return;
    void syncNativeConfig();
    return installTwoFingerTripleTap(() => {
      if (isCameraUnlocked() && !isRecording()) setCameraSheet(true);
    });
  }, []);
  const cameraOverlay = <Presence>{cameraSheet && <CameraSheet onClose={() => setCameraSheet(false)} />}</Presence>;
  useEffect(() => {
    if (session) saveSession(session);
  }, [session]);
  useEffect(() => {
    window.scrollTo(0, 0);
  }, [menu, session?.screen]);

  /**
   * Ausdrücklicher Screen-Wechsel (keine Spielschritte): setzt die Richtung im selben Commit und blendet –
   * wo vorhanden (Safari 18+) – den alten Screen per View Transition in Laufrichtung aus.
   */
  const navigate = (to: 'fwd' | 'back', change: () => void) => {
    const run = () => {
      setDir(to);
      change();
    };
    if (typeof document.startViewTransition !== 'function' || prefersReducedMotion()) {
      run();
      return;
    }
    // Doppeltipp, bevor der Wechsel ausgeführt ist: ignorieren statt doppelt navigieren
    if (vtPending.current) return;
    vtPending.current = true;
    document.documentElement.dataset.vtDir = to;
    try {
      document.startViewTransition(() => {
        vtPending.current = false;
        flushSync(run);
      });
    } catch {
      vtPending.current = false;
      run();
    }
  };

  const startGame = () => {
    const v = validateSetup(roster);
    if (!v.ok) return;
    const players = roster.players.filter((p) => p.active).map((p) => ({ id: p.id, name: p.name.trim() }));
    const state = newGame({
      players,
      deck: orderedDeck(roster, roster.preset.active),
      settings: roster.settings,
      shuffle: false,
    });
    navigate('fwd', () => {
      // Voreinstellung gilt nur für eine Runde
      if (roster.preset.active) setRoster({ ...roster, preset: { ...roster.preset, active: false } });
      setSaved(null);
      setSession({ store: createStore(state), screen: 'deal', dealIndex: 0 });
    });
  };

  const endSession = (to: MenuScreen) =>
    navigate('back', () => {
      clearSession();
      setSession(null);
      setSaved(null);
      setMenu(to);
    });

  const update = useCallback((fn: (s: GameState) => GameState) => {
    setSession((cur) => (cur ? { ...cur, store: apply(cur.store, fn) } : cur));
  }, []);
  const undo = useCallback(() => {
    setSession((cur) => (cur ? { ...cur, store: undoStore(cur.store) } : cur));
  }, []);

  const screen = (() => {
    if (session) {
      const st = session.store.state;
      if (session.screen === 'deal') {
        return (
          <DealScreen
            state={st}
            index={session.dealIndex}
            onIndex={(i) => setSession({ ...session, dealIndex: i })}
            onDone={() => navigate('fwd', () => setSession({ ...session, screen: 'ready' }))}
            onAbort={() => endSession('setup')}
          />
        );
      }
      if (session.screen === 'ready') {
        return (
          <ReadyScreen
            onStart={() => navigate('fwd', () => setSession({ ...session, screen: 'game' }))}
            onBack={() => navigate('back', () => setSession({ ...session, screen: 'deal' }))}
          />
        );
      }
      if (st.phase === 'over') {
        return (
          <EndScreen
            state={st}
            onNewRound={() => endSession('setup')}
            onHome={() => endSession('start')}
            onUndo={undo}
          />
        );
      }
      return <GameScreen store={session.store} update={update} undo={undo} onAbortRound={() => endSession('setup')} />;
    }

    if (menu === 'setup') {
      return (
        <SetupScreen
          roster={roster}
          setRoster={setRoster}
          onBack={() => navigate('back', () => setMenu('start'))}
          onStart={startGame}
        />
      );
    }
    if (menu === 'settings') {
      return (
        <SettingsScreen
          settings={roster.settings}
          onChange={(settings) => setRoster({ ...roster, settings })}
          onBack={() => navigate('back', () => setMenu('start'))}
        />
      );
    }
    return (
      <StartScreen
        roster={roster}
        setRoster={setRoster}
        onPlayers={() => navigate('fwd', () => setMenu('setup'))}
        onSettings={() => navigate('fwd', () => setMenu('settings'))}
        onStart={startGame}
        resume={!!saved}
        onResume={() =>
          navigate('fwd', () => {
            setSession(saved);
            setSaved(null);
          })
        }
        onDiscardResume={() => {
          clearSession();
          setSaved(null);
        }}
      />
    );
  })();

  return (
    <>
      {/* display: contents – trägt nur die Richtung für die Screen-Einblendung (motion-app.css) */}
      <div className="app" data-dir={dir}>
        {screen}
      </div>
      {cameraOverlay}
    </>
  );
}
