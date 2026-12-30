import { Data, Effect, Schema } from "effect";

const RESERVED_GITHUB_ROOTS = new Set([
  "about",
  "account",
  "apps",
  "codespaces",
  "collections",
  "contact",
  "copilot",
  "customer-stories",
  "discussions",
  "enterprise",
  "events",
  "explore",
  "features",
  "gist",
  "issues",
  "login",
  "marketplace",
  "new",
  "notifications",
  "organizations",
  "orgs",
  "pricing",
  "pulls",
  "readme",
  "search",
  "security",
  "settings",
  "signup",
  "site",
  "solutions",
  "sponsors",
  "stars",
  "team",
  "topics",
  "trending",
  "users",
]);

export interface ParsedGithubRepo {
  readonly owner: string;
  readonly repo: string;
  readonly fullName: string;
  readonly isReleasesPage: boolean;
}

export function parseGithubRepoUrl(url: URL): ParsedGithubRepo | null {
  const host = url.hostname.toLowerCase();
  if (host !== "github.com" && host !== "www.github.com") {
    return null;
  }

  const segments = url.pathname
    .split("/")
    .map((s) => s.trim())
    .filter(Boolean);

  const owner = segments[0];
  const rawRepo = segments[1];
  if (!owner || !rawRepo) return null;
  if (RESERVED_GITHUB_ROOTS.has(owner.toLowerCase())) return null;
  if (rawRepo.startsWith(".")) return null;

  const repo = rawRepo.replace(/\.git$/i, "");
  const section = segments[2]?.toLowerCase() ?? "";

  // Only trigger on main repo view, releases, or tree/blob root — avoid PR/issue noise
  const allowedSections = new Set(["", "releases", "tree"]);
  if (section && !allowedSections.has(section)) {
    return null;
  }

  return {
    owner,
    repo,
    fullName: `${owner}/${repo}`,
    isReleasesPage: section === "releases",
  };
}

export interface GithubReleaseLink {
  readonly owner: string;
  readonly repo: string;
  readonly fullName: string;
  readonly assetName: string;
  readonly score: number;
}

export function scoreMacOsAsset(assetName: string): number {
  const lower = assetName.toLowerCase();

  // Reject non-archive / checksum / signature files
  if (
    lower.endsWith(".sha256") ||
    lower.endsWith(".sha512") ||
    lower.endsWith(".sig") ||
    lower.endsWith(".asc") ||
    lower.endsWith(".blockmap") ||
    lower.endsWith(".yml") ||
    lower.endsWith(".yaml") ||
    lower.endsWith(".json") ||
    lower.endsWith(".txt")
  ) {
    return -1;
  }

  const isDmg = lower.endsWith(".dmg");
  const isZip = lower.endsWith(".zip");
  if (!isDmg && !isZip) {
    return -1;
  }

  // Reject other operating systems
  if (
    /(^|[-_.])(linux|windows|win32|win64|win|ubuntu|debian|fedora|freebsd|android|ios)([-_.]|$)/.test(
      lower,
    ) ||
    lower.includes("appimage") ||
    lower.includes("setup") ||
    lower.includes("msvc")
  ) {
    return -1;
  }

  // Reject Intel-only macOS builds (Nix App Store targets Apple Silicon / Universal)
  const isIntelOnly =
    /(^|[-_.])(x86_64|x64|amd64|intel|i386|i686)([-_.]|$)/.test(lower) &&
    !lower.includes("universal") &&
    !lower.includes("arm64") &&
    !lower.includes("aarch64");
  if (isIntelOnly) {
    return -1;
  }

  const hasArm64 = /(^|[-_.])(arm64|aarch64|apple-?silicon|m1|m2|m3|m4)([-_.]|$)/.test(lower);
  const hasUniversal = /(^|[-_.])universal([-_.]|$)/.test(lower);
  const hasMacHint = /(^|[-_.])(macos|darwin|osx|mac)([-_.]|$)/.test(lower) || lower.includes(".app.zip");

  // For .zip files, require explicit macOS or Apple Silicon hint to avoid matching source zips
  if (isZip && !hasMacHint && !hasArm64 && !hasUniversal) {
    return -1;
  }

  let score = isDmg ? 30 : 20;
  if (hasArm64) score += 40;
  if (hasUniversal) score += 35;
  if (hasMacHint) score += 15;
  return score;
}

