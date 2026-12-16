import { useCallback, useEffect, useRef, useState } from 'react';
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

export function App() {
  const [roster, setRoster] = useState<Roster>(loadRoster);
  const [menu, setMenu] = useState<MenuScreen>('start');
  const [session, setSession] = useState<Session | null>(null);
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
    // Voreinstellung gilt nur für eine Runde
    if (roster.preset.active) setRoster({ ...roster, preset: { ...roster.preset, active: false } });
    setSaved(null);
    setSession({ store: createStore(state), screen: 'deal', dealIndex: 0 });
  };

  const endSession = (to: MenuScreen) => {
    clearSession();
    setSession(null);
    setSaved(null);
    setMenu(to);
  };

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
            onDone={() => setSession({ ...session, screen: 'ready' })}
            onAbort={() => endSession('setup')}
          />
        );
      }
      if (session.screen === 'ready') {
        return (
          <ReadyScreen
            onStart={() => setSession({ ...session, screen: 'game' })}
            onBack={() => setSession({ ...session, screen: 'deal' })}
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
      return <SetupScreen roster={roster} setRoster={setRoster} onBack={() => setMenu('start')} onStart={startGame} />;
    }
    if (menu === 'settings') {
      return (
        <SettingsScreen
          settings={roster.settings}
          onChange={(settings) => setRoster({ ...roster, settings })}
          onBack={() => setMenu('start')}
        />
      );
    }
    return (
      <StartScreen
        roster={roster}
        setRoster={setRoster}
        onPlayers={() => setMenu('setup')}
        onSettings={() => setMenu('settings')}
        onStart={startGame}
        resume={!!saved}
        onResume={() => {
          setSession(saved);
          setSaved(null);
        }}
        onDiscardResume={() => {
          clearSession();
          setSaved(null);
        }}
      />
    );
  })();

  return (
    <>
      {screen}
      {cameraOverlay}
    </>
  );
}
