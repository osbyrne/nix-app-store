import { Effect, Layer } from "effect";
import { BrowserHost } from "effect/ui/html";
import "../../.generated/stylex.css";
import type { DetectionResult } from "../../lib/protocol";
import { getAutoPopupEnabled, getMutedHosts } from "../../lib/storage";
import { ToolbarPopup } from "../../ui/ToolbarPopup";

function fetchActiveTabDetection(): Effect.Effect<DetectionResult | null> {
  return Effect.tryPromise({
    try: async () => {
      const [tab] = await browser.tabs.query({
        active: true,
        currentWindow: true,
      });
      if (tab?.id === undefined) return null;
      const response = (await browser.runtime.sendMessage({
        type: "GET_TAB_DETECTION",
        tabId: tab.id,
      })) as { detection?: DetectionResult | null } | undefined;
      return response?.detection ?? null;
    },
    catch: () => null,
  }).pipe(Effect.catch(() => Effect.succeed(null)));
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
