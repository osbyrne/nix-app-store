import { Effect } from "effect";

interface Env {
  ASSETS: {
    fetch(request: Request): Promise<Response>;
  };
}

interface GitHubAsset {
  readonly digest?: string;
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
  readonly digest: string | null;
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
        digest: dmgAsset?.digest ?? null,
        releaseUrl,
      };
    },
    catch: () => ({
      version: null,
      dmgUrl: LATEST_RELEASE_PAGE,
      dmgName: null,
      digest: null,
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

    if (url.pathname === "/nixappstore/api/health") {
      return Response.json({
        app: "Nix App Store",
        status: "ok",
        runtime: "cloudflare-workers",
      });
    }

    if (url.pathname === "/nixappstore/api/latest-release") {
      const release = yield* fetchLatestRelease();
      return Response.json(release, {
        headers: {
          "Cache-Control": `public, max-age=${CACHE_TTL_SECONDS}`,
        },
      });
    }

    if (url.pathname === "/nixappstore/download") {
      const release = yield* fetchLatestRelease();
      const { dmgName, dmgUrl, digest } = release;
      if (!dmgName || !/^[a-zA-Z0-9._-]+\.dmg$/.test(dmgName) ||
          !dmgUrl.startsWith(`https://github.com/${REPO_SLUG}/releases/download/`) ||
          !digest?.startsWith("sha256:")) {
        return new Response("Release temporarily unavailable", { status: 503 });
      }

      return yield* Effect.tryPromise({
        try: async () => {
          const asset = await fetch(dmgUrl, { headers: { "User-Agent": "nix-app-store-web" } });
          if (asset.status !== 200) throw new Error("Missing DMG");
          const bytes = await asset.arrayBuffer();
          const hash = new Uint8Array(await crypto.subtle.digest("SHA-256", bytes));
          const hex = Array.from(hash, (n) => n.toString(16).padStart(2, "0")).join("");
          if (digest !== `sha256:${hex}`) throw new Error("Invalid DMG");
          return new Response(request.method === "HEAD" ? null : bytes, {
            headers: {
              "Content-Type": "application/octet-stream",
              "Content-Disposition": `attachment; filename="${dmgName}"`,
              "Cache-Control": `public, max-age=${CACHE_TTL_SECONDS}`,
              "X-Content-Type-Options": "nosniff",
            },
          });
        },
        catch: () => new Response("Could not verify release download", { status: 502 }),
      });
    }

    if (
      url.pathname === "/nixappstore/publish.md" ||
      ((url.pathname === "/nixappstore/publish" || url.pathname === "/nixappstore/publish/") &&
        prefersMarkdown(request))
    ) {
      const mdUrl = new URL("/nixappstore/publish.md", url.origin);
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
