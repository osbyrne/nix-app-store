import { describe, expect, it } from "bun:test";
import { Effect } from "effect";
import { HtmlServer } from "effect/ui/html";
import { App } from "./App";
import {
  buildHtmlSnippet,
  buildMarkdownSnippet,
  buildProtocolUrl,
  extractLatestDmgRelease,
  formatAppsJson,
} from "./data";
import { LLMS_TXT, PUBLISH_MARKDOWN_DOC } from "./publishDoc";
import { pathnameForRoute, routeFromPathname } from "./routes";

describe("protocol link builders", () => {
  it("encodes GitHub releases and spaces for the native URL parser", () => {
    expect(buildProtocolUrl("github", " owner/repo ", "My App")).toBe(
      "nix-app-store://install?github=owner%2Frepo&name=My%20App",
    );
    expect(buildHtmlSnippet("url", "<A&B>")).toContain("&lt;A&amp;B&gt;");
  });

  it("builds a custom flake install URL", () => {
    expect(buildProtocolUrl("flake", "github:osbyrne/MacUp", "MacUp")).toBe(
      "nix-app-store://install?flake=github%3Aosbyrne%2FMacUp&name=MacUp",
    );
  });

  it("builds a nixpkgs install URL", () => {
    expect(buildProtocolUrl("nixpkgs", "raycast", "Raycast")).toBe(
      "nix-app-store://install?pkg=raycast&name=Raycast",
    );
  });

  it("omits empty display names from URLs", () => {
    expect(buildProtocolUrl("nixpkgs", "ghostty", "   ")).toBe(
      "nix-app-store://install?pkg=ghostty",
    );
  });

  it("formats HTML and Markdown embed snippets", () => {
    const url = "nix-app-store://install?pkg=raycast&name=Raycast";
    expect(buildHtmlSnippet(url, "Raycast")).toBe(
      `<a href="${url}">Download Raycast with Nix App Store</a>`,
    );
    expect(buildMarkdownSnippet(url, "Raycast")).toBe(
      `[Download Raycast with Nix App Store](${url})`,
    );
  });

  it("formats apps.json with sorted nixpkgs list", () => {
    const parsed = JSON.parse(formatAppsJson(["zed-editor", "raycast", "ghostty"])) as {
      version: number;
      nixpkgs: string[];
      flakes: string[];
    };
    expect(parsed).toEqual({
      version: 1,
      nixpkgs: ["ghostty", "raycast", "zed-editor"],
      flakes: [],
    });
  });

  it("extracts the latest Apple Silicon .dmg asset from a GitHub release payload", () => {
    const release = extractLatestDmgRelease({
      tag_name: "v0.5.0",
      html_url: "https://github.com/osbyrne/nix-app-store/releases/tag/v0.5.0",
      assets: [
        {
          name: "NixAppStore-0.5.0-macos-arm64.zip",
          browser_download_url:
            "https://github.com/osbyrne/nix-app-store/releases/download/v0.5.0/NixAppStore-0.5.0-macos-arm64.zip",
        },
        {
          name: "NixAppStore-0.5.0-macos-arm64.dmg",
          browser_download_url:
            "https://github.com/osbyrne/nix-app-store/releases/download/v0.5.0/NixAppStore-0.5.0-macos-arm64.dmg",
        },
      ],
    });
    expect(release).toEqual({
      version: "v0.5.0",
      dmgName: "NixAppStore-0.5.0-macos-arm64.dmg",
      dmgUrl:
        "https://github.com/osbyrne/nix-app-store/releases/download/v0.5.0/NixAppStore-0.5.0-macos-arm64.dmg",
    });
  });
});

describe("routing helpers", () => {
  it("maps pathnames to routes cleanly", () => {
    expect(routeFromPathname("/nixappstore/")).toBe("home");
    expect(routeFromPathname("/nixappstore/demo")).toBe("demo");
    expect(routeFromPathname("/nixappstore/demo/")).toBe("demo");
    expect(routeFromPathname("/nixappstore/publish")).toBe("publish");
    expect(routeFromPathname("/nixappstore/publish/")).toBe("publish");
    expect(routeFromPathname("/nixappstore/privacy")).toBe("privacy");
    expect(routeFromPathname("/nixappstore/privacy/")).toBe("privacy");
    expect(routeFromPathname("/nixappstore/unknown")).toBe("home");
  });

  it("maps routes to canonical paths", () => {
    expect(pathnameForRoute("home")).toBe("/nixappstore/");
    expect(pathnameForRoute("demo")).toBe("/nixappstore/demo");
    expect(pathnameForRoute("publish")).toBe("/nixappstore/publish");
    expect(pathnameForRoute("privacy")).toBe("/nixappstore/privacy");
  });
});

