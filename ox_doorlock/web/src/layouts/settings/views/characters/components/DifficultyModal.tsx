import { Button, NumberInput, Select, Stack } from '@mantine/core';
import { useEffect, useMemo, useState } from 'react';
import { useForm } from '@mantine/form';
import { useSetters, useStore } from '../../../../../store';

interface Props {
  selectData: { value: string; label: string }[];
  setModal: React.Dispatch<React.SetStateAction<{ opened: boolean; index: number }>>;
  modal: { opened: boolean; index: number };
}

interface FormProps {
  select: string | null;
  areaSize: number | null;
  speedMultiplier: number | null;
}

const DifficultyModal: React.FC<Props> = ({ selectData, setModal, modal }) => {
  const [select, setSelect] = useState<string | null>(null);
  const lockpickDifficulty = useStore((store) => store.lockpickDifficulty);
  const setLockpickDifficulty = useSetters((setter) => setter.setLockpickDifficulty);

  const lockpickData = useMemo(() => {
    return lockpickDifficulty[modal.index];
  }, [modal, lockpickDifficulty]);

  useEffect(() => setSelect(typeof lockpickData === 'string' ? lockpickData : 'custom'), [lockpickData]);

  const form = useForm<FormProps>({
    initialValues: {
      select,
      areaSize: typeof lockpickData === 'string' ? null : lockpickData.areaSize,
      speedMultiplier: typeof lockpickData === 'string' ? null : lockpickData.speedMultiplier,
    },

    validate: {
      select: (value) => (value === null ? 'Bitte eine Schwierigkeit wählen' : null),
      areaSize: (value, values) => (value === null && values.select === 'custom' ? 'Bitte eine Feldgröße angeben' : null),
      speedMultiplier: (value, values) =>
        value === null && values.select === 'custom' ? 'Bitte einen Tempo-Faktor angeben' : null,
    },
  });

  useEffect(() => form.setFieldValue('select', select), [select]);

  const handleSubmit = (values: FormProps) => {
    setModal((modal) => ({ ...modal, opened: false }));
    const data =
      values.select === 'custom'
        ? { areaSize: values.areaSize, speedMultiplier: values.speedMultiplier }
        : values.select;
    if (!data) return;
    setLockpickDifficulty((prevState) => {
      const array = [...prevState];
      if (!data) return array;
      // @ts-ignore
      array[modal.index] = data;

      return array;
    });
  };

  return (
    <form onSubmit={form.onSubmit((values) => handleSubmit(values))}>
      <Stack>
        <Select
          data={selectData}
          placeholder="Schwierigkeit"
          {...form.getInputProps('select')}
          value={select}
          onChange={setSelect}
          required
        />
        <NumberInput
          label="Feldgröße"
          defaultValue={typeof lockpickData === 'object' ? lockpickData.areaSize : undefined}
          description="Größe des Trefferfelds in Grad"
          disabled={select !== 'custom'}
          max={360}
          hideControls
          required={select === 'custom'}
          {...form.getInputProps('areaSize')}
        />
        <NumberInput
          label="Tempo-Faktor"
          description="Mit diesem Wert wird die Zeigergeschwindigkeit multipliziert"
          disabled={select !== 'custom'}
          defaultValue={typeof lockpickData === 'object' ? lockpickData.speedMultiplier : undefined}
          hideControls
          precision={2}
          required={select === 'custom'}
          {...form.getInputProps('speedMultiplier')}
        />
        <Button type="submit" variant="light">
          Übernehmen
        </Button>
      </Stack>
    </form>
  );
};

export default DifficultyModal;
