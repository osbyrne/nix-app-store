import { defineConfig } from "wxt";
import { WEB_ACCESSIBLE_RESOURCE_MATCHES } from "./src/lib/catalog";

export default defineConfig({
  srcDir: "src",
  manifest: {
    name: "Nix App Store",
    description:
      "Shows a 1-click Download with Nix App Store popup on macOS app landing pages and GitHub repositories.",
    permissions: ["storage", "activeTab", "scripting"],
    host_permissions: ["https://api.github.com/*"],
    web_accessible_resources: [
      {
        resources: ["icon/48.png"],
        matches: [...WEB_ACCESSIBLE_RESOURCE_MATCHES],
      },
    ],
    icons: {
      16: "icon/16.png",
      32: "icon/32.png",
      48: "icon/48.png",
      128: "icon/128.png",
    },
    action: {
      default_title: "Nix App Store",
      default_icon: {
        16: "icon/16.png",
        32: "icon/32.png",
        48: "icon/48.png",
        128: "icon/128.png",
      },
    },
  },
});
