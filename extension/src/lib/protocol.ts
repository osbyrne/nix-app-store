import { Schema } from "effect";

export const InstallKindSchema = Schema.Literals([
  "nixpkgs",
  "github",
  "flake",
  "search",
]);
export type InstallKind = typeof InstallKindSchema.Type;

export const InstallOptionSchema = Schema.Struct({
  kind: InstallKindSchema,
  /** Primary identifier: nixpkgs attr, owner/repo, github:owner/repo, or search query */
  target: Schema.String,
  /** Human-friendly display name */
  name: Schema.String,
  /** Short badge label like "nixpkgs", "GitHub Release", "Flake", or "Search" */
  badge: Schema.String,
  /** Optional version / tag or asset hint */
  detail: Schema.NullOr(Schema.String),
});
export type InstallOption = typeof InstallOptionSchema.Type;

export const ConfidenceSchema = Schema.Literals(["high", "medium"]);
export type Confidence = typeof ConfidenceSchema.Type;

export const DetectionResultSchema = Schema.Struct({
  appName: Schema.String,
  summary: Schema.String,
  hostname: Schema.String,
  confidence: ConfidenceSchema,
  primary: InstallOptionSchema,
  alternatives: Schema.Array(InstallOptionSchema),
});
export type DetectionResult = typeof DetectionResultSchema.Type;

export function buildProtocolUrl(option: InstallOption): string {
  const params = new URLSearchParams();

  switch (option.kind) {
    case "nixpkgs":
      params.set("pkg", option.target);
      if (option.name.trim()) params.set("name", option.name.trim());
      return `nix-app-store://install?${params.toString()}`;
    case "github":
      params.set("github", option.target);
      if (option.name.trim()) params.set("name", option.name.trim());
      return `nix-app-store://install?${params.toString()}`;
    case "flake":
      params.set("flake", option.target);
      if (option.name.trim()) params.set("name", option.name.trim());
      return `nix-app-store://install?${params.toString()}`;
    case "search":
      params.set("q", option.target);
      return `nix-app-store://search?${params.toString()}`;
  }
}

export function formatInstallCommand(option: InstallOption): string {
  switch (option.kind) {
    case "nixpkgs":
      return `nixpkgs#${option.target}`;
    case "github":
      return option.detail ? `github:${option.target} (${option.detail})` : `github:${option.target}`;
    case "flake":
      return option.target;
    case "search":
      return `search "${option.target}"`;
  }
}

export function actionLabelForOption(option: InstallOption): string {
  return option.kind === "search"
    ? "Search in Nix App Store"
    : "Download with Nix App Store";
}
