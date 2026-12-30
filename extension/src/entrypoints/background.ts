import { Effect, Schema } from "effect";
import { fetchGithubInspection, type GithubInspection } from "../lib/github";
import {
  ExtensionMessageSchema,
  type InspectGithubRepoResponse,
} from "../lib/messages";
import type { DetectionResult } from "../lib/protocol";
import {
  getCachedGithubInspection,
  setCachedGithubInspection,
} from "../lib/storage";

const tabDetections = new Map<number, DetectionResult | null>();

function inspectGithubWithCache(
  owner: string,
  repo: string,
  hasFlakeNixHint: boolean,
): Effect.Effect<InspectGithubRepoResponse> {
  const fullName = `${owner}/${repo}`;
  return Effect.gen(function* () {
    const cached = yield* getCachedGithubInspection(fullName);
    if (cached) {
      const merged: GithubInspection = {
        ...cached,
        hasFlakeNix: cached.hasFlakeNix || hasFlakeNixHint,
      };
      return { ok: true, inspection: merged };
    }

    const fetched = yield* fetchGithubInspection(
      owner,
      repo,
      hasFlakeNixHint,
    ).pipe(
      Effect.tap((inspection) => setCachedGithubInspection(inspection)),
      Effect.map((inspection) => ({ ok: true, inspection })),
      Effect.catch(() =>
        Effect.succeed<InspectGithubRepoResponse>({
          ok: false,
          inspection: null,
        }),
      ),
    );

    return fetched;
  });
}

async function updateTabBadge(
  tabId: number,
  detection: DetectionResult | null,
): Promise<void> {
  try {
    if (detection) {
      await browser.action.setBadgeText({ tabId, text: "Nix" });
      await browser.action.setBadgeBackgroundColor({
        tabId,
        color: "#2548d8",
      });
    } else {
      await browser.action.setBadgeText({ tabId, text: "" });
    }
  } catch {
    // Tab may have been closed
  }
}

export default defineBackground(() => {
  browser.tabs.onRemoved.addListener((tabId) => {
    tabDetections.delete(tabId);
  });

  browser.runtime.onMessage.addListener((rawMessage, sender) => {
    const decoded = Schema.decodeUnknownOption(ExtensionMessageSchema)(rawMessage);
    if (decoded._tag === "None") {
      return undefined;
    }

    const message = decoded.value;

    switch (message.type) {
      case "INSPECT_GITHUB_REPO":
        return Effect.runPromise(
          inspectGithubWithCache(
            message.owner,
            message.repo,
            message.hasFlakeNixHint,
          ),
        );

      case "REPORT_DETECTION": {
        const tabId = sender.tab?.id;
        if (tabId !== undefined) {
          tabDetections.set(tabId, message.detection);
          void updateTabBadge(tabId, message.detection);
        }
        return Promise.resolve({ ok: true });
      }

      case "GET_TAB_DETECTION":
        return Promise.resolve({
          detection: tabDetections.get(message.tabId) ?? null,
        });
    }
  });
});
