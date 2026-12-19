import { Checkbox, createStyles } from "@mantine/core";
import { colours } from "../../../theme/western";

const useStyles = createStyles((theme) => ({
  root: {
    display: "flex",
    alignItems: "center",
  },
  input: {
    backgroundColor: colours.paperLight,
    borderColor: colours.inkFaded,
    "&:checked": { backgroundColor: colours.leather, borderColor: colours.leatherDark },
  },
  inner: {
    "> svg > path": {
      fill: colours.brassLight,
    },
  },
}));

const CustomCheckbox: React.FC<{ checked: boolean }> = ({ checked }) => {
  const { classes } = useStyles();
  return (
    <Checkbox
      checked={checked}
      size="md"
      classNames={{ root: classes.root, input: classes.input, inner: classes.inner }}
    />
  );
};

export default CustomCheckbox;
