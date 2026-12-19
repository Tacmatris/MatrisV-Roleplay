import { MantineThemeOverride, Tuple } from "@mantine/core";
import { colours, fonts, leatherPanel, paper, brassPlate, titleText } from "./western";

type Shades = Tuple<string, 10>;

// Palettes for the 1889 theme. Mantine's built-in names are re-used so that existing
// colour props (e.g. notification icons "red.6", "teal.6") pick up period colours.
const brass: Shades = ["#fbf3e0", "#f3e2b8", "#e9cf91", "#dcb874", "#c9a05a", "#b48a4a", "#9a733b", "#7a5a2a", "#5c431f", "#3f2e15"];
// "dark" is the leather scale: 0 = parchment text ... 9 = darkest leather
const leatherScale: Shades = ["#efe3cc", "#dccbb0", "#bfa98a", "#8f7759", "#5d4530", "#4a3524", "#3a2a1c", "#2e2017", "#22180f", "#170f09"];
const oxblood: Shades = ["#f6e3df", "#e8bfb6", "#d6988b", "#c2705f", "#ad4e3d", "#97392a", "#7d2c20", "#64231a", "#4b1a13", "#33110c"];
const sage: Shades = ["#eef2e6", "#d6e0c4", "#bccc9f", "#a0b67b", "#86a05c", "#6f8a46", "#5a733a", "#4f6b34", "#3c5228", "#2a3a1c"];
const ochre: Shades = ["#fbf1da", "#f3deaa", "#eaca7b", "#e0b553", "#d4a136", "#c08d27", "#a6761f", "#8a6019", "#6d4b13", "#50370d"];
const slate: Shades = ["#e8edf1", "#c9d4dd", "#a8b9c7", "#879eb1", "#6b869c", "#557088", "#455d72", "#384b5c", "#2b3a47", "#1e2932"];
const parchment: Shades = ["#fbf7ee", "#f4ecda", "#ece0c4", "#e6d6b0", "#cdb68a", "#a88d5f", "#7d6648", "#5b4531", "#3e2f21", "#2b1d12"];

export const theme: MantineThemeOverride = {
  colorScheme: "dark",
  fontFamily: fonts.body,
  fontFamilyMonospace: fonts.body,
  headings: { fontFamily: fonts.title, fontWeight: 400 },
  primaryColor: "brass",
  primaryShade: 5,
  radius: { xs: 1, sm: 2, md: 3, lg: 4, xl: 999 },
  shadows: { sm: "1px 1px 3px rgba(0, 0, 0, 0.6)" },
  colors: {
    brass,
    dark: leatherScale,
    red: oxblood,
    teal: sage,
    green: sage,
    yellow: ochre,
    orange: ochre,
    blue: slate,
    gray: parchment,
  },
  globalStyles: () => ({
    body: { fontFamily: fonts.body },
  }),
  components: {
    Button: {
      styles: (_theme, params: { variant?: string; color?: string }) => ({
        root: {
          border: "none",
          fontFamily: fonts.body,
          fontSize: 16,
          fontWeight: 400,
          letterSpacing: "0.04em",
          // primary actions become brass plates, secondary ones leather buttons
          ...((params.variant === "filled" || params.variant === "light") && (!params.color || params.color === "brass")
            ? { ...brassPlate, "&:hover": { ...brassPlate, filter: "brightness(1.08)" } }
            : {}),
          ...(params.variant === "default"
            ? {
                backgroundColor: colours.leatherLight,
                color: colours.paperLight,
                border: `1px solid ${colours.brassDark}`,
                "&:hover": { backgroundColor: "#553b26" },
              }
            : {}),
        },
      }),
    },
    Modal: {
      styles: () => ({
        modal: { ...leatherPanel, padding: "18px 20px !important" },
        title: { ...titleText, fontSize: 20 },
        close: {
          color: colours.brassLight,
          "&:hover": { backgroundColor: "rgba(220, 184, 116, 0.12)" },
        },
        overlay: { backgroundColor: "rgba(10, 6, 3, 0.55)" },
      }),
    },
    Input: {
      styles: () => ({
        input: {
          backgroundColor: "rgba(10, 6, 3, 0.45)",
          borderColor: colours.brassDark,
          color: colours.paperLight,
          fontFamily: fonts.body,
          fontSize: 16,
          "&:focus, &:focus-within": { borderColor: colours.brassLight },
          "&::placeholder": { color: colours.paperShade, fontStyle: "italic" },
        },
      }),
    },
    InputWrapper: {
      styles: () => ({
        label: { color: colours.paperLight, fontSize: 15, marginBottom: 2 },
        description: { color: colours.paperShade, fontStyle: "italic" },
      }),
    },
    Tooltip: {
      styles: () => ({
        tooltip: { ...paper, border: `1px solid ${colours.paperShade}`, fontSize: 14 },
        arrow: { backgroundColor: colours.paper, border: `1px solid ${colours.paperShade}` },
      }),
    },
    HoverCard: {
      styles: () => ({
        dropdown: { ...paper, border: `1px solid ${colours.paperShade}`, fontSize: 14 },
      }),
    },
    Popover: {
      styles: () => ({
        dropdown: { ...paper, border: `1px solid ${colours.paperShade}` },
      }),
    },
    Progress: {
      styles: () => ({
        root: { backgroundColor: colours.leatherDark, border: `1px solid ${colours.brassDark}` },
        bar: { ...brassPlate, boxShadow: "none", border: "none" },
      }),
    },
  },
};
