import React from 'react';
import ReactDOM from 'react-dom';
import '@fontsource/rye/400';
import '@fontsource/im-fell-english/400';
import '@fontsource/im-fell-english/400-italic';
import './index.css';
import App from './App';
import { debugData } from './utils/debugData';
import { MantineProvider } from '@mantine/core';
import { customTheme } from './theme';
import { isEnvBrowser } from './utils/misc';
import { StoreState } from './store';
import { HashRouter } from 'react-router-dom';
import { ModalsProvider } from '@mantine/modals';
import { DoorColumn } from './store/doors';

debugData<DoorColumn[]>([
  {
    action: 'updateDoorData',
    data: [
      {
        name: 'Valentine – Sheriffbüro',
        passcode: 'Hufeisen',
        autolock: 300,
        id: 0,
        zone: '-276, 805',
        characters: ['12', '57'],
        groups: {
          ['sheriff']: 0,
          ['marshal']: 1,
        },
        items: [{ name: 'key_sheriff', metadata: 'valentine', remove: false }],
        lockpickDifficulty: [],
        doorHash: 1988748538,
        lockSound: null,
        unlockSound: null,
        maxDistance: 15.2,
        state: true,
        doors: true,
        auto: true,
        lockpick: true,
        hideUi: true,
        doorRate: null,
        holdOpen: true,
      },
    ],
  },
]);

debugData(
  [
    {
      action: 'updateDoorData',
      data: {
        [0]: {
          name: 'Rhodes – Gemischtwarenladen',
          passcode: '',
          autolock: 300,
          id: 2,
          zone: '1328, -1293',
          characters: [],
          groups: {
            ['store']: 0,
          },
          items: [],
          lockSound: null,
          unlockSound: null,
          maxDistance: 15.2,
          state: true,
          doors: true,
          auto: true,
          lockpick: true,
          hideUi: true,
          doorRate: null,
          holdOpen: true,
        },
      },
    },
  ],
  3000
);

debugData(
  [
    {
      action: 'setVisible',
      data: undefined,
    },
  ],
  2000
);

debugData<string[]>([
  {
    action: 'setSoundFiles',
    data: ['button-remote', 'door-bolt-4', 'metal-locker', 'metallic-creak'],
  },
]);

if (isEnvBrowser()) {
  const root = document.getElementById('root');

  // neutral backdrop for the browser preview (no game screenshots)
  root!.style.background = 'radial-gradient(ellipse at 50% 35%, #6b5a46 0%, #3b2f24 55%, #1d1610 100%)';
}

ReactDOM.render(
  <React.StrictMode>
    <MantineProvider withNormalizeCSS withGlobalStyles theme={customTheme}>
      <ModalsProvider modalProps={{ transition: 'slide-up' }}>
        <HashRouter>
          <App />
        </HashRouter>
      </ModalsProvider>
    </MantineProvider>
  </React.StrictMode>,
  document.getElementById('root')
);
