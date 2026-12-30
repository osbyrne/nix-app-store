import * as Cloudflare from "@alchemy.run/cloudflare";
import * as Alchemy from "alchemy";
import * as Effect from "effect/Effect";

const isGitHubActions = Boolean(
  (globalThis as { process?: { env?: Record<string, string | undefined> } }).process?.env
    ?.GITHUB_ACTIONS,
);

export default Alchemy.Stack(
  "NixAppStore",
  {
    providers: Cloudflare.providers(),
    state: isGitHubActions ? Alchemy.localState() : Cloudflare.state(),
  },
  Effect.gen(function* () {
    const stage = yield* Alchemy.Stage;
    const worker = yield* Cloudflare.Worker("Site", {
      name: stage === "prod" ? "nixappstore" : `nixappstore-${stage}`,
      workersDev: stage !== "prod",
      routes:
        stage === "prod"
          ? [
              { pattern: "osbyrne.me/nixappstore", zoneId: "0cb5a43c6c2deaef9350d35778c30df4" },
              { pattern: "osbyrne.me/nixappstore/*", zoneId: "0cb5a43c6c2deaef9350d35778c30df4" },
            ]
          : [],
      main: "./worker/index.ts",
      assets: { directory: "./dist" },
    });

    return {
      url: stage === "prod" ? "https://osbyrne.me/nixappstore/" : worker.url,
    };
  }),
);
