import { Schema } from "effect";

export const RouteSchema = Schema.Literals(["home", "demo", "publish", "privacy"]);
export type AppRoute = typeof RouteSchema.Type;

export function routeFromPathname(pathname: string): AppRoute {
  const normalized = pathname.replace(/\/+$/, "") || "/nixappstore/";
  if (normalized === "/nixappstore/demo") {
    return "demo";
  }
  if (normalized === "/nixappstore/publish") {
    return "publish";
  }
  if (normalized === "/nixappstore/privacy") {
    return "privacy";
  }
  return "home";
}

export function pathnameForRoute(route: AppRoute): string {
  switch (route) {
    case "home":
      return "/nixappstore/";
    case "demo":
      return "/nixappstore/demo";
    case "publish":
      return "/nixappstore/publish";
    case "privacy":
      return "/nixappstore/privacy";
  }
}

export interface RouteMeta {
  readonly route: AppRoute;
  readonly path: string;
  readonly title: string;
  readonly description: string;
  readonly canonicalUrl: string;
  readonly alternateMarkdown?: string;
}

export const SITE_ORIGIN = "https://osbyrne.me/nixappstore";

export const ROUTE_META: Record<AppRoute, RouteMeta> = {
  home: {
    route: "home",
    path: "/nixappstore/",
    title: "Nix App Store · The App Store for Nix on Mac",
    description:
      "Native macOS App Store for Determinate Nix and nix-darwin. Browse curated Mac apps and nixpkgs, manage apps.json declaratively with rollback, and embed one-click nix-app-store:// links.",
    canonicalUrl: `${SITE_ORIGIN}/`,
  },
  demo: {
    route: "demo",
    path: "/nixappstore/demo",
    title: "Demo · Nix App Store",
    description:
      "Watch how Nix App Store installs macOS apps declaratively in one click from any landing page.",
    canonicalUrl: `${SITE_ORIGIN}/demo`,
  },
  publish: {
    route: "publish",
    path: "/nixappstore/publish",
    title: "Publish & Embed Guide · Nix App Store",
    description:
      "Developer and LLM-readable guide to adding an Install with Nix App Store button and nix-app-store:// protocol link to any macOS app landing page, README, or Nix flake.",
    canonicalUrl: `${SITE_ORIGIN}/publish`,
    alternateMarkdown: "/nixappstore/publish.md",
  },
  privacy: {
    route: "privacy",
    path: "/nixappstore/privacy",
    title: "Privacy Policy · Nix App Store Chrome Extension",
    description:
      "Privacy policy for the Nix App Store Chrome Extension explaining local page detection, browser storage, and read-only GitHub API requests.",
    canonicalUrl: `${SITE_ORIGIN}/privacy`,
  },
};
