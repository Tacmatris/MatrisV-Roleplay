// 1889 frontier look shared with the RedM ports of ox_inventory and ox_lib.
// Original design: saddle leather, aged paper and brass, drawn with CSS only (no game assets).
import type { CSSObject } from "@mantine/core";

export const colours = {
  leather: "#2e2017",
  leatherLight: "#45301f",
  leatherDark: "#1a120c",
  paper: "#e6d6b0",
  paperLight: "#f1e6c8",
  paperDark: "#cdb68a",
  paperShade: "#a88d5f",
  ink: "#2b1d12",
  inkSoft: "#5b4531",
  inkFaded: "#7d6648",
  brass: "#b48a4a",
  brassLight: "#dcb874",
  brassDark: "#7a5a2a",
  oxblood: "#7d2c20",
  sage: "#4f6b34",
};

export const fonts = {
  title: "'Rye', Georgia, serif",
  body: "'IM Fell English', Georgia, 'Times New Roman', serif",
};

export const leather: CSSObject = {
  backgroundColor: colours.leather,
  backgroundImage: [
    "radial-gradient(ellipse at 30% 20%, rgba(255, 220, 170, 0.07), transparent 60%)",
    "radial-gradient(ellipse at 80% 90%, rgba(0, 0, 0, 0.35), transparent 55%)",
    "repeating-linear-gradient(115deg, rgba(255, 255, 255, 0.012) 0 2px, rgba(0, 0, 0, 0.03) 2px 4px)",
  ].join(", "),
  color: colours.paperLight,
};

/** Leather panel with a brass edge and a stitched seam. */
export const leatherPanel: CSSObject = {
  ...leather,
  border: `1px solid ${colours.brassDark}`,
  outline: "1px dashed rgba(220, 184, 116, 0.35)",
  outlineOffset: -5,
  boxShadow: "0 4px 14px rgba(0, 0, 0, 0.55), inset 0 0 18px rgba(0, 0, 0, 0.45)",
};

export const paper: CSSObject = {
  backgroundColor: colours.paper,
  backgroundImage: [
    "radial-gradient(ellipse at 50% 40%, rgba(255, 250, 230, 0.55), transparent 70%)",
    "repeating-linear-gradient(0deg, rgba(120, 90, 40, 0.035) 0 1px, transparent 1px 3px)",
  ].join(", "),
  color: colours.ink,
};

/** Paper card with a dark leather edge, as used for notices. */
export const paperCard: CSSObject = {
  ...paper,
  border: `1px solid ${colours.paperShade}`,
  boxShadow: `0 0 0 2px ${colours.leatherDark}, 0 4px 12px rgba(0, 0, 0, 0.55), inset 0 0 14px rgba(120, 85, 40, 0.25)`,
};

export const brassPlate: CSSObject = {
  background: `linear-gradient(180deg, ${colours.brassLight} 0%, ${colours.brass} 45%, ${colours.brassDark} 100%)`,
  color: colours.leatherDark,
  border: `1px solid ${colours.brassDark}`,
  boxShadow:
    "inset 0 1px 0 rgba(255, 240, 200, 0.55), inset 0 -1px 0 rgba(0, 0, 0, 0.35), 0 2px 5px rgba(0, 0, 0, 0.5)",
  textShadow: "0 1px 0 rgba(255, 235, 190, 0.45)",
};

export const titleText: CSSObject = {
  fontFamily: fonts.title,
  color: colours.brassLight,
  letterSpacing: "0.04em",
  textShadow: "0 1px 0 rgba(0, 0, 0, 0.6)",
};
