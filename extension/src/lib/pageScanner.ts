import {
  extractGithubReleaseFromHref,
  scoreMacOsAsset,
  type GithubReleaseLink,
} from "./github";

export interface PageLink {
  readonly href: string;
  readonly text: string;
}

export interface PageScanResult {
  readonly githubRelease: GithubReleaseLink | null;
  readonly directDmgName: string | null;
  readonly hasFlakeNixInDom: boolean;
  readonly appLogoUrl: string | null;
}

export function cleanAppNameFromTitle(pageTitle: string, hostname: string): string {
  const cleaned = pageTitle
    .split(/\s+[|\-–—·:]\s+/)[0]
    ?.replace(/\b(download|install|for mac(os)?|mac(os)?|official|home|app)\b/gi, "")
    .replace(/\s+/g, " ")
    .trim();

  if (cleaned && cleaned.length >= 2 && cleaned.length <= 40) {
    return cleaned;
  }

  const hostLabel = hostname
    .replace(/^www\./i, "")
    .split(".")[0]
    ?.replace(/[-_]+/g, " ")
    .trim();

  if (!hostLabel) return "macOS App";
  return hostLabel.charAt(0).toUpperCase() + hostLabel.slice(1);
}

export function scanPageLinks(
  links: ReadonlyArray<PageLink>,
  isGithubPage: boolean,
): PageScanResult {
  let bestGithubRelease: GithubReleaseLink | null = null;
  let directDmgName: string | null = null;
  let hasFlakeNixInDom = false;

  for (const link of links) {
    const href = link.href.trim();
    if (!href) continue;

    if (isGithubPage) {
      const lowerHref = href.toLowerCase();
      const lowerText = link.text.trim().toLowerCase();
      if (
        lowerText === "flake.nix" ||
        lowerHref.endsWith("/flake.nix")
      ) {
        hasFlakeNixInDom = true;
      }
    }

    const ghRelease = extractGithubReleaseFromHref(href);
    if (ghRelease && (!bestGithubRelease || ghRelease.score > bestGithubRelease.score)) {
      bestGithubRelease = ghRelease;
      continue;
    }

    if (!directDmgName) {
      try {
        const parsed = new URL(href);
        const filename = decodeURIComponent(
          parsed.pathname.split("/").filter(Boolean).pop() ?? "",
        );
        if (filename.toLowerCase().endsWith(".dmg") && scoreMacOsAsset(filename) >= 0) {
          directDmgName = filename;
        }
      } catch {
        // Ignore malformed hrefs
      }
    }
  }

  return {
    githubRelease: bestGithubRelease,
    directDmgName,
    hasFlakeNixInDom,
    appLogoUrl: null,
  };
}

export function scanDocument(doc: Document, isGithubPage: boolean): PageScanResult {
  const anchors = doc.querySelectorAll<HTMLAnchorElement>("a[href]");
  const links: PageLink[] = [];
  const limit = Math.min(anchors.length, 400);

  for (let i = 0; i < limit; i++) {
    const el = anchors[i];
    if (!el) continue;
    links.push({
      href: el.href,
      text: el.textContent ?? "",
    });
  }

  const result = scanPageLinks(links, isGithubPage);
  const logoElement = isGithubPage
    ? null
    : (doc.querySelector<HTMLLinkElement>('link[rel~="apple-touch-icon"]') ??
      doc.querySelector<HTMLLinkElement>('link[rel~="icon"]'));
  let appLogoUrl: string | null = null;
  if (logoElement?.href) {
    try {
      const logoUrl = new URL(logoElement.href, doc.baseURI);
      if (logoUrl.protocol === "https:" || logoUrl.protocol === "http:") {
        appLogoUrl = logoUrl.href;
      }
    } catch {
      appLogoUrl = null;
    }
  }

  return { ...result, appLogoUrl };
}
