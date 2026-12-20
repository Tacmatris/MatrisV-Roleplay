import { SimpleGrid } from '@mantine/core';
import { useSetters, useStore } from '../../../../../store';
import TooltipSwitch from './TooltipSwitch';

const Switches: React.FC = () => {
  // const checkboxes = useStore((state) => {locked: state.state,});
  const locked = useStore((state) => state.state);
  const double = useStore((state) => state.doors);
  const automatic = useStore((state) => state.auto);
  const lockpick = useStore((state) => state.lockpick);
  const hideUi = useStore((state) => state.hideUi);
  const holdOpen = useStore((state) => state.holdOpen);

  const toggleCheckbox = useSetters((setter) => setter.toggleCheckbox);

  return (
    <>
      <SimpleGrid cols={2} pt={16}>
        <TooltipSwitch
          label="Verschlossen"
          infoCircle="Legt fest, ob die Tür beim Serverstart verschlossen ist"
          value={locked || false}
          toggle={() => toggleCheckbox('state')}
        />
        <TooltipSwitch
          label="Doppeltür"
          infoCircle="Aktivieren, wenn es eine zweiflügelige Tür ist. Beim Anlegen werden dann beide Flügel nacheinander gewählt"
          value={double || false}
          toggle={() => toggleCheckbox('doors')}
        />
        <TooltipSwitch
          label="Selbstschließend"
          infoCircle="Aktivieren, wenn sich die Tür selbst bewegt (Tore, Schranken usw.)"
          value={automatic || false}
          toggle={() => toggleCheckbox('auto')}
        />
        <TooltipSwitch
          label="Aufbrechbar"
          infoCircle="Die Tür kann mit einem Dietrich aufgebrochen werden. Die Schwierigkeit lässt sich im Reiter Dietrich festlegen, sonst gilt die Vorgabe aus der config.lua"
          value={lockpick || false}
          toggle={() => toggleCheckbox('lockpick')}
        />
        <TooltipSwitch
          label="Hinweis ausblenden"
          infoCircle="Blendet den Hinweis zum Auf- und Zuschließen für diese Tür aus"
          value={hideUi || false}
          toggle={() => toggleCheckbox('hideUi')}
        />
        <TooltipSwitch
          label="Offen halten"
          infoCircle="Die Tür bleibt offen stehen, solange sie aufgeschlossen ist"
          value={holdOpen || false}
          toggle={() => toggleCheckbox('holdOpen')}
        />
      </SimpleGrid>
    </>
  );
};

export default Switches;