describe("EffectUI SSR", () => {
  it("renders the landing page with a button leading to /demo instead of Build Install Link", async () => {
    const rendered = await Effect.runPromise(
      HtmlServer.renderToHtml(App, { initialRoute: "home" }, { static: true }),
    );
    expect(rendered.failures).toHaveLength(0);
    expect(rendered.html).toContain("Nix App Store");
    expect(rendered.html).toContain('href="/nixappstore/download"');
    expect(rendered.html).toContain('href="/nixappstore/demo"');
    expect(rendered.html).not.toContain("Build Install Link");
    expect(rendered.html).toContain(".dmg");
    expect(rendered.html).toContain("or, copy this prompt for your clanker to install it with nix");
    expect(rendered.html).toContain("nix run github:osbyrne/nix-app-store");
    expect(rendered.html).toContain("nix-app-store://install");
    expect(rendered.html).toContain("GitHub release");
    expect(rendered.html).toContain("Download our Chrome Extension");
    expect(rendered.html).toContain("1-click installs from any site");
    expect(rendered.html).toContain('aria-label="Download our Chrome Extension for Nix App Store"');
    expect(rendered.html).toContain('aria-label="Dismiss Chrome extension banner"');
    expect(rendered.html).toContain('draggable="false"');
    expect(rendered.html).toContain('href="/nixappstore/privacy"');
    expect(rendered.html).toContain("Privacy Policy");
  });

  it("serves native screenshots matching the visitor's appearance", async () => {
    const { html } = await Effect.runPromise(
      HtmlServer.renderToHtml(App, { initialRoute: "home" }, { static: true }),
    );
    expect(html).toContain("<picture");
    expect(html).toContain('media="(prefers-color-scheme: dark)"');
    expect(html).toContain('srcset="/nixappstore/store-dark.webp"');
    expect(html).toContain('src="/nixappstore/store-light.webp"');
    for (const theme of ["light", "dark"]) {
      const file = Bun.file(`public/store-${theme}.webp`);
      expect(await file.slice(8, 12).text()).toBe("WEBP");
    }
  });

  it("renders the /demo page with a silent video placeholder and /publish CTA", async () => {
    const rendered = await Effect.runPromise(
      HtmlServer.renderToHtml(App, { initialRoute: "demo" }, { static: true }),
    );
    expect(rendered.failures).toHaveLength(0);
    expect(rendered.html).toContain("Silent demo video coming soon");
    expect(rendered.html).toContain('href="/nixappstore/publish"');
    expect(rendered.html).toContain("Publish Your App");
    expect(rendered.html).not.toContain("demo-step-1");
    expect(rendered.html).not.toContain("—");
  });

  it("renders the LLM-readable /publish tutorial page and raw Markdown docs", async () => {
    const rendered = await Effect.runPromise(
      HtmlServer.renderToHtml(App, { initialRoute: "publish" }, { static: true }),
    );
    expect(rendered.failures).toHaveLength(0);
    expect(rendered.html).toContain("LLM-Readable");
    expect(rendered.html).toContain('href="/nixappstore/publish.md"');
    expect(rendered.html).toContain('href="/nixappstore/llms.txt"');
    expect(rendered.html).toContain("nix-app-store://install");
    expect(rendered.html).toContain("GitHub release");
    expect(rendered.html).toContain("packages.aarch64-darwin.default");
    expect(rendered.html).toContain("URLSearchParams");
    expect(rendered.html).not.toContain("—");
    expect(PUBLISH_MARKDOWN_DOC).toContain("## 1. `nix-app-store://` Protocol Specification");
    expect(PUBLISH_MARKDOWN_DOC).toContain("Install with Nix App Store");
    expect(PUBLISH_MARKDOWN_DOC).not.toContain("—");
    expect(LLMS_TXT).toContain("/nixappstore/publish.md");
    expect(LLMS_TXT).not.toContain("—");
  });

  it("renders the Chrome extension /privacy policy page without the home extension hanger", async () => {
    const rendered = await Effect.runPromise(
      HtmlServer.renderToHtml(App, { initialRoute: "privacy" }, { static: true }),
    );
    expect(rendered.failures).toHaveLength(0);
    expect(rendered.html).toContain("Chrome Extension Privacy Policy");
    expect(rendered.html).toContain("activeTab");
    expect(rendered.html).toContain("browser.storage.local");
    expect(rendered.html).toContain("api.github.com");
    expect(rendered.html).toContain("Chrome Web Store User Data Policy");
    expect(rendered.html).toContain('href="/nixappstore/privacy"');
    expect(rendered.html).not.toContain("Download our Chrome Extension");
    expect(rendered.html).not.toContain("Dismiss Chrome extension banner");
    expect(rendered.html).not.toContain("—");
  });
});
