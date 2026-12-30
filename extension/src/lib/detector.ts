import { Effect } from "effect";
import {
  catalogEntryToDetection,
  catalogEntryToOption,
  matchCatalogByGithubRepo,
  matchCatalogByUrl,
} from "./catalog";
import {
  formatRepoDisplayName,
  parseGithubRepoUrl,
  type GithubInspection,
} from "./github";
import { cleanAppNameFromTitle, type PageScanResult } from "./pageScanner";
import type { DetectionResult, InstallOption } from "./protocol";

export interface DetectionInput {
  readonly url: URL;
  readonly pageTitle: string;
  readonly scan: PageScanResult;
  readonly inspectGithub: (
    owner: string,
    repo: string,
    hasFlakeNixHint: boolean,
  ) => Effect.Effect<GithubInspection | null>;
}

function dedupeOptions(
  options: ReadonlyArray<InstallOption>,
): ReadonlyArray<InstallOption> {
  const seen = new Set<string>();
  const out: InstallOption[] = [];
  for (const opt of options) {
    const key = `${opt.kind}:${opt.target.toLowerCase()}`;
    if (seen.has(key)) continue;
    seen.add(key);
    out.push(opt);
  }
  return out;
}

export function detectInstallableApp(
  input: DetectionInput,
): Effect.Effect<DetectionResult | null> {
  return Effect.gen(function* () {
    const { url, pageTitle, scan, inspectGithub } = input;
    const hostname = url.hostname.toLowerCase().replace(/^www\./, "");

    // 1. Direct match in curated macOS catalog by landing page URL
    const catalogMatch = matchCatalogByUrl(url);
    if (catalogMatch) {
      const extras: InstallOption[] = [];
      if (scan.githubRelease) {
        extras.push({
          kind: "github",
          target: scan.githubRelease.fullName,
          name: catalogMatch.name,
          badge: "GitHub Release",
          detail: scan.githubRelease.assetName,
        });
      }
      return catalogEntryToDetection(catalogMatch, hostname, extras);
    }

    // 2. GitHub repository / releases page
    const ghRepo = parseGithubRepoUrl(url);
    if (ghRepo) {
      const catalogGhMatch = matchCatalogByGithubRepo(ghRepo.fullName);
      const inspection = yield* inspectGithub(
        ghRepo.owner,
        ghRepo.repo,
        scan.hasFlakeNixInDom,
      );

      const displayName = catalogGhMatch?.name ?? formatRepoDisplayName(ghRepo.repo);
      const options: InstallOption[] = [];

      if (catalogGhMatch) {
        options.push(catalogEntryToOption(catalogGhMatch));
      }

      const macAsset =
        inspection?.bestMacAsset ??
        (scan.githubRelease?.fullName.toLowerCase() === ghRepo.fullName.toLowerCase()
          ? scan.githubRelease.assetName
          : null);

      if (macAsset) {
        options.push({
          kind: "github",
          target: ghRepo.fullName,
          name: displayName,
          badge: "GitHub Release",
          detail: inspection?.latestTag ?? macAsset,
        });
      }

      const hasFlake = Boolean(inspection?.hasFlakeNix || scan.hasFlakeNixInDom);
      if (hasFlake && (macAsset || catalogGhMatch)) {
        options.push({
          kind: "flake",
          target: `github:${ghRepo.fullName}`,
          name: displayName,
          badge: "Flake",
          detail: null,
        });
      }

      const unique = dedupeOptions(options);
      const primary = unique[0];
      if (!primary) {
        return null;
      }

      return {
        appName: displayName,
        summary:
          catalogGhMatch?.summary ??
          (macAsset
            ? `Prebuilt macOS release (${macAsset}) with SHA-256 verification`
            : `Install declaratively via Nix App Store`),
        hostname: `github.com/${ghRepo.fullName.toLowerCase()}`,
        confidence: "high",
        primary,
        alternatives: unique.slice(1),
      };
    }

    // 3. Any landing page that links directly to a GitHub Release macOS .dmg/.zip
    if (scan.githubRelease) {
      const rel = scan.githubRelease;
      const catalogGhMatch = matchCatalogByGithubRepo(rel.fullName);
      const displayName = catalogGhMatch?.name ?? formatRepoDisplayName(rel.repo);
      const options: InstallOption[] = [];

      if (catalogGhMatch) {
        options.push(catalogEntryToOption(catalogGhMatch));
      }

      options.push({
        kind: "github",
        target: rel.fullName,
        name: displayName,
        badge: "GitHub Release",
        detail: rel.assetName,
      });

      const unique = dedupeOptions(options);
      const primary = unique[0]!;
      return {
        appName: displayName,
        summary:
          catalogGhMatch?.summary ??
          `Detected macOS release from ${rel.fullName}`,
        hostname,
        confidence: "high",
        primary,
        alternatives: unique.slice(1),
      };
    }

    // 4. Fallback: landing page with a direct macOS .dmg download link
    if (scan.directDmgName) {
      const guessedName = cleanAppNameFromTitle(pageTitle, hostname);
      return {
        appName: guessedName,
        summary: `macOS installer (${scan.directDmgName}) detected on this page`,
        hostname,
        confidence: "medium",
        primary: {
          kind: "search",
          target: guessedName,
          name: guessedName,
          badge: "Search",
          detail: scan.directDmgName,
        },
        alternatives: [],
      };
    }

    return null;
  });
}
