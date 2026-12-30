import * as stylex from "@stylexjs/stylex";

const dark = "@media (prefers-color-scheme: dark)";

const slideIn = stylex.keyframes({
  from: {
    opacity: 0,
    transform: "translateY(-10px) scale(0.97)",
  },
  to: {
    opacity: 1,
    transform: "translateY(0) scale(1)",
  },
});

export const styles = stylex.create({
  // --- Floating Shadow DOM Overlay ---
  floatingWrapper: {
    position: "fixed",
    top: "16px",
    right: "16px",
    zIndex: 2147483647,
    width: "332px",
    maxWidth: "calc(100vw - 32px)",
    fontFamily:
      '-apple-system, BlinkMacSystemFont, "SF Pro Display", "SF Pro Text", "Helvetica Neue", system-ui, sans-serif',
    fontSize: "13px",
    lineHeight: 1.45,
    color: {
      default: "#121524",
      [dark]: "#f4f6ff",
    },
    animationName: slideIn,
    animationDuration: "220ms",
    animationTimingFunction: "cubic-bezier(0.16, 1, 0.3, 1)",
    animationFillMode: "both",
  },
  floatingCard: {
    position: "relative",
    borderRadius: "16px",
    padding: "14px",
    backgroundColor: {
      default: "rgba(255, 255, 255, 0.94)",
      [dark]: "rgba(15, 20, 36, 0.94)",
    },
    backdropFilter: "blur(20px) saturate(160%)",
    borderWidth: "1px",
    borderStyle: "solid",
    borderColor: {
      default: "rgba(18, 21, 36, 0.1)",
      [dark]: "rgba(244, 246, 255, 0.14)",
    },
    boxShadow: {
      default:
        "0 18px 44px rgba(18, 21, 36, 0.16), 0 2px 8px rgba(18, 21, 36, 0.08)",
      [dark]:
        "0 20px 48px rgba(0, 0, 0, 0.55), 0 2px 10px rgba(0, 0, 0, 0.35)",
    },
  },
  headerRow: {
    display: "flex",
    alignItems: "center",
    justifyContent: "flex-end",
    gap: "8px",
    marginBottom: "2px",
  },
  brandRow: {
    display: "flex",
    alignItems: "center",
    gap: "8px",
    minWidth: 0,
  },
  brandIconBox: {
    width: "26px",
    height: "26px",
    borderRadius: "8px",
    display: "inline-flex",
    alignItems: "center",
    justifyContent: "center",
    flexShrink: 0,
    color: "#ffffff",
    backgroundImage: "linear-gradient(135deg, #2548d8 0%, #3b82f6 100%)",
    boxShadow: "0 2px 6px rgba(37, 72, 216, 0.32)",
  },
  brandLabel: {
    fontSize: "12px",
    fontWeight: 600,
    letterSpacing: "-0.01em",
    color: {
      default: "#4a5368",
      [dark]: "#a5b0cc",
    },
  },
  iconBtn: {
    appearance: "none",
    borderWidth: 0,
    backgroundColor: {
      default: "transparent",
      ":hover": "rgba(127, 138, 164, 0.16)",
    },
    color: {
      default: "#64708a",
      [dark]: "#97a3bf",
    },
    width: "26px",
    height: "26px",
    borderRadius: "8px",
    display: "inline-flex",
    alignItems: "center",
    justifyContent: "center",
    cursor: "pointer",
    padding: 0,
    flexShrink: 0,
  },
  titleRow: {
    display: "flex",
    alignItems: "center",
    justifyContent: "space-between",
    gap: "8px",
    marginBottom: "4px",
  },
  appName: {
    margin: 0,
    fontSize: "16px",
    fontWeight: 700,
    letterSpacing: "-0.02em",
    overflow: "hidden",
    textOverflow: "ellipsis",
    whiteSpace: "nowrap",
  },
  badge: {
    display: "inline-flex",
    alignItems: "center",
    padding: "2px 8px",
    borderRadius: "999px",
    fontSize: "11px",
    fontWeight: 600,
    flexShrink: 0,
    color: {
      default: "#1d4ed8",
      [dark]: "#93c5fd",
    },
    backgroundColor: {
      default: "rgba(37, 99, 235, 0.1)",
      [dark]: "rgba(59, 130, 246, 0.2)",
    },
  },
  actionRow: {
    display: "grid",
    gridTemplateColumns: "minmax(0, 1fr) auto",
    alignItems: "center",
    gap: "8px",
    marginBottom: "10px",
  },
  sourcePath: {
    minWidth: 0,
    overflow: "hidden",
    textOverflow: "ellipsis",
    whiteSpace: "nowrap",
    fontSize: "11.5px",
  },
  sourceRow: {
    display: "flex",
    alignItems: "center",
    gap: "6px",
    marginBottom: "8px",
  },
  sourceLabel: {
    fontSize: "12px",
    fontWeight: 600,
    color: {
      default: "#525d76",
      [dark]: "#a8b3cf",
    },
  },
  summary: {
    margin: "0 0 10px 0",
    fontSize: "12.5px",
    color: {
      default: "#525d76",
      [dark]: "#a8b3cf",
    },
  },
  targetPill: {
    display: "block",
    width: "100%",
    padding: "6px 10px",
    borderRadius: "9px",
    marginBottom: "10px",
    fontFamily:
      'ui-monospace, SFMono-Regular, Menlo, Monaco, Consolas, monospace',
    fontSize: "11.5px",
    overflow: "hidden",
    textOverflow: "ellipsis",
    whiteSpace: "nowrap",
    color: {
      default: "#2c3650",
      [dark]: "#d4dcf2",
    },
    backgroundColor: {
      default: "rgba(18, 21, 36, 0.05)",
      [dark]: "rgba(244, 246, 255, 0.07)",
    },
  },
  optionTabs: {
    display: "flex",
    flexWrap: "wrap",
    gap: "6px",
    marginBottom: "10px",
  },
  optionTab: {
    appearance: "none",
    cursor: "pointer",
    padding: "4px 9px",
    borderRadius: "8px",
    fontSize: "11.5px",
    fontWeight: 600,
    borderWidth: "1px",
    borderStyle: "solid",
    borderColor: {
      default: "rgba(18, 21, 36, 0.12)",
      [dark]: "rgba(244, 246, 255, 0.15)",
    },
    backgroundColor: {
      default: "transparent",
      ":hover": "rgba(37, 99, 235, 0.08)",
    },
    color: {
      default: "#3d465e",
      [dark]: "#c4cde3",
    },
  },
  optionTabActive: {
    borderColor: {
      default: "#2563eb",
      [dark]: "#60a5fa",
    },
    backgroundColor: {
      default: "rgba(37, 99, 235, 0.12)",
      [dark]: "rgba(59, 130, 246, 0.24)",
    },
    color: {
      default: "#1d4ed8",
      [dark]: "#bfdbfe",
    },
  },
  primaryBtn: {
    appearance: "none",
    width: "100%",
    borderWidth: 0,
    borderRadius: "10px",
    padding: "10px 14px",
    display: "inline-flex",
    alignItems: "center",
    justifyContent: "center",
    gap: "8px",
    fontSize: "13.5px",
    fontWeight: 600,
    letterSpacing: "-0.01em",
    textDecoration: "none",
    cursor: "pointer",
    color: "#ffffff",
    backgroundImage: {
      default: "linear-gradient(180deg, #2b64f6 0%, #1d4ed8 100%)",
      ":hover": "linear-gradient(180deg, #3b74ff 0%, #2558e4 100%)",
    },
    boxShadow: "0 4px 12px rgba(29, 78, 216, 0.32)",
  },
  buttonLogo: {
    width: "20px",
    height: "20px",
    borderRadius: "5px",
    objectFit: "cover",
    flexShrink: 0,
  },
  primaryBtnOpened: {
    backgroundImage: "linear-gradient(180deg, #16a34a 0%, #15803d 100%)",
    boxShadow: "0 4px 12px rgba(22, 163, 74, 0.3)",
  },
  footerRow: {
    display: "flex",
    justifyContent: "center",
  },
  muteBtn: {
    appearance: "none",
    borderWidth: 0,
    backgroundColor: "transparent",
    padding: "2px 4px",
    borderRadius: "6px",
    cursor: "pointer",
    fontSize: "11px",
    fontWeight: 500,
    color: {
      default: "#64708a",
      [dark]: "#97a3bf",
      ":hover": "#2563eb",
    },
  },

  // --- Browser Action Toolbar Popup ---
  popupRoot: {
    width: "348px",
    padding: "16px",
    margin: 0,
    fontFamily:
      '-apple-system, BlinkMacSystemFont, "SF Pro Display", "SF Pro Text", "Helvetica Neue", system-ui, sans-serif',
    fontSize: "13px",
    lineHeight: 1.45,
    color: {
      default: "#121524",
      [dark]: "#f4f6ff",
    },
    backgroundColor: {
      default: "#ffffff",
      [dark]: "#0b0f1d",
    },
  },
  sectionCard: {
    borderRadius: "12px",
    padding: "12px",
    marginBottom: "12px",
    borderWidth: "1px",
    borderStyle: "solid",
    borderColor: {
      default: "rgba(18, 21, 36, 0.1)",
      [dark]: "rgba(244, 246, 255, 0.12)",
    },
    backgroundColor: {
      default: "#f7f9fe",
      [dark]: "#12182b",
    },
  },
  sectionLabel: {
    fontSize: "11px",
    fontWeight: 700,
    textTransform: "uppercase",
    letterSpacing: "0.05em",
    marginBottom: "8px",
    color: {
      default: "#64708a",
      [dark]: "#8b97b4",
    },
  },
  searchForm: {
    display: "flex",
    gap: "6px",
  },
  searchInput: {
    flexGrow: 1,
    minWidth: 0,
    padding: "8px 10px",
    borderRadius: "9px",
    fontSize: "12.5px",
    borderWidth: "1px",
    borderStyle: "solid",
    borderColor: {
      default: "rgba(18, 21, 36, 0.16)",
      [dark]: "rgba(244, 246, 255, 0.18)",
    },
    backgroundColor: {
      default: "#ffffff",
      [dark]: "#0b0f1d",
    },
    color: {
      default: "#121524",
      [dark]: "#f4f6ff",
    },
  },
  secondaryBtn: {
    appearance: "none",
    borderWidth: "1px",
    borderStyle: "solid",
    borderColor: {
      default: "rgba(18, 21, 36, 0.14)",
      [dark]: "rgba(244, 246, 255, 0.16)",
    },
    borderRadius: "9px",
    padding: "7px 12px",
    fontSize: "12.5px",
    fontWeight: 600,
    cursor: "pointer",
    backgroundColor: {
      default: "#ffffff",
      [dark]: "#182038",
      ":hover": "rgba(37, 99, 235, 0.12)",
    },
    color: {
      default: "#121524",
      [dark]: "#f4f6ff",
    },
  },
  settingRow: {
    display: "flex",
    alignItems: "center",
    justifyContent: "space-between",
    gap: "10px",
  },
  mutedList: {
    display: "flex",
    flexDirection: "column",
    gap: "6px",
    marginTop: "6px",
  },
  mutedRow: {
    display: "flex",
    alignItems: "center",
    justifyContent: "space-between",
    gap: "8px",
    fontSize: "12px",
  },
  emptyState: {
    fontSize: "12.5px",
    color: {
      default: "#5b6680",
      [dark]: "#97a3bf",
    },
    margin: 0,
  },
});
