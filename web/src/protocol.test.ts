import { describe, expect, it } from "bun:test";
import { Effect } from "effect";
import { HtmlServer } from "effect/ui/html";
import { App } from "./App";
import {
  buildHtmlSnippet,
  buildMarkdownSnippet,
  buildProtocolUrl,
  formatAppsJson,
} from "./data";

describe("protocol link builders", () => {
  it("builds a custom flake install URL", () => {
    expect(buildProtocolUrl("flake", "github:osbyrne/MacUp", "MacUp")).toBe(
      "nix-app-store://install?flake=github%3Aosbyrne%2FMacUp&name=MacUp",
    );
  });

  it("builds a nixpkgs install URL", () => {
    expect(buildProtocolUrl("nixpkgs", "raycast", "Raycast")).toBe(
      "nix-app-store://install?pkg=raycast&name=Raycast",
    );
  });

  it("omits empty display names from URLs", () => {
    expect(buildProtocolUrl("nixpkgs", "ghostty", "   ")).toBe(
      "nix-app-store://install?pkg=ghostty",
    );
  });

  it("formats HTML and Markdown embed snippets", () => {
    const url = "nix-app-store://install?pkg=raycast&name=Raycast";
    expect(buildHtmlSnippet(url, "Raycast")).toBe(
      `<a href="${url}">Download Raycast with Nix App Store</a>`,
    );
    expect(buildMarkdownSnippet(url, "Raycast")).toBe(
      `[Download Raycast with Nix App Store](${url})`,
    );
  });

  it("formats apps.json with sorted nixpkgs list", () => {
    const parsed = JSON.parse(formatAppsJson(["zed-editor", "raycast", "ghostty"])) as {
      version: number;
      nixpkgs: string[];
      flakes: string[];
    };
    expect(parsed).toEqual({
      version: 1,
      nixpkgs: ["ghostty", "raycast", "zed-editor"],
      flakes: [],
    });
  });
});

describe("EffectUI SSR", () => {
  it("renders the landing page without failures", async () => {
    const rendered = await Effect.runPromise(
      HtmlServer.renderToHtml(App, {}, { static: true }),
    );
    expect(rendered.failures).toHaveLength(0);
    expect(rendered.html).toContain("Nix App Store");
    expect(rendered.html).toContain("nix run github:osbyrne/nix-app-store");
    expect(rendered.html).toContain("nix-app-store://install");
  });
});
