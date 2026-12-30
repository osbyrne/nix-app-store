import { Effect, Layer } from "effect";
import { BrowserHost } from "effect/ui/html";
import "../../.generated/stylex.css";
import { detectInstallableApp } from "../../lib/detector";
import { parseGithubRepoUrl, type GithubInspection } from "../../lib/github";
import type { InspectGithubRepoResponse } from "../../lib/messages";
import { scanPageLinks, type PageLink } from "../../lib/pageScanner";
import type { DetectionResult } from "../../lib/protocol";
import { getAutoPopupEnabled, getMutedHosts } from "../../lib/storage";
import { ToolbarPopup } from "../../ui/ToolbarPopup";

function collectLinksFromDocument(): PageLink[] {
  const anchors = document.querySelectorAll<HTMLAnchorElement>("a[href]");
  const links: PageLink[] = [];
  const limit = Math.min(anchors.length, 400);

  for (let i = 0; i < limit; i++) {
    const el = anchors[i];
    if (!el) continue;
    links.push({
      href: el.href,
      text: el.textContent ?? "",
    });
  }

  return links;
}

function requestGithubInspection(
  owner: string,
  repo: string,
  hasFlakeNixHint: boolean,
): Effect.Effect<GithubInspection | null> {
  return Effect.tryPromise({
    try: async () => {
      const response = (await browser.runtime.sendMessage({
        type: "INSPECT_GITHUB_REPO",
        owner,
        repo,
        hasFlakeNixHint,
      })) as InspectGithubRepoResponse | undefined;
      return response?.inspection ?? null;
    },
    catch: () => null,
  }).pipe(Effect.catch(() => Effect.succeed(null)));
}

function scanActiveTabOnDemand(
  tabId: number,
  rawUrl: string,
  pageTitle: string,
): Effect.Effect<DetectionResult | null> {
  let currentUrl: URL;
  try {
    currentUrl = new URL(rawUrl);
  } catch {
    return Effect.succeed(null);
  }

  if (currentUrl.protocol !== "https:" && currentUrl.protocol !== "http:") {
    return Effect.succeed(null);
  }

  return Effect.gen(function* () {
    const links = yield* Effect.tryPromise({
      try: async () => {
        const results = await browser.scripting.executeScript({
          target: { tabId },
          func: collectLinksFromDocument,
        });
        const first = results[0]?.result;
        return Array.isArray(first) ? (first as PageLink[]) : [];
      },
      catch: () => [] as PageLink[],
    }).pipe(Effect.catch(() => Effect.succeed([] as PageLink[])));

    const isGithub = parseGithubRepoUrl(currentUrl) !== null;
    const scan = scanPageLinks(links, isGithub);

    return yield* detectInstallableApp({
      url: currentUrl,
      pageTitle,
      scan,
      inspectGithub: requestGithubInspection,
    });
  });
}

function fetchActiveTabDetection(): Effect.Effect<DetectionResult | null> {
  return Effect.gen(function* () {
    const tab = yield* Effect.tryPromise({
      try: async () => {
        const [activeTab] = await browser.tabs.query({
          active: true,
          currentWindow: true,
        });
        return activeTab ?? null;
      },
      catch: () => null,
    }).pipe(Effect.catch(() => Effect.succeed(null)));

    if (tab?.id === undefined) return null;

    const cached = yield* Effect.tryPromise({
      try: async () => {
        const response = (await browser.runtime.sendMessage({
          type: "GET_TAB_DETECTION",
          tabId: tab.id,
        })) as { detection?: DetectionResult | null } | undefined;
        return response?.detection ?? null;
      },
      catch: () => null,
    }).pipe(Effect.catch(() => Effect.succeed(null)));

    if (cached) return cached;
    if (!tab.url) return null;

    return yield* scanActiveTabOnDemand(tab.id, tab.url, tab.title ?? "");
  });
}

const boot = Effect.gen(function* () {
  const root = document.getElementById("app");
  if (!root) {
    throw new Error("Missing #app mount element");
  }

  const [detection, autoPopupEnabled, mutedHosts] = yield* Effect.all([
    fetchActiveTabDetection(),
    getAutoPopupEnabled(),
    getMutedHosts(),
  ]);

  const Main = BrowserHost.mount(
    ToolbarPopup,
    {
      detection,
      autoPopupEnabled,
      mutedHosts: [...mutedHosts],
    },
    root,
    { head: false },
  );

  yield* Layer.launch(Main);
});

Effect.runFork(boot);