export function extractGithubReleaseFromHref(href: string): GithubReleaseLink | null {
  let parsed: URL;
  try {
    parsed = new URL(href);
  } catch {
    return null;
  }

  const host = parsed.hostname.toLowerCase();
  if (host !== "github.com" && host !== "www.github.com") {
    return null;
  }

  const segments = parsed.pathname.split("/").filter(Boolean);
  // /:owner/:repo/releases/download/:tag/:asset
  if (
    segments.length < 6 ||
    segments[2]?.toLowerCase() !== "releases" ||
    segments[3]?.toLowerCase() !== "download"
  ) {
    return null;
  }

  const owner = segments[0];
  const repo = segments[1];
  const assetName = decodeURIComponent(segments[segments.length - 1] ?? "");
  if (!owner || !repo || !assetName) return null;

  const score = scoreMacOsAsset(assetName);
  if (score < 0) return null;

  return {
    owner,
    repo,
    fullName: `${owner}/${repo}`,
    assetName,
    score,
  };
}

export const GithubInspectionSchema = Schema.Struct({
  owner: Schema.String,
  repo: Schema.String,
  fullName: Schema.String,
  description: Schema.NullOr(Schema.String),
  hasFlakeNix: Schema.Boolean,
  latestTag: Schema.NullOr(Schema.String),
  bestMacAsset: Schema.NullOr(Schema.String),
  fetchedAt: Schema.Number,
});
export type GithubInspection = typeof GithubInspectionSchema.Type;

export class GithubFetchError extends Data.TaggedError("GithubFetchError")<{
  readonly reason: string;
  readonly status?: number;
}> {}

interface RawGithubRelease {
  readonly tag_name?: string;
  readonly name?: string;
  readonly assets?: ReadonlyArray<{
    readonly name?: string;
  }>;
}

export function selectBestMacAsset(
  assets: ReadonlyArray<{ readonly name?: string }>,
): string | null {
  let bestName: string | null = null;
  let bestScore = -1;

  for (const asset of assets) {
    if (!asset.name) continue;
    const score = scoreMacOsAsset(asset.name);
    if (score > bestScore) {
      bestScore = score;
      bestName = asset.name;
    }
  }

  return bestName;
}

export function fetchGithubInspection(
  owner: string,
  repo: string,
  hasFlakeNixHint: boolean,
): Effect.Effect<GithubInspection, GithubFetchError> {
  return Effect.gen(function* () {
    const releaseUrl = `https://api.github.com/repos/${encodeURIComponent(owner)}/${encodeURIComponent(repo)}/releases/latest`;

    const response = yield* Effect.tryPromise({
      try: () =>
        fetch(releaseUrl, {
          headers: {
            Accept: "application/vnd.github+json",
          },
        }),
      catch: (cause) =>
        new GithubFetchError({
          reason: `Network error contacting GitHub API: ${String(cause)}`,
        }),
    });

    let latestTag: string | null = null;
    let bestMacAsset: string | null = null;

    if (response.ok) {
      const json = yield* Effect.tryPromise({
        try: () => response.json() as Promise<RawGithubRelease>,
        catch: (cause) =>
          new GithubFetchError({
            reason: `Invalid JSON from GitHub API: ${String(cause)}`,
          }),
      });

      latestTag = json.tag_name ?? json.name ?? null;
      bestMacAsset = selectBestMacAsset(json.assets ?? []);
    } else if (response.status !== 404) {
      return yield* Effect.fail(
        new GithubFetchError({
          reason: `GitHub API returned HTTP ${response.status}`,
          status: response.status,
        }),
      );
    }

    return {
      owner,
      repo,
      fullName: `${owner}/${repo}`,
      description: null,
      hasFlakeNix: hasFlakeNixHint,
      latestTag,
      bestMacAsset,
      fetchedAt: Date.now(),
    };
  });
}

export function formatRepoDisplayName(repo: string): string {
  return repo
    .replace(/[-_]+/g, " ")
    .replace(/\b\w/g, (ch) => ch.toUpperCase());
}
