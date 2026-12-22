import { Effect } from "effect";

interface Env {
  ASSETS: {
    fetch(request: Request): Promise<Response>;
  };
}

interface GitHubAsset {
  readonly name?: string;
  readonly browser_download_url?: string;
}

interface GitHubReleasePayload {
  readonly tag_name?: string;
  readonly html_url?: string;
  readonly assets?: ReadonlyArray<GitHubAsset>;
}

interface LatestReleaseInfo {
  readonly version: string | null;
  readonly dmgUrl: string;
  readonly dmgName: string | null;
  readonly releaseUrl: string;
}

const REPO_SLUG = "osbyrne/nix-app-store";
const LATEST_RELEASE_API = `https://api.github.com/repos/${REPO_SLUG}/releases/latest`;
const LATEST_RELEASE_PAGE = `https://github.com/${REPO_SLUG}/releases/latest`;
const CACHE_TTL_SECONDS = 300;

const fetchLatestRelease = (): Effect.Effect<LatestReleaseInfo> =>
  Effect.tryPromise({
    try: async () => {
      const response = await fetch(LATEST_RELEASE_API, {
        headers: {
          Accept: "application/vnd.github+json",
          "User-Agent": "nix-app-store-web",
        },
        cf: {
          cacheTtl: CACHE_TTL_SECONDS,
          cacheEverything: true,
        },
      } as RequestInit);

      if (!response.ok) {
        throw new Error(`GitHub API HTTP ${response.status}`);
      }

      const data = (await response.json()) as GitHubReleasePayload;
      const assets = Array.isArray(data.assets) ? data.assets : [];
      const dmgAsset =
        assets.find(
          (asset) =>
            typeof asset.name === "string" &&
            asset.name.endsWith("-universal.dmg") &&
            typeof asset.browser_download_url === "string",
        ) ??
        assets.find(
          (asset) =>
            typeof asset.name === "string" &&
            asset.name.endsWith(".dmg") &&
            typeof asset.browser_download_url === "string",
        );

      const releaseUrl =
        typeof data.html_url === "string" && data.html_url.length > 0
          ? data.html_url
          : LATEST_RELEASE_PAGE;

      return {
        version: typeof data.tag_name === "string" ? data.tag_name : null,
        dmgUrl: dmgAsset?.browser_download_url ?? releaseUrl,
        dmgName: dmgAsset?.name ?? null,
        releaseUrl,
      };
    },
    catch: () => ({
      version: null,
      dmgUrl: LATEST_RELEASE_PAGE,
      dmgName: null,
      releaseUrl: LATEST_RELEASE_PAGE,
    }),
  }).pipe(Effect.catch((fallback) => Effect.succeed(fallback)));

const prefersMarkdown = (request: Request): boolean => {
  const accept = request.headers.get("accept") ?? "";
  return accept.includes("text/markdown") && !accept.includes("text/html");
};

const handleRequest = (request: Request, env: Env) =>
  Effect.gen(function* () {
    const url = new URL(request.url);

    if (url.pathname === "/api/health") {
      return Response.json({
        app: "Nix App Store",
        status: "ok",
        runtime: "cloudflare-workers",
      });
    }

    if (url.pathname === "/api/latest-release") {
      const release = yield* fetchLatestRelease();
      return Response.json(release, {
        headers: {
          "Cache-Control": `public, max-age=${CACHE_TTL_SECONDS}`,
        },
      });
    }

    if (url.pathname === "/download") {
      const release = yield* fetchLatestRelease();
      return new Response(null, {
        status: 302,
        headers: {
          Location: release.dmgUrl,
          "Cache-Control": `public, max-age=${CACHE_TTL_SECONDS}`,
        },
      });
    }

    if (
      url.pathname === "/publish.md" ||
      ((url.pathname === "/publish" || url.pathname === "/publish/") &&
        prefersMarkdown(request))
    ) {
      const mdUrl = new URL("/publish.md", url.origin);
      const assetRes = yield* Effect.tryPromise({
        try: () => env.ASSETS.fetch(new Request(mdUrl, request)),
        catch: () => new Response("Not Found", { status: 404 }),
      });
      const headers = new Headers(assetRes.headers);
      headers.set("Content-Type", "text/markdown; charset=utf-8");
      headers.set("Vary", "Accept");
      return new Response(assetRes.body, {
        status: assetRes.status,
        headers,
      });
    }

    return yield* Effect.tryPromise({
      try: () => env.ASSETS.fetch(request),
      catch: () => new Response("Not Found", { status: 404 }),
    });
  });

export default {
  fetch(request: Request, env: Env): Promise<Response> {
    return Effect.runPromise(
      handleRequest(request, env).pipe(
        Effect.catch((res) => Effect.succeed(res)),
      ),
    );
  },
};
