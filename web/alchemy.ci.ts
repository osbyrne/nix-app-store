import * as Cloudflare from "@alchemy.run/cloudflare";
import * as GitHub from "@alchemy.run/github";
import * as Alchemy from "alchemy";
import * as Effect from "effect/Effect";
import * as Layer from "effect/Layer";
import * as Redacted from "effect/Redacted";

const OWNER = "osbyrne";
const REPO = "nix-app-store";

export default Alchemy.Stack(
  "NixAppStoreCI",
  {
    providers: Layer.mergeAll(Cloudflare.providers(), GitHub.providers()),
    state: Cloudflare.state(),
  },
  Effect.gen(function* () {
    const { accountId } = yield* yield* Cloudflare.CloudflareEnvironment;

    const token = yield* Cloudflare.ApiToken.AccountApiToken("ci-token", {
      name: "Nix App Store GitHub Actions (Alchemy)",
      accountId,
      policies: [
        {
          effect: "allow",
          permissionGroups: ["Zone Read", "Workers Routes Write"],
          resources: { "com.cloudflare.api.account.zone.0cb5a43c6c2deaef9350d35778c30df4": "*" },
        },
        {
          effect: "allow",
          permissionGroups: [
            "Account Settings Read",
            "Workers Scripts Write",
          ],
          resources: {
            [`com.cloudflare.api.account.${accountId}`]: "*",
          },
        },
      ],
    });

    yield* GitHub.Secret("cf-api-token", {
      owner: OWNER,
      repository: REPO,
      name: "CLOUDFLARE_API_TOKEN",
      value: token.value,
    });

    yield* GitHub.Secret("cf-account-id", {
      owner: OWNER,
      repository: REPO,
      name: "CLOUDFLARE_ACCOUNT_ID",
      value: Redacted.make(accountId),
    });

    return {
      tokenId: token.tokenId,
      accountId,
    };
  }),
);
