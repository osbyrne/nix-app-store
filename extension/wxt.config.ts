import { defineConfig } from "wxt";

export default defineConfig({
  srcDir: "src",
  manifest: {
    name: "Nix App Store",
    description:
      "Shows a 1-click Download with Nix App Store popup on macOS app landing pages and GitHub repositories.",
    permissions: ["storage", "tabs"],
    host_permissions: ["https://api.github.com/*"],
    web_accessible_resources: [
      {
        resources: ["icon/48.png"],
        matches: ["https://*/*", "http://*/*"],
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
