import { describe, expect, test } from "bun:test";
import { Effect } from "effect";
import {
  CONTENT_SCRIPT_MATCHES,
  WEB_ACCESSIBLE_RESOURCE_MATCHES,
  domainPatternToMatchPattern,
  matchCatalogByUrl,
} from "./catalog";
import { detectInstallableApp } from "./detector";
import {
  extractGithubReleaseFromHref,
  parseGithubRepoUrl,
  scoreMacOsAsset,
  selectBestMacAsset,
} from "./github";
import { scanPageLinks } from "./pageScanner";
import { buildProtocolUrl } from "./protocol";

describe("protocol URLs", () => {
  test("builds nixpkgs install URL", () => {
    expect(
      buildProtocolUrl({
        kind: "nixpkgs",
        target: "ghostty",
        name: "Ghostty",
        badge: "nixpkgs",
        detail: null,
      }),
    ).toBe("nix-app-store://install?pkg=ghostty&name=Ghostty");
  });

  test("builds github release install URL", () => {
    expect(
      buildProtocolUrl({
        kind: "github",
        target: "osbyrne/macclean",
        name: "MacClean",
        badge: "GitHub Release",
        detail: "v1.0.0",
      }),
    ).toBe("nix-app-store://install?github=osbyrne%2Fmacclean&name=MacClean");
  });

  test("builds flake install URL", () => {
    expect(
      buildProtocolUrl({
        kind: "flake",
        target: "github:osbyrne/nix-app-store",
        name: "Nix App Store",
        badge: "Flake",
        detail: null,
      }),
    ).toBe(
      "nix-app-store://install?flake=github%3Aosbyrne%2Fnix-app-store&name=Nix+App+Store",
    );
  });

  test("builds search URL", () => {
    expect(
      buildProtocolUrl({
        kind: "search",
        target: "Raycast",
        name: "Raycast",
        badge: "Search",
        detail: null,
      }),
    ).toBe("nix-app-store://search?q=Raycast");
  });
});

describe("catalog matching", () => {
  test("matches exact and subdomain hosts", () => {
    expect(matchCatalogByUrl(new URL("https://ghostty.org/download"))?.attr).toBe(
      "ghostty",
    );
    expect(matchCatalogByUrl(new URL("https://www.raycast.com/"))?.attr).toBe(
      "raycast",
    );
  });

  test("respects path prefixes on multi-product domains", () => {
    expect(
      matchCatalogByUrl(new URL("https://slack.com/downloads/mac"))?.attr,
    ).toBe("slack");
    expect(matchCatalogByUrl(new URL("https://slack.com/pricing"))).toBeNull();
    expect(
      matchCatalogByUrl(
        new URL("https://nikitabobko.github.io/AeroSpace/guide"),
      )?.attr,
    ).toBe("aerospace");
  });

  test("derives narrow explicit Chrome/Firefox match patterns without broad wildcards", () => {
    expect(domainPatternToMatchPattern("raycast.com")).toBe(
      "https://*.raycast.com/*",
    );
    expect(domainPatternToMatchPattern("code.visualstudio.com")).toBe(
      "https://code.visualstudio.com/*",
    );
    expect(
      domainPatternToMatchPattern("nikitabobko.github.io/AeroSpace"),
    ).toBe("https://nikitabobko.github.io/AeroSpace*");
    expect(
      domainPatternToMatchPattern("itsalin.com/appInfo/?id=pearcleaner"),
    ).toBe("https://*.itsalin.com/appInfo/*");

    expect(CONTENT_SCRIPT_MATCHES).toContain("https://github.com/*");
    expect(CONTENT_SCRIPT_MATCHES).toContain("https://*.ghostty.org/*");
    expect(CONTENT_SCRIPT_MATCHES).toContain("https://*.getutm.app/*");
    expect(CONTENT_SCRIPT_MATCHES).not.toContain("https://mac.getutm.app/*");

    for (const pattern of CONTENT_SCRIPT_MATCHES) {
      expect(pattern).not.toMatch(/^(?:https?|\*):\/\/\*\/\*$/);
      expect(pattern).not.toBe("<all_urls>");
      expect(pattern).not.toContain("?");
      expect(pattern).not.toContain("#");
      expect(pattern.startsWith("https://")).toBe(true);
    }

    expect(WEB_ACCESSIBLE_RESOURCE_MATCHES).toContain("https://github.com/*");
    expect(WEB_ACCESSIBLE_RESOURCE_MATCHES).toContain(
      "https://nikitabobko.github.io/*",
    );
    expect(
      WEB_ACCESSIBLE_RESOURCE_MATCHES.filter(
        (p) => p === "https://*.mozilla.org/*",
      ).length,
    ).toBe(1);
    for (const pattern of WEB_ACCESSIBLE_RESOURCE_MATCHES) {
      expect(pattern).toMatch(/^https:\/\/[^/]+\/\*$/);
      expect(pattern).not.toBe("https://*/*");
    }
  });
});

