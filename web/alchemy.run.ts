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
    const worker = yield* Cloudflare.Worker("Site", {
      name: "nixappstore",
      main: "./worker/index.ts",
      assets: { directory: "./dist" },
      workersDev: true,
    });

    return {
      url: worker.url,
    };
  }),
);
