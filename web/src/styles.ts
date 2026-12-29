import * as stylex from "@stylexjs/stylex";

const mobile = "@media (max-width: 720px)";
const compactMobile = "@media (max-width: 380px)";
const dark = "@media (prefers-color-scheme: dark)";
const desktopMotion =
  "@media (prefers-reduced-motion: no-preference) and (min-width: 721px)";

const flatten = stylex.keyframes({
  from: {
    transform: "translateY(-26px) perspective(1350px) rotateX(18deg) scale(0.965)",
  },
  to: {
    transform: "none",
  },
});

export const marker = stylex.defaultMarker();

export const styles = stylex.create({
  root: {
    position: "relative",
    minHeight: "100vh",
    width: "100%",
    overflowX: "clip",
    isolation: "isolate",
    color: {
      default: "#121524",
      [dark]: "#f4f6ff",
    },
    backgroundImage: {
      default: "linear-gradient(#ffffff 940px, #f7f9fe)",
      [dark]: "linear-gradient(#090c17 940px, #0e1222)",
    },
    fontFamily:
      '-apple-system, BlinkMacSystemFont, "SF Pro Display", "SF Pro Text", "Helvetica Neue", system-ui, sans-serif',
    fontSize: "16px",
    lineHeight: 1.5,
  },
  sky: {
    position: "absolute",
    inset: "0 0 auto",
    height: "1100px",
    zIndex: -1,
    pointerEvents: "none",
    backgroundImage: {
      default: `linear-gradient(transparent 64%, #ffffff),
      radial-gradient(ellipse 74% 48% at 105% 88%, #2548d8 14%, #5277c3 52%, #b8d8ff 78%, transparent 80%),
      radial-gradient(ellipse 92% 55% at -14% 90%, #1746b8, #3b82f6 56%, #7ebae4 80%, #dff4ff 90%, transparent 91%),
      radial-gradient(ellipse 75% 52% at 92% 70%, #5b63f5 46%, #a8c7ff 74%, #e8f2ff 86%, transparent 88%),
      radial-gradient(ellipse at 48% 6%, #ffffff 8%, #eef5ff 36%, #b5d4ff 64%, #73a6f8)`,
      [dark]: `linear-gradient(transparent 64%, #090c17),
      radial-gradient(ellipse 48% 28% at 50% 40%, #090c17aa 28%, transparent 100%),
      radial-gradient(ellipse 74% 48% at 105% 88%, #10205c 14%, #2c4ba8 52%, #6899ff 78%, transparent 80%),
      radial-gradient(ellipse 92% 55% at -14% 90%, #0d1d4d, #1c53b8 56%, #3f8ce8 80%, #7cc4ff 90%, transparent 91%),
      radial-gradient(ellipse 75% 52% at 92% 70%, #2d268a 46%, #4552a8 74%, #5277c3 86%, transparent 88%),
      radial-gradient(ellipse at 48% 6%, #090c17 6%, #101730 34%, #1e3166 64%, #3557a8)`,
    },
  },
  link: {
    textDecoration: "none",
    color: "inherit",
  },
  header: {
    display: "flex",
    alignItems: "center",
    justifyContent: "space-between",
    flexWrap: {
      default: "nowrap",
      [mobile]: "wrap",
    },
    gap: {
      default: "16px",
      [mobile]: "10px",
      [compactMobile]: "8px",
    },
    width: "100%",
    maxWidth: "1120px",
    margin: "0 auto",
    padding: {
      default: "24px",
      [mobile]: "16px",
      [compactMobile]: "14px 12px",
    },
    boxSizing: "border-box",
  },
  brand: {
    display: "inline-flex",
    alignItems: "center",
    gap: {
      default: "10px",
      [mobile]: "8px",
      [compactMobile]: "6px",
    },
    fontWeight: 700,
    fontSize: {
      default: "20px",
      [mobile]: "16.5px",
      [compactMobile]: "15px",
    },
    letterSpacing: "-0.04em",
    whiteSpace: "nowrap",
    flexShrink: 0,
  },
  brandIcon: {
    width: {
      default: "36px",
      [mobile]: "30px",
      [compactMobile]: "26px",
    },
    height: {
      default: "36px",
      [mobile]: "30px",
      [compactMobile]: "26px",
    },
    borderRadius: {
      default: "9px",
      [mobile]: "8px",
    },
    display: "block",
    flexShrink: 0,
    filter: "drop-shadow(0 4px 10px rgba(20, 42, 110, 0.22))",
  },
  nav: {
    display: "flex",
    alignItems: "center",
    justifyContent: {
      default: "flex-start",
      [mobile]: "flex-end",
    },
    flexWrap: "wrap",
    gap: {
      default: "26px",
      [mobile]: "12px",
      [compactMobile]: "9px",
    },
    fontSize: {
      default: "14px",
      [mobile]: "13.5px",
      [compactMobile]: "12.5px",
    },
    fontWeight: 500,
    minWidth: 0,
    maxWidth: "100%",
  },
  navLink: {
    whiteSpace: "nowrap",
    textDecoration: {
      default: "none",
      ":hover": "underline",
    },
  },
  navLinkActive: {
    color: {
      default: "#1d4ed8",
      [dark]: "#7ebae4",
    },
    fontWeight: 650,
  },
  navLinkMobileHide: {
    display: {
      default: "inline",
      [mobile]: "none",
    },
  },
  hero: {
    textAlign: "center",
    maxWidth: "820px",
    margin: "0 auto",
    padding: {
      default: "44px 20px 44px",
      [mobile]: "28px 16px 36px",
    },
    boxSizing: "border-box",
  },
  title: {
    margin: "0",
    fontSize: "clamp(36px, 7.2vw, 90px)",
    lineHeight: 0.96,
    letterSpacing: "-0.055em",
    fontWeight: 700,
  },
  intro: {
    margin: "22px auto 28px",
    maxWidth: "600px",
    fontSize: "clamp(16px, 1.55vw, 20px)",
    lineHeight: 1.5,
    letterSpacing: "-0.02em",
    color: {
      default: "#3d455e",
      [dark]: "#c4cde6",
    },
  },
  heroActions: {
    display: "flex",
    flexDirection: "column",
    alignItems: "center",
    gap: "12px",
  },
  heroActionRow: {
    display: "flex",
    flexWrap: "wrap",
    alignItems: "center",
    justifyContent: "center",
    gap: "12px",
    maxWidth: "100%",
  },
  primaryDownloadPill: {
    display: "inline-flex",
    alignItems: "center",
    justifyContent: "center",
    gap: "10px",
    minHeight: "52px",
    maxWidth: "100%",
    padding: "0 22px",
    borderRadius: "999px",
    fontSize: "15px",
    fontWeight: 600,
    color: "#ffffff",
    backgroundImage: {
      default: "linear-gradient(180deg, #3b82f6 0%, #2563eb 100%)",
      ":hover": "linear-gradient(180deg, #2563eb 0%, #1d4ed8 100%)",
    },
    borderWidth: 1,
    borderStyle: "solid",
    borderColor: "rgba(255, 255, 255, 0.24)",
    boxShadow: "0 10px 26px rgba(37, 99, 235, 0.34), inset 0 1px 0 rgba(255, 255, 255, 0.28)",
    boxSizing: "border-box",
    transition: "transform 140ms ease, box-shadow 140ms ease",
  },
  downloadBadge: {
    fontFamily:
      'ui-monospace, SFMono-Regular, Menlo, Monaco, Consolas, "Liberation Mono", monospace',
    fontSize: "12px",
    fontWeight: 600,
    padding: "3px 8px",
    borderRadius: "999px",
    backgroundColor: "rgba(255, 255, 255, 0.18)",
    color: "#ffffff",
    letterSpacing: "0.01em",
  },
  clankerSubtext: {
    display: "inline-flex",
    flexWrap: "wrap",
    alignItems: "center",
    justifyContent: "center",
    gap: "8px",
    margin: "4px 0 0",
    maxWidth: "100%",
    fontSize: "13.5px",
    color: {
      default: "#4a536e",
      [dark]: "#b8c4e0",
    },
  },
  clankerCopyBtn: {
    appearance: "none",
    display: "inline-flex",
    alignItems: "center",
    gap: "5px",
    cursor: "pointer",
    fontFamily: "inherit",
    fontSize: "12.5px",
    fontWeight: 600,
    padding: "4px 10px",
    borderRadius: "999px",
    color: {
      default: "#1e293b",
      [dark]: "#e2e8f0",
    },
    backgroundColor: {
      default: "rgba(255, 255, 255, 0.72)",
      [dark]: "rgba(30, 41, 74, 0.78)",
      ":hover": {
        default: "rgba(255, 255, 255, 0.96)",
        [dark]: "rgba(44, 58, 98, 0.95)",
      },
    },
    borderWidth: 1,
    borderStyle: "solid",
    borderColor: {
      default: "rgba(20, 28, 64, 0.14)",
      [dark]: "rgba(160, 195, 255, 0.24)",
    },
    transition: "background-color 140ms ease, color 140ms ease, border-color 140ms ease",
  },
  clankerCopyBtnCopied: {
    color: "#ffffff",
    backgroundColor: {
      default: "#168a4d",
      ":hover": "#168a4d",
    },
    borderColor: "#168a4d",
  },
  heroCommand: {
    display: "inline-flex",
    alignItems: "center",
    gap: "10px",
    minHeight: "52px",
    maxWidth: "min(92vw, 520px)",
    padding: "6px 7px 6px 18px",
    borderRadius: "999px",
    backgroundImage: {
      default: "linear-gradient(#242838, #11131d)",
      [dark]: "linear-gradient(#1a2138, #111528)",
    },
    color: "#f4f7ff",
    borderWidth: 1,
    borderStyle: "solid",
    borderColor: {
      default: "rgba(255, 255, 255, 0.16)",
      [dark]: "rgba(126, 186, 228, 0.3)",
    },
    boxShadow: "0 10px 26px rgba(16, 28, 72, 0.28), inset 0 1px 1px rgba(255, 255, 255, 0.18)",
    boxSizing: "border-box",
  },
  heroCode: {
    fontFamily:
      'ui-monospace, SFMono-Regular, Menlo, Monaco, Consolas, "Liberation Mono", monospace',
    fontSize: {
      default: "13.5px",
      [mobile]: "12px",
    },
    whiteSpace: "nowrap",
    overflow: "hidden",
    textOverflow: "ellipsis",
  },
  copyPill: {
    appearance: "none",
    borderStyle: "none",
    cursor: "pointer",
    fontFamily: "inherit",
    fontSize: "13px",
    fontWeight: 600,
    padding: "9px 15px",
    borderRadius: "999px",
    flexShrink: 0,
    color: "#ffffff",
    backgroundColor: {
      default: "#2563eb",
      ":hover": "#1d4ed8",
    },
    transition: "background-color 140ms ease, transform 140ms ease",
  },
  copyPillCopied: {
    backgroundColor: {
      default: "#168a4d",
      ":hover": "#168a4d",
    },
  },
  secondaryPill: {
    display: "inline-flex",
    alignItems: "center",
    justifyContent: "center",
    gap: "8px",
    minHeight: "52px",
    maxWidth: "100%",
    padding: "0 20px",
    borderRadius: "999px",
    fontSize: "14px",
    fontWeight: 600,
    color: {
      default: "#14182b",
      [dark]: "#eef2ff",
    },
    backgroundColor: {
      default: "rgba(255, 255, 255, 0.78)",
      [dark]: "rgba(24, 32, 58, 0.8)",
      ":hover": {
        default: "rgba(255, 255, 255, 0.96)",
        [dark]: "rgba(33, 44, 78, 0.95)",
      },
    },
    borderWidth: 1,
    borderStyle: "solid",
    borderColor: {
      default: "rgba(20, 28, 64, 0.12)",
      [dark]: "rgba(160, 195, 255, 0.22)",
    },
    backdropFilter: "blur(16px)",
    boxShadow: "0 6px 20px rgba(15, 23, 42, 0.08)",
    boxSizing: "border-box",
  },

  /* Native macOS window preview */
  window: {
    transformOrigin: "center 75%",
    animationName: {
      default: "none",
      [desktopMotion]: { "@supports (animation-timeline: scroll())": flatten },
    },
    animationTimeline: "scroll(root block)",
    animationRangeEnd: "min(34vh, 340px)",
    animationTimingFunction: "linear",
    animationFillMode: "both",

    position: "relative",
    width: "min(980px, 94%)",
    margin: "0 auto",
    borderRadius: {
      default: "20px",
      [mobile]: "16px",
    },
    overflow: "hidden",
    display: "block",
    boxShadow: "0 34px 70px -16px rgba(12, 22, 60, 0.56), 0 0 0 1px rgba(0, 0, 0, 0.2)",
  },
  windowImage: {
    display: "block",
    width: "100%",
    height: "auto",
  },

  section: {
    width: "min(980px, 92%)",
    margin: {
      default: "100px auto 0",
      [mobile]: "72px auto 0",
    },
    boxSizing: "border-box",
  },
  sectionHead: {
    textAlign: "center",
    marginBottom: "34px",
  },
  heading: {
    margin: "0 0 10px",
    fontSize: "clamp(30px, 4.8vw, 46px)",
    lineHeight: 1.06,
    letterSpacing: "-0.05em",
    fontWeight: 700,
    color: {
      default: "#121524",
      [dark]: "#f4f6ff",
    },
  },
  sectionSub: {
    margin: "0 auto",
    maxWidth: "600px",
    fontSize: "16px",
    lineHeight: 1.55,
    color: {
      default: "#4c546e",
      [dark]: "#aeb8d6",
    },
  },

  /* Feature Prose Grid (plain typography, no boxes or icons) */
  featureTextGrid: {
    display: "grid",
    gridTemplateColumns: {
      default: "repeat(2, minmax(0, 1fr))",
      [mobile]: "minmax(0, 1fr)",
    },
    columnGap: "44px",
    rowGap: {
      default: "32px",
      [mobile]: "24px",
    },
    maxWidth: "860px",
    margin: "0 auto",
  },
  featureTextItem: {
    display: "flex",
    flexDirection: "column",
    gap: "6px",
    minWidth: 0,
  },
  featureTextTitle: {
    margin: "0",
    fontSize: "17px",
    fontWeight: 650,
    letterSpacing: "-0.02em",
    color: {
      default: "#121524",
      [dark]: "#f4f6ff",
    },
  },
  featureTextBody: {
    margin: "0",
    fontSize: "15px",
    lineHeight: 1.6,
    color: {
      default: "#4c546e",
      [dark]: "#aeb8d6",
    },
  },

  /* Two-Column Card Grid */
  twoColGrid: {
    display: "grid",
    gridTemplateColumns: {
      default: "repeat(2, minmax(0, 1fr))",
      [mobile]: "minmax(0, 1fr)",
    },
    gap: "16px",
  },
  card: {
    display: "flex",
    flexDirection: "column",
    gap: "14px",
    minWidth: 0,
    width: "100%",
    padding: {
      default: "24px",
      [mobile]: "18px 16px",
    },
    borderRadius: {
      default: "20px",
      [mobile]: "18px",
    },
    backgroundColor: {
      default: "#ffffff",
      [dark]: "#14192a",
    },
    borderWidth: 1,
    borderStyle: "solid",
    borderColor: {
      default: "#e2e6f2",
      [dark]: "#242c47",
    },
    boxShadow: {
      default: "0 12px 30px -20px rgba(20, 28, 72, 0.22)",
      [dark]: "0 14px 34px -18px rgba(0, 0, 0, 0.7)",
    },
    boxSizing: "border-box",
  },
  cardHeader: {
    display: "flex",
    alignItems: "center",
    justifyContent: "space-between",
    flexWrap: "wrap",
    gap: "10px 12px",
  },
  cardTitleGroup: {
    display: "flex",
    alignItems: "center",
    gap: "12px",
    minWidth: 0,
    flexGrow: 1,
  },
  cardIcon: {
    display: "inline-flex",
    alignItems: "center",
    justifyContent: "center",
    width: "40px",
    height: "40px",
    borderRadius: "12px",
    backgroundColor: {
      default: "#eef3ff",
      [dark]: "#1e2a4a",
    },
    color: {
      default: "#1d4ed8",
      [dark]: "#7ebae4",
    },
    flexShrink: 0,
  },
  cardTitle: {
    margin: "0",
    fontSize: "17px",
    fontWeight: 650,
    letterSpacing: "-0.02em",
  },
  cardMeta: {
    margin: "2px 0 0",
    fontSize: "13px",
    color: {
      default: "#565f7a",
      [dark]: "#9faac9",
    },
  },
  cardBody: {
    margin: "0",
    fontSize: "14.5px",
    lineHeight: 1.6,
    color: {
      default: "#48506b",
      [dark]: "#b4bdd8",
    },
  },
  pillTag: {
    display: "inline-flex",
    alignItems: "center",
    padding: "4px 10px",
    borderRadius: "999px",
    fontSize: "11px",
    fontWeight: 650,
    backgroundColor: {
      default: "#e8f0ff",
      [dark]: "#1d315e",
    },
    color: {
      default: "#1d4ed8",
      [dark]: "#9cc3ff",
    },
    flexShrink: 0,
  },

  /* Protocol Link Builder */
  protocolWrap: {
    display: "grid",
    gridTemplateColumns: {
      default: "repeat(2, minmax(0, 1fr))",
      [mobile]: "minmax(0, 1fr)",
    },
    gap: {
      default: "22px",
      [mobile]: "18px",
    },
    width: "100%",
    minWidth: 0,
    padding: {
      default: "26px",
      [mobile]: "18px 16px",
    },
    borderRadius: {
      default: "22px",
      [mobile]: "18px",
    },
    backgroundColor: {
      default: "#ffffff",
      [dark]: "#14192a",
    },
    borderWidth: 1,
    borderStyle: "solid",
    borderColor: {
      default: "#e2e6f2",
      [dark]: "#242c47",
    },
    boxShadow: {
      default: "0 16px 38px -22px rgba(20, 28, 72, 0.22)",
      [dark]: "0 16px 40px -18px rgba(0, 0, 0, 0.72)",
    },
    boxSizing: "border-box",
  },
  protocolCol: {
    display: "flex",
    flexDirection: "column",
    gap: "14px",
    minWidth: 0,
  },
  modeRow: {
    display: "inline-flex",
    flexWrap: "wrap",
    maxWidth: "100%",
    padding: "4px",
    borderRadius: "11px",
    backgroundColor: {
      default: "#f1f4fc",
      [dark]: "#0d111f",
    },
    gap: "4px",
    alignSelf: "flex-start",
    boxSizing: "border-box",
  },
  modeBtn: {
    appearance: "none",
    borderStyle: "none",
    cursor: "pointer",
    fontFamily: "inherit",
    padding: {
      default: "6px 12px",
      [mobile]: "6px 10px",
    },
    borderRadius: "8px",
    fontSize: {
      default: "13px",
      [mobile]: "12.5px",
    },
    fontWeight: 600,
    whiteSpace: "nowrap",
    backgroundColor: "transparent",
    color: {
      default: "#4c546e",
      [dark]: "#9faac9",
    },
  },
  modeBtnActive: {
    backgroundColor: {
      default: "#ffffff",
      [dark]: "#1f2947",
    },
    color: {
      default: "#121524",
      [dark]: "#ffffff",
    },
    boxShadow: "0 2px 6px rgba(15, 23, 42, 0.1)",
  },
  fieldLabel: {
    display: "flex",
    flexDirection: "column",
    gap: "6px",
    fontSize: "13px",
    fontWeight: 600,
    color: {
      default: "#2c334a",
      [dark]: "#cfd7ee",
    },
  },
  fieldInput: {
    width: "100%",
    padding: "10px 12px",
    borderRadius: "10px",
    borderWidth: 1,
    borderStyle: "solid",
    borderColor: {
      default: "#d7dceb",
      [dark]: "#2a3454",
    },
    backgroundColor: {
      default: "#f8faff",
      [dark]: "#0d111f",
    },
    color: {
      default: "#121524",
      [dark]: "#f4f6ff",
    },
    fontFamily:
      'ui-monospace, SFMono-Regular, Menlo, Monaco, Consolas, "Liberation Mono", monospace',
    fontSize: "13px",
    boxSizing: "border-box",
  },
  previewStage: {
    display: "flex",
    flexDirection: "column",
    alignItems: "flex-start",
    justifyContent: "center",
    gap: "12px",
    minWidth: 0,
    maxWidth: "100%",
    padding: {
      default: "18px",
      [mobile]: "14px",
    },
    borderRadius: "14px",
    backgroundColor: {
      default: "#f4f7ff",
      [dark]: "#0d111f",
    },
    borderWidth: 1,
    borderStyle: "solid",
    borderColor: {
      default: "#dde5f8",
      [dark]: "#222b47",
    },
    boxSizing: "border-box",
  },
  previewLabel: {
    fontSize: "11.5px",
    fontWeight: 650,
    textTransform: "uppercase",
    letterSpacing: "0.06em",
    color: {
      default: "#596485",
      [dark]: "#8f9cc0",
    },
  },
  nixBadgeLink: {
    display: "inline-flex",
    alignItems: "center",
    gap: "9px",
    maxWidth: "100%",
    padding: {
      default: "11px 18px",
      [mobile]: "10px 14px",
    },
    borderRadius: "12px",
    backgroundImage: "linear-gradient(135deg, #007aff, #3b5bfd)",
    color: "#ffffff",
    fontSize: {
      default: "14px",
      [mobile]: "13.5px",
    },
    fontWeight: 600,
    textAlign: "left",
    overflowWrap: "anywhere",
    wordBreak: {
      default: "normal",
      [mobile]: "break-word",
    },
    textDecoration: "none",
    boxShadow: "0 8px 22px rgba(0, 122, 255, 0.34), inset 0 1px 0 rgba(255, 255, 255, 0.3)",
    boxSizing: "border-box",
  },

  /* Command & Code Boxes */
  commandBox: {
    display: "flex",
    alignItems: "center",
    flexWrap: {
      default: "nowrap",
      [mobile]: "wrap",
    },
    gap: "8px",
    width: "100%",
    minWidth: 0,
    maxWidth: "100%",
    padding: "8px 8px 8px 12px",
    borderRadius: "11px",
    backgroundColor: {
      default: "#f3f6fd",
      [dark]: "#0c101d",
    },
    borderWidth: 1,
    borderStyle: "solid",
    borderColor: {
      default: "#dfe5f3",
      [dark]: "#242c47",
    },
    boxSizing: "border-box",
  },
  commandCode: {
    flexGrow: 1,
    flexBasis: {
      default: "auto",
      [mobile]: "0",
    },
    minWidth: 0,
    fontFamily:
      'ui-monospace, SFMono-Regular, Menlo, Monaco, Consolas, "Liberation Mono", monospace',
    fontSize: "12.5px",
    color: {
      default: "#1a2035",
      [dark]: "#e2e8ff",
    },
    overflowX: "auto",
    whiteSpace: {
      default: "nowrap",
      [mobile]: "pre-wrap",
    },
    overflowWrap: "anywhere",
    wordBreak: {
      default: "normal",
      [mobile]: "break-word",
    },
  },
  copyButton: {
    appearance: "none",
    cursor: "pointer",
    fontFamily: "inherit",
    padding: "6px 11px",
    borderRadius: "8px",
    fontSize: "12px",
    fontWeight: 600,
    backgroundColor: {
      default: "#ffffff",
      [dark]: "#1e2640",
      ":hover": {
        default: "#e8eefc",
        [dark]: "#2a3559",
      },
    },
    color: {
      default: "#1d243b",
      [dark]: "#e5ebff",
    },
    borderWidth: 1,
    borderStyle: "solid",
    borderColor: {
      default: "#d5dced",
      [dark]: "#334069",
    },
    flexShrink: 0,
  },
  copyButtonCopied: {
    backgroundColor: {
      default: "#168a4d",
      ":hover": "#168a4d",
    },
    color: "#ffffff",
    borderColor: "transparent",
  },
  codeBlockWrap: {
    position: "relative",
    width: "100%",
    minWidth: 0,
    maxWidth: "100%",
    borderRadius: "12px",
    backgroundColor: "#0e1220",
    borderWidth: 1,
    borderStyle: "solid",
    borderColor: "rgba(126, 186, 228, 0.16)",
    overflow: "hidden",
    boxSizing: "border-box",
  },
  codeBlockHeader: {
    display: "flex",
    alignItems: "center",
    justifyContent: "space-between",
    flexWrap: "wrap",
    gap: "8px",
    padding: "8px 12px",
    borderBottomWidth: 1,
    borderBottomStyle: "solid",
    borderBottomColor: "rgba(255, 255, 255, 0.08)",
    fontSize: "12px",
    color: "#98a6c7",
    fontFamily:
      'ui-monospace, SFMono-Regular, Menlo, Monaco, Consolas, "Liberation Mono", monospace',
  },
  codeBlockPre: {
    margin: "0",
    padding: {
      default: "14px",
      [mobile]: "12px",
    },
    color: "#dce5ff",
    fontSize: {
      default: "12.5px",
      [mobile]: "12px",
    },
    lineHeight: 1.65,
    fontFamily:
      'ui-monospace, SFMono-Regular, Menlo, Monaco, Consolas, "Liberation Mono", monospace',
    maxWidth: "100%",
    boxSizing: "border-box",
    whiteSpace: {
      default: "pre",
      [mobile]: "pre-wrap",
    },
    overflowWrap: "anywhere",
    wordBreak: {
      default: "normal",
      [mobile]: "break-word",
    },
    overflowX: "auto",
  },
  cardActions: {
    display: "flex",
    alignItems: "center",
    flexWrap: "wrap",
    gap: "12px",
    marginTop: "auto",
  },
  cardButton: {
    display: "inline-flex",
    alignItems: "center",
    justifyContent: "center",
    padding: "10px 16px",
    borderRadius: "11px",
    fontSize: "14px",
    fontWeight: 600,
    backgroundImage: {
      default: "linear-gradient(#262b3d, #121521)",
      [dark]: "linear-gradient(#ffffff, #dce5ff)",
      ":hover": {
        default: "linear-gradient(#0b0d14, #0b0d14)",
        [dark]: "linear-gradient(#ffffff, #ffffff)",
      },
    },
    color: {
      default: "#ffffff",
      [dark]: "#101426",
    },
    boxShadow: "0 4px 12px rgba(18, 25, 64, 0.18)",
  },
  cardButtonSecondary: {
    display: "inline-flex",
    alignItems: "center",
    justifyContent: "center",
    padding: "10px 16px",
    borderRadius: "11px",
    fontSize: "14px",
    fontWeight: 600,
    backgroundColor: {
      default: "#eef2fc",
      [dark]: "#1f2742",
      ":hover": {
        default: "#e1e8fa",
        [dark]: "#2b3559",
      },
    },
    color: {
      default: "#161b2e",
      [dark]: "#edf1ff",
    },
  },

  /* FAQ */
  faq: {
    maxWidth: "700px",
    margin: {
      default: "96px auto 64px",
      [mobile]: "72px auto 48px",
    },
    padding: "0 20px",
    lineHeight: 1.65,
    color: {
      default: "#4c546e",
      [dark]: "#b8c2de",
    },
    boxSizing: "border-box",
  },
  details: {
    borderBottomWidth: 1,
    borderBottomStyle: "solid",
    borderBottomColor: {
      default: "#dde2ef",
      [dark]: "#262e4a",
    },
    padding: "18px 0",
  },
  summary: {
    display: "flex",
    alignItems: "center",
    justifyContent: "space-between",
    gap: "14px",
    cursor: "pointer",
    listStyle: "none",
    fontWeight: 600,
    color: {
      default: "#121524",
      [dark]: "#f4f6ff",
    },
    "::after": {
      content: {
        default: '"+"',
        [stylex.when.ancestor(":is([open])")]: '"\u2212"',
      },
      flexShrink: 0,
    },
    marginBottom: {
      default: 0,
      [stylex.when.ancestor(":is([open])")]: "10px",
    },
  },
  inlineCode: {
    fontFamily:
      'ui-monospace, SFMono-Regular, Menlo, Monaco, Consolas, "Liberation Mono", monospace',
    fontSize: "0.9em",
    padding: "2px 6px",
    borderRadius: "6px",
    overflowWrap: "anywhere",
    wordBreak: "break-word",
    backgroundColor: {
      default: "#edf1fb",
      [dark]: "#1c233b",
    },
    color: {
      default: "#1a2547",
      [dark]: "#c9dbff",
    },
  },

  /* Footer */
  footer: {
    display: "flex",
    alignItems: "center",
    flexWrap: "wrap",
    justifyContent: {
      default: "space-between",
      [mobile]: "center",
    },
    gap: {
      default: "16px 26px",
      [mobile]: "12px 18px",
    },
    maxWidth: "1120px",
    margin: "0 auto",
    padding: "28px 24px 40px",
    fontSize: "14px",
    fontWeight: 500,
    boxSizing: "border-box",
  },
  credit: {
    display: "inline-flex",
    alignItems: "center",
    flexWrap: "wrap",
    justifyContent: "center",
    gap: "6px",
    fontWeight: 450,
    color: {
      default: "#565f7a",
      [dark]: "#9faac9",
    },
  },
  authorPill: {
    display: "inline-flex",
    alignItems: "center",
    gap: "6px",
    padding: "3px 9px 3px 3px",
    borderRadius: "999px",
    fontWeight: 550,
    color: {
      default: "#121524",
      [dark]: "#f4f6ff",
    },
    backgroundColor: {
      default: "#eef1fa",
      [dark]: "#1a2038",
      ":hover": {
        default: "#e2e7f6",
        [dark]: "#252e4f",
      },
    },
    borderWidth: 1,
    borderStyle: "solid",
    borderColor: {
      default: "rgba(20, 28, 64, 0.09)",
      [dark]: "rgba(255, 255, 255, 0.1)",
    },
    boxSizing: "border-box",
  },
  authorAvatar: {
    width: "20px",
    height: "20px",
    borderRadius: "50%",
    objectFit: "cover",
    display: "block",
    flexShrink: 0,
  },

  /* =========================================================
     DEMO PAGE (/demo) - Silent Video Placeholder
     ========================================================= */
  pageHero: {
    textAlign: "center",
    maxWidth: "780px",
    margin: "0 auto",
    padding: {
      default: "32px 20px 28px",
      [mobile]: "18px 16px 20px",
    },
    boxSizing: "border-box",
  },
  pageEyebrow: {
    display: "inline-flex",
    alignItems: "center",
    gap: "7px",
    padding: "5px 12px",
    borderRadius: "999px",
    fontSize: "12.5px",
    fontWeight: 600,
    letterSpacing: "0.01em",
    marginBottom: "16px",
    color: {
      default: "#1d4ed8",
      [dark]: "#9cc3ff",
    },
    backgroundColor: {
      default: "rgba(255, 255, 255, 0.78)",
      [dark]: "rgba(22, 34, 68, 0.82)",
    },
    borderWidth: 1,
    borderStyle: "solid",
    borderColor: {
      default: "rgba(37, 99, 235, 0.18)",
      [dark]: "rgba(126, 186, 228, 0.25)",
    },
  },
  pageTitle: {
    margin: "0",
    fontSize: "clamp(34px, 5.4vw, 62px)",
    lineHeight: 1.02,
    letterSpacing: "-0.048em",
    fontWeight: 700,
  },
  pageIntro: {
    margin: "16px auto 0",
    maxWidth: "600px",
    fontSize: "clamp(15.5px, 1.45vw, 18.5px)",
    lineHeight: 1.55,
    color: {
      default: "#3d455e",
      [dark]: "#c4cde6",
    },
  },
  demoNextHintBtn: {
    appearance: "none",
    cursor: "pointer",
    fontFamily: "inherit",
    display: "inline-flex",
    alignItems: "center",
    gap: "6px",
    padding: "7px 13px",
    borderRadius: "999px",
    fontSize: "12.5px",
    fontWeight: 600,
    color: {
      default: "#1d4ed8",
      [dark]: "#9cc3ff",
    },
    backgroundColor: {
      default: "#eef3ff",
      [dark]: "#1b2848",
      ":hover": {
        default: "#e0eaff",
        [dark]: "#24355e",
      },
    },
    borderWidth: 1,
    borderStyle: "solid",
    borderColor: {
      default: "rgba(37, 99, 235, 0.2)",
      [dark]: "rgba(126, 186, 228, 0.24)",
    },
  },
  demoVideoWrap: {
    width: "min(960px, 94%)",
    margin: "0 auto",
    boxSizing: "border-box",
  },
  demoVideoBox: {
    aspectRatio: "16 / 9",
    width: "100%",
    borderRadius: {
      default: "22px",
      [mobile]: "16px",
    },
    padding: {
      default: "32px",
      [mobile]: "20px",
    },
    backgroundColor: "#141822",
    backgroundImage:
      "radial-gradient(ellipse 75% 60% at 50% 0%, rgba(59, 130, 246, 0.2), transparent 72%)",
    borderWidth: 1,
    borderStyle: "dashed",
    borderColor: "rgba(148, 163, 184, 0.34)",
    boxShadow: "0 30px 64px -20px rgba(12, 22, 60, 0.48)",
    display: "flex",
    flexDirection: "column",
    alignItems: "center",
    justifyContent: "center",
    textAlign: "center",
    gap: "12px",
    boxSizing: "border-box",
    colorScheme: "dark",
  },
  demoVideoPlayBadge: {
    width: "60px",
    height: "60px",
    borderRadius: "999px",
    display: "inline-flex",
    alignItems: "center",
    justifyContent: "center",
    backgroundColor: "rgba(59, 130, 246, 0.2)",
    borderWidth: 1,
    borderStyle: "solid",
    borderColor: "rgba(96, 165, 250, 0.42)",
    color: "#93c5fd",
    paddingLeft: "3px",
    boxSizing: "border-box",
  },
  demoVideoTitle: {
    margin: "0",
    fontSize: "clamp(17px, 2vw, 21px)",
    fontWeight: 650,
    letterSpacing: "-0.02em",
    color: "#f8fafc",
  },
  demoVideoCaption: {
    margin: "0",
    maxWidth: "460px",
    fontSize: "13.5px",
    lineHeight: 1.55,
    color: "#94a3b8",
  },
  demoVideoCode: {
    fontFamily:
      'ui-monospace, SFMono-Regular, Menlo, Monaco, Consolas, "Liberation Mono", monospace',
    fontSize: "0.92em",
    padding: "2px 6px",
    borderRadius: "6px",
    backgroundColor: "rgba(255, 255, 255, 0.08)",
    color: "#e2e8f0",
  },
  demoEndCta: {
    width: "min(980px, 94%)",
    margin: {
      default: "56px auto 52px",
      [mobile]: "36px auto 40px",
    },
    padding: {
      default: "36px 28px",
      [mobile]: "24px 18px",
    },
    borderRadius: "24px",
    textAlign: "center",
    backgroundColor: {
      default: "#ffffff",
      [dark]: "#14192a",
    },
    borderWidth: 1,
    borderStyle: "solid",
    borderColor: {
      default: "#dde4f5",
      [dark]: "#263152",
    },
    boxShadow: {
      default: "0 20px 48px -24px rgba(20, 28, 72, 0.28)",
      [dark]: "0 20px 48px -20px rgba(0, 0, 0, 0.72)",
    },
    display: "flex",
    flexDirection: "column",
    alignItems: "center",
    gap: "14px",
    boxSizing: "border-box",
  },
  demoEndHeading: {
    margin: "0",
    fontSize: "clamp(24px, 3.4vw, 34px)",
    lineHeight: 1.1,
    letterSpacing: "-0.04em",
    fontWeight: 700,
  },
  demoEndSub: {
    margin: "0",
    maxWidth: "540px",
    fontSize: "15.5px",
    lineHeight: 1.55,
    color: {
      default: "#4c546e",
      [dark]: "#aeb8d6",
    },
  },

  /* =========================================================
     PUBLISH PAGE (/publish) - Developer & LLM-Readable Guide
     ========================================================= */
  docContainer: {
    width: "min(920px, 94%)",
    margin: "0 auto 64px",
    display: "flex",
    flexDirection: "column",
    gap: "28px",
    minWidth: 0,
    boxSizing: "border-box",
  },
  llmCallout: {
    padding: {
      default: "18px 20px",
      [mobile]: "16px",
    },
    borderRadius: "18px",
    backgroundColor: {
      default: "rgba(255, 255, 255, 0.88)",
      [dark]: "rgba(20, 27, 48, 0.9)",
    },
    borderWidth: 1,
    borderStyle: "solid",
    borderColor: {
      default: "rgba(37, 99, 235, 0.24)",
      [dark]: "rgba(96, 165, 250, 0.28)",
    },
    boxShadow: "0 12px 30px -20px rgba(37, 99, 235, 0.28)",
    display: "flex",
    flexWrap: "wrap",
    alignItems: "center",
    justifyContent: "space-between",
    gap: "14px",
    boxSizing: "border-box",
  },
  llmCalloutText: {
    display: "flex",
    flexDirection: "column",
    gap: "3px",
    minWidth: 0,
    flexGrow: 1,
  },
  llmCalloutTitle: {
    fontSize: "14.5px",
    fontWeight: 650,
    color: {
      default: "#121524",
      [dark]: "#f4f6ff",
    },
  },
  llmCalloutSub: {
    fontSize: "13.5px",
    color: {
      default: "#4c546e",
      [dark]: "#aeb8d6",
    },
  },
  llmActions: {
    display: "flex",
    flexWrap: "wrap",
    alignItems: "center",
    gap: "8px",
  },
  docSection: {
    width: "100%",
    minWidth: 0,
    padding: {
      default: "28px",
      [mobile]: "18px 16px",
    },
    borderRadius: "20px",
    backgroundColor: {
      default: "#ffffff",
      [dark]: "#14192a",
    },
    borderWidth: 1,
    borderStyle: "solid",
    borderColor: {
      default: "#e2e6f2",
      [dark]: "#242c47",
    },
    boxShadow: {
      default: "0 14px 34px -24px rgba(20, 28, 72, 0.22)",
      [dark]: "0 14px 34px -18px rgba(0, 0, 0, 0.68)",
    },
    display: "flex",
    flexDirection: "column",
    gap: "14px",
    boxSizing: "border-box",
  },
  docH2: {
    margin: "0",
    fontSize: "clamp(21px, 2.4vw, 26px)",
    lineHeight: 1.18,
    letterSpacing: "-0.03em",
    fontWeight: 700,
    color: {
      default: "#121524",
      [dark]: "#f4f6ff",
    },
  },
  docH3: {
    margin: "8px 0 0",
    fontSize: "16.5px",
    lineHeight: 1.3,
    letterSpacing: "-0.015em",
    fontWeight: 650,
    color: {
      default: "#1a2035",
      [dark]: "#e6ecff",
    },
  },
  docParagraph: {
    margin: "0",
    fontSize: "15px",
    lineHeight: 1.65,
    overflowWrap: "break-word",
    color: {
      default: "#444c66",
      [dark]: "#b6c0db",
    },
  },
  docOrderedList: {
    margin: "0",
    paddingLeft: "20px",
    display: "flex",
    flexDirection: "column",
    gap: "10px",
    fontSize: "14.5px",
    lineHeight: 1.6,
    overflowWrap: "break-word",
    color: {
      default: "#3d455e",
      [dark]: "#c0cae4",
    },
  },
  tableWrap: {
    display: "block",
    width: "100%",
    maxWidth: "100%",
    overflowX: "auto",
    WebkitOverflowScrolling: "touch",
    borderRadius: "12px",
    borderWidth: 1,
    borderStyle: "solid",
    borderColor: {
      default: "#dfe5f3",
      [dark]: "#242c47",
    },
    boxSizing: "border-box",
  },
  specTable: {
    width: "100%",
    minWidth: {
      default: "660px",
      [mobile]: "600px",
    },
    borderCollapse: "collapse",
    fontSize: "13.5px",
    textAlign: "left",
  },
  specTh: {
    padding: "10px 12px",
    fontSize: "12px",
    fontWeight: 700,
    textTransform: "uppercase",
    letterSpacing: "0.04em",
    backgroundColor: {
      default: "#f4f7ff",
      [dark]: "#0e1322",
    },
    color: {
      default: "#4c546e",
      [dark]: "#9faac9",
    },
    borderBottomWidth: 1,
    borderBottomStyle: "solid",
    borderBottomColor: {
      default: "#dfe5f3",
      [dark]: "#242c47",
    },
  },
  specTd: {
    padding: "11px 12px",
    verticalAlign: "top",
    lineHeight: 1.5,
    color: {
      default: "#2b3248",
      [dark]: "#d0d8ef",
    },
    borderBottomWidth: 1,
    borderBottomStyle: "solid",
    borderBottomColor: {
      default: "#edf1fa",
      [dark]: "#1e2640",
    },
  },
  docGrid: {
    display: "grid",
    gridTemplateColumns: {
      default: "repeat(2, minmax(0, 1fr))",
      [mobile]: "minmax(0, 1fr)",
    },
    gap: "14px",
  },
  docMiniCard: {
    padding: "15px",
    borderRadius: "13px",
    backgroundColor: {
      default: "#f6f8fe",
      [dark]: "#0e1322",
    },
    borderWidth: 1,
    borderStyle: "solid",
    borderColor: {
      default: "#e2e7f5",
      [dark]: "#232c47",
    },
    display: "flex",
    flexDirection: "column",
    gap: "6px",
    minWidth: 0,
    boxSizing: "border-box",
  },
});
