import type { CapacitorConfig } from '@capacitor/cli';

const config: CapacitorConfig = {
  appId: 'app.werwolf.erzaehler',
  appName: 'Werwölfe',
  webDir: 'dist',
  ios: {
    contentInset: 'never',
    backgroundColor: '#0b3341',
  },
};

export default config;
