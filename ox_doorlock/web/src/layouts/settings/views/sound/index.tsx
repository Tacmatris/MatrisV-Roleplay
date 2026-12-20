import { Stack, Select } from '@mantine/core';
import { useSetters, useStore } from '../../../../store';

const Sound: React.FC = () => {
  const sounds = useSetters((state) => state.sounds);
  const lockSound = useStore((state) => state.lockSound);
  const unlockSound = useStore((state) => state.unlockSound);
  const setLockSound = useSetters((setter) => setter.setLockSound);
  const setUnlockSound = useSetters((setter) => setter.setUnlockSound);

  return (
    <Stack>
      <Select
        data={sounds}
        label="Geräusch beim Verschließen"
        value={lockSound || ''}
        searchable
        clearable
        nothingFound="Kein solches Geräusch"
        onChange={(e) => setLockSound(e)}
      />
      <Select
        data={sounds}
        label="Geräusch beim Aufschließen"
        value={unlockSound || ''}
        searchable
        clearable
        nothingFound="Kein solches Geräusch"
        onChange={(e) => setUnlockSound(e)}
      />
    </Stack>
  );
};

export default Sound;