describe("GitHub parsing & macOS asset scoring", () => {
  test("parses repo root and releases URLs, skips issues/settings", () => {
    expect(
      parseGithubRepoUrl(new URL("https://github.com/ghostty-org/ghostty")),
    ).toEqual({
      owner: "ghostty-org",
      repo: "ghostty",
      fullName: "ghostty-org/ghostty",
      isReleasesPage: false,
    });

    expect(
      parseGithubRepoUrl(
        new URL("https://github.com/osbyrne/nix-app-store/releases"),
      )?.isReleasesPage,
    ).toBe(true);

    expect(
      parseGithubRepoUrl(
        new URL("https://github.com/osbyrne/nix-app-store/issues/42"),
      ),
    ).toBeNull();

    expect(
      parseGithubRepoUrl(new URL("https://github.com/settings/profile")),
    ).toBeNull();
  });

  test("prefers Apple Silicon / universal DMG and rejects non-macOS assets", () => {
    expect(scoreMacOsAsset("MyApp-1.2.0-arm64.dmg")).toBeGreaterThan(
      scoreMacOsAsset("MyApp-1.2.0.dmg"),
    );
    expect(scoreMacOsAsset("MyApp-1.2.0-x86_64.dmg")).toBe(-1);
    expect(scoreMacOsAsset("MyApp-1.2.0-linux-arm64.tar.gz")).toBe(-1);
    expect(scoreMacOsAsset("MyApp-1.2.0-arm64.dmg.sha256")).toBe(-1);
    expect(scoreMacOsAsset("source-code.zip")).toBe(-1);
    expect(scoreMacOsAsset("MyApp-macos-universal.zip")).toBeGreaterThan(0);

    expect(
      selectBestMacAsset([
        { name: "MyApp-x86_64.dmg" },
        { name: "MyApp-linux.AppImage" },
        { name: "MyApp-arm64.dmg" },
        { name: "MyApp-arm64.dmg.sha256" },
      ]),
    ).toBe("MyApp-arm64.dmg");
  });

  test("extracts GitHub release link from download href", () => {
    const rel = extractGithubReleaseFromHref(
      "https://github.com/osbyrne/macclean/releases/download/v0.4.0/MacClean-arm64.dmg",
    );
    expect(rel?.fullName).toBe("osbyrne/macclean");
    expect(rel?.assetName).toBe("MacClean-arm64.dmg");
  });
});

describe("detectInstallableApp", () => {
  const noGithub = () => Effect.succeed(null);

  test("detects catalog landing page", async () => {
    const res = await Effect.runPromise(
      detectInstallableApp({
        url: new URL("https://zed.dev/"),
        pageTitle: "Zed — Code at the speed of thought",
        scan: scanPageLinks([], false),
        inspectGithub: noGithub,
      }),
    );

    expect(res?.appName).toBe("Zed");
    expect(res?.primary.kind).toBe("nixpkgs");
    expect(res?.primary.target).toBe("zed-editor");
  });

  test("detects GitHub repo with macOS release and flake.nix", async () => {
    const res = await Effect.runPromise(
      detectInstallableApp({
        url: new URL("https://github.com/osbyrne/macclean"),
        pageTitle: "osbyrne/macclean",
        scan: scanPageLinks(
          [{ href: "https://github.com/osbyrne/macclean/blob/main/flake.nix", text: "flake.nix" }],
          true,
        ),
        inspectGithub: () =>
          Effect.succeed({
            owner: "osbyrne",
            repo: "macclean",
            fullName: "osbyrne/macclean",
            description: null,
            hasFlakeNix: true,
            latestTag: "v0.4.0",
            bestMacAsset: "MacClean-arm64.dmg",
            fetchedAt: Date.now(),
          }),
      }),
    );

    expect(res?.primary.kind).toBe("github");
    expect(res?.primary.target).toBe("osbyrne/macclean");
    expect(res?.alternatives.map((a) => a.kind)).toEqual(["flake"]);
  });

  test("stays silent on GitHub repo without macOS release or catalog match", async () => {
    const res = await Effect.runPromise(
      detectInstallableApp({
        url: new URL("https://github.com/some-org/python-lib"),
        pageTitle: "some-org/python-lib",
        scan: scanPageLinks([], true),
        inspectGithub: () =>
          Effect.succeed({
            owner: "some-org",
            repo: "python-lib",
            fullName: "some-org/python-lib",
            description: null,
            hasFlakeNix: false,
            latestTag: "v1.0.0",
            bestMacAsset: null,
            fetchedAt: Date.now(),
          }),
      }),
    );

    expect(res).toBeNull();
  });

  test("detects GitHub release DMG linked from an arbitrary landing page", async () => {
    const res = await Effect.runPromise(
      detectInstallableApp({
        url: new URL("https://coolapp.example.com/"),
        pageTitle: "CoolApp for macOS",
        scan: scanPageLinks(
          [
            {
              href: "https://github.com/coolorg/cool-app/releases/download/v2.0/CoolApp-universal.dmg",
              text: "Download for Mac",
            },
          ],
          false,
        ),
        inspectGithub: noGithub,
      }),
    );

    expect(res?.primary.kind).toBe("github");
    expect(res?.primary.target).toBe("coolorg/cool-app");
  });

  test("falls back to search when a direct DMG link is present", async () => {
    const res = await Effect.runPromise(
      detectInstallableApp({
        url: new URL("https://nova.example.com/"),
        pageTitle: "Nova — Fast macOS Editor",
        scan: scanPageLinks(
          [{ href: "https://cdn.example.com/Nova-11.2.dmg", text: "Download" }],
          false,
        ),
        inspectGithub: noGithub,
      }),
    );

    expect(res?.primary.kind).toBe("search");
    expect(res?.primary.target).toBe("Nova");
    expect(res?.confidence).toBe("medium");
  });
});
