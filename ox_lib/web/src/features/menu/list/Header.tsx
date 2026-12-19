import { Box, createStyles, Text } from "@mantine/core";
import { leatherPanel, titleText } from "../../../theme/western";
import React from "react";

const useStyles = createStyles((theme) => ({
  container: {
    textAlign: "center",
    ...leatherPanel,
    borderTopLeftRadius: theme.radius.md,
    borderTopRightRadius: theme.radius.md,
    height: 60,
    width: 384,
    display: "flex",
    justifyContent: "center",
    alignItems: "center",
  },
  heading: {
    ...titleText,
    fontSize: 24,
    fontWeight: 400,
  },
}));

const Header: React.FC<{ title: string }> = ({ title }) => {
  const { classes } = useStyles();

  return (
    <Box className={classes.container}>
      <Text className={classes.heading}>{title}</Text>
    </Box>
  );
};

export default React.memo(Header);
