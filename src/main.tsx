import { StrictMode } from 'react';
import { createRoot } from 'react-dom/client';
import '@fontsource/nunito/latin-700.css';
import '@fontsource/nunito/latin-800.css';
import '@fontsource/nunito/latin-900.css';
import './styles.css';
import './motion.css';
import './motion-game.css';
import './motion-setup.css';
import './motion-app.css';
import { App } from './App';
import { registerSW } from 'virtual:pwa-register';
import { isNativeApp } from './native/recorder';

// In der iPhone-App liegen die Dateien schon auf dem Gerät – kein Service Worker nötig
if (!isNativeApp()) registerSW({ immediate: true });

createRoot(document.getElementById('root')!).render(
  <StrictMode>
    <App />
  </StrictMode>,
);
