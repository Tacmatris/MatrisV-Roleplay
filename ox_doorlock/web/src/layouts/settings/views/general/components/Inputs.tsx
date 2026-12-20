import { Grid } from '@mantine/core';
import Input from './Input';
import { useStore, useSetters } from '../../../../../store';

const Inputs: React.FC = () => {
  const doorName = useStore((state) => state.name);
  const passcode = useStore((state) => state.passcode);
  const autolockInterval = useStore((state) => state.autolock);
  const interactDistance = useStore((state) => state.maxDistance);
  const doorRate = useStore((state) => state.doorRate);
  const doorHash = useStore((state) => state.doorHash);
  const double = useStore((state) => state.doors);

  const setDoorName = useSetters((setter) => setter.setName);
  const setPasscode = useSetters((setter) => setter.setPasscode);
  const setAutolockInterval = useSetters((setter) => setter.setAutolock);
  const setInteractDistance = useSetters((setter) => setter.setMaxDistance);
  const setDoorRate = useSetters((setter) => setter.setDoorRate);
  const setDoorHash = useSetters((setter) => setter.setDoorHash);

  return (
    <>
      <Grid columns={2} sx={{ fontSize: 16 }}>
        <Input label="Name der Tür" type="text" value={doorName || ''} setValue={(value: string) => setDoorName(value)} />
        <Input
          label="Zugangscode"
          type="text"
          value={passcode || ''}
          setValue={(value: string) => setPasscode(value)}
          infoCircle="Optional. Wer die Tür benutzen darf, muss zusätzlich diesen Code eingeben"
        />
        <Input
          label="Automatisch verschließen"
          type="number"
          value={autolockInterval || 0}
          setValue={(value: number) => setAutolockInterval(value)}
          infoCircle="Zeit in Sekunden, nach der die Tür von selbst wieder verschlossen wird (0 = nie)"
        />
        <Input
          label="Reichweite"
          type="number"
          value={interactDistance || 0}
          setValue={(value: number) => setInteractDistance(value)}
          infoCircle="Entfernung in Metern, aus der die Tür bedient werden kann"
        />
        <Input
          label="Tempo"
          type="number"
          value={doorRate || 0}
          setValue={(value: number) => setDoorRate(value)}
          infoCircle="Geschwindigkeit, mit der sich eine selbstschließende Tür bewegt"
        />
        <Input
          label="RDR3-Tür-ID"
          type="text"
          value={double ? '' : doorHash?.toString() || ''}
          disabled={!!double}
          placeholder={double ? 'je Flügel automatisch' : 'automatisch'}
          setValue={(value: string) => setDoorHash(value.replace(/[^0-9]/g, ''))}
          infoCircle="Wird beim Anlegen aus data/doorhashes.lua ermittelt. Nur ausfüllen, wenn keine ID gefunden wird. Ohne ID wird die Tür beim Verschließen nur eingefroren"
        />
      </Grid>
    </>
  );
};

export default Inputs;
