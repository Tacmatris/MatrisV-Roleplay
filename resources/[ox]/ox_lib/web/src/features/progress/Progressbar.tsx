import React from "react";
import { colours, fonts, leatherPanel } from "../../theme/western";
import { Box, createStyles, Text } from "@mantine/core";
import { useNuiEvent } from "../../hooks/useNuiEvent";
import { fetchNui } from "../../utils/fetchNui";
import ScaleFade from "../../transitions/ScaleFade";
import type { ProgressbarProps } from "../../typings";

const useStyles = createStyles((theme) => ({
  container: {
    ...leatherPanel,
    outlineOffset: -4,
    width: 350,
    height: 45,
    borderRadius: theme.radius.sm,
    overflow: "hidden",
  },
  wrapper: {
    width: "100%",
    height: "20%",
    display: "flex",
    alignItems: "center",
    justifyContent: "center",
    bottom: 0,
    position: "absolute",
  },
  bar: {
    height: "100%",
    background: `linear-gradient(180deg, ${theme.colors[theme.primaryColor][3]} 0%, ${theme.colors[theme.primaryColor][theme.fn.primaryShade()]} 50%, ${theme.colors[theme.primaryColor][7]} 100%)`,
    boxShadow: "inset 0 1px 0 rgba(255, 240, 200, 0.45)",
  },
  labelWrapper: {
    position: "absolute",
    display: "flex",
    width: 350,
    height: 45,
    alignItems: "center",
    justifyContent: "center",
  },
  label: {
    maxWidth: 350,
    padding: 8,
    textOverflow: "ellipsis",
    overflow: "hidden",
    whiteSpace: "nowrap",
    fontSize: 18,
    fontFamily: fonts.title,
    letterSpacing: "0.04em",
    color: colours.paperLight,
    textShadow: "0 1px 2px rgba(0, 0, 0, 0.9), 0 0 6px rgba(0, 0, 0, 0.6)",
  },
}));

const Progressbar: React.FC = () => {
  const { classes } = useStyles();
  const [visible, setVisible] = React.useState(false);
  const [label, setLabel] = React.useState("");
  const [duration, setDuration] = React.useState(0);

  useNuiEvent("progressCancel", () => setVisible(false));

  useNuiEvent<ProgressbarProps>("progress", (data) => {
    setVisible(true);
    setLabel(data.label);
    setDuration(data.duration);
  });

  return (
    <>
      <Box className={classes.wrapper}>
        <ScaleFade visible={visible} onExitComplete={() => fetchNui("progressComplete")}>
          <Box className={classes.container}>
            <Box
              className={classes.bar}
              onAnimationEnd={() => setVisible(false)}
              sx={{
                animation: "progress-bar linear",
                animationDuration: `${duration}ms`,
              }}
            >
              <Box className={classes.labelWrapper}>
                <Text className={classes.label}>{label}</Text>
              </Box>
            </Box>
          </Box>
        </ScaleFade>
      </Box>
    </>
  );
};

export default Progressbar;
