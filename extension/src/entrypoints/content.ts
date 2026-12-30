import { Effect, Fiber, Layer } from "effect";
import { BrowserHost } from "effect/ui/html";
import "../.generated/stylex.css";
import { CONTENT_SCRIPT_MATCHES } from "../lib/catalog";
import { detectInstallableApp } from "../lib/detector";
import { parseGithubRepoUrl, type GithubInspection } from "../lib/github";
import type { InspectGithubRepoResponse } from "../lib/messages";
import { scanDocument } from "../lib/pageScanner";
import type { DetectionResult } from "../lib/protocol";
import { getAutoPopupEnabled, isHostMuted } from "../lib/storage";
import { FloatingCard } from "../ui/FloatingCard";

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

function reportDetection(detection: DetectionResult | null): Effect.Effect<void> {
  return Effect.tryPromise({
    try: async () => {
      await browser.runtime.sendMessage({
        type: "REPORT_DETECTION",
        detection,
      });
    },
    catch: () => undefined,
  }).pipe(Effect.catch(() => Effect.void));
}

export default defineContentScript({
  matches: [...CONTENT_SCRIPT_MATCHES],
  cssInjectionMode: "ui",
  runAt: "document_idle",

  async main(ctx) {
    let activeUi: Awaited<ReturnType<typeof createShadowRootUi>> | null = null;
    let activeFiber: Fiber.Fiber<never, never> | null = null;
    let runGeneration = 0;

    const cleanup = () => {
      if (activeFiber) {
        Effect.runFork(Fiber.interrupt(activeFiber));
        activeFiber = null;
      }
      if (activeUi) {
        activeUi.remove();
        activeUi = null;
      }
    };

    const runDetection = async () => {
      const generation = ++runGeneration;
      cleanup();

      let currentUrl: URL;
      try {
        currentUrl = new URL(window.location.href);
      } catch {
        return;
      }

      const isGithub = parseGithubRepoUrl(currentUrl) !== null;
      const scan = scanDocument(document, isGithub);

      const program = Effect.gen(function* () {
        const detection = yield* detectInstallableApp({
          url: currentUrl,
          pageTitle: document.title,
          scan,
          inspectGithub: requestGithubInspection,
        });

        yield* reportDetection(detection);

        if (!detection) {
          return null;
        }

        const autoPopup = yield* getAutoPopupEnabled();
        if (!autoPopup) {
          return null;
        }

        const muted = yield* isHostMuted(detection.hostname);
        if (muted) {
          return null;
        }

        return detection;
      });

      const detection = await Effect.runPromise(program);

      // Abort if user navigated while async detection was in flight
      if (generation !== runGeneration || ctx.isInvalid || !detection) {
        return;
      }

      const ui = await createShadowRootUi(ctx, {
        name: "nix-app-store-popup",
        position: "inline",
        anchor: "body",
        onMount(container) {
          const mountLayer = BrowserHost.mount(
            FloatingCard,
            { detection },
            container,
            { head: false },
          );
          activeFiber = Effect.runFork(Layer.launch(mountLayer));
        },
        onRemove() {
          if (activeFiber) {
            Effect.runFork(Fiber.interrupt(activeFiber));
            activeFiber = null;
          }
        },
      });

      activeUi = ui;
      ui.mount();
    };

    await runDetection();

    ctx.addEventListener(window, "wxt:locationchange", () => {
      // Wait briefly for SPA (e.g., GitHub Turbo) DOM to settle
      window.setTimeout(() => {
        void runDetection();
      }, 350);
    });
  },
});
