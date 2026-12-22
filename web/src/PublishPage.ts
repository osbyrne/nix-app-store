import type { Html } from "effect/ui/html";
import {
  buildHtmlSnippet,
  buildMarkdownSnippet,
  buildProtocolUrl,
  type ProtocolMode,
} from "./data";
import { BookIcon, CheckIcon, CopyIcon, SnowflakeIcon } from "./icons";
import {
  FLAKE_APP_SNIPPET,
  HTML_BUTTON_SNIPPET,
  MARKDOWN_BADGE_SNIPPET,
  PROTOCOL_PARAMS,
  PUBLISH_MARKDOWN_DOC,
  REACT_BUTTON_SNIPPET,
  TEST_PROTOCOL_COMMANDS,
} from "./publishDoc";
import { styles, sx } from "./sx";

export interface PublishViewModel {
  readonly copiedKey: string | null;
  readonly protocolMode: ProtocolMode;
  readonly protocolTarget: string;
  readonly protocolName: string;
  readonly snippetFormat: "html" | "markdown";
}

export interface PublishHandlers<M> {
  readonly onCopy: (key: string, text: string) => M;
  readonly onSelectProtocolMode: (mode: ProtocolMode) => M;
  readonly onUpdateProtocolTarget: (value: string) => M;
  readonly onUpdateProtocolName: (value: string) => M;
  readonly onSelectSnippetFormat: (format: "html" | "markdown") => M;
}

function renderCodeBlock<M>(
  h: Html.H<M>,
  title: string,
  copyKey: string,
  code: string,
  copiedKey: string | null,
  onCopy: (key: string, text: string) => M,
) {
  const isCopied = copiedKey === copyKey;
  return h.div.class(sx(styles.codeBlockWrap)).children(
    h.div.class(sx(styles.codeBlockHeader)).children(
      h.span(title),
      h.button
        .attr("type", "button")
        .class(sx(styles.copyButton, isCopied && styles.copyButtonCopied))
        .on("click", onCopy(copyKey, code))
        .children(isCopied ? "Copied" : "Copy"),
    ),
    h.pre.class(sx(styles.codeBlockPre)).children(h.code(code)),
  );
}

export function renderPublishPage<M>(
  h: Html.H<M>,
  model: PublishViewModel,
  handlers: PublishHandlers<M>,
) {
  const protocolUrl = buildProtocolUrl(
    model.protocolMode,
    model.protocolTarget,
    model.protocolName,
  );
  const generatedSnippet =
    model.snippetFormat === "html"
      ? buildHtmlSnippet(protocolUrl, model.protocolName)
      : buildMarkdownSnippet(protocolUrl, model.protocolName);

  const isMarkdownCopied = model.copiedKey === "publish-markdown";

  return h.main.children(
    h.section.class(sx(styles.pageHero)).children(
      h.span.class(sx(styles.pageEyebrow)).children(
        BookIcon(h, 14),
        "Publisher Tutorial · LLM-Readable",
      ),
      h.h1
        .class(sx(styles.pageTitle))
        .children('Add "Install with Nix App Store" to your app.'),
      h.p
        .class(sx(styles.pageIntro))
        .children(
          "Everything developers and coding agents need to publish a macOS Nix flake and embed a validated nix-app-store:// install button.",
        ),
    ),

    h.article.class(sx(styles.docContainer)).children(
      /* LLM-readable bar */
      h.aside
        .class(sx(styles.llmCallout))
        .attr("aria-label", "LLM-readable documentation options")
        .children(
          h.div.class(sx(styles.llmCalloutText)).children(
            h.span
              .class(sx(styles.llmCalloutTitle))
              .children("Machine-readable & LLM-friendly tutorial"),
            h.span
              .class(sx(styles.llmCalloutSub))
              .children(
                "Give this URL directly to your coding agent, fetch /publish with Accept: text/markdown, or copy the complete Markdown specification.",
              ),
          ),
          h.div.class(sx(styles.llmActions)).children(
            h.button
              .attr("type", "button")
              .class(
                sx(
                  styles.clankerCopyBtn,
                  isMarkdownCopied && styles.clankerCopyBtnCopied,
                ),
              )
              .on("click", handlers.onCopy("publish-markdown", PUBLISH_MARKDOWN_DOC))
              .children(
                isMarkdownCopied ? CheckIcon(h, 13) : CopyIcon(h, 13),
                isMarkdownCopied ? "Copied Markdown" : "Copy as Markdown",
              ),
            h.a
              .class(sx(styles.link, styles.clankerCopyBtn))
              .attr("href", "/publish.md")
              .children("Raw /publish.md"),
            h.a
              .class(sx(styles.link, styles.clankerCopyBtn))
              .attr("href", "/llms.txt")
              .children("/llms.txt"),
          ),
        ),

      /* Section 0: Quick Start Checklist */
      h.section.id("quick-start").class(sx(styles.docSection)).children(
        h.h2.class(sx(styles.docH2)).children("Quick Start Checklist"),
        h.p
          .class(sx(styles.docParagraph))
          .children(
            "Adding one-click Nix App Store installs requires no central registry approval or backend integration. Follow these four steps:",
          ),
        h.ol.class(sx(styles.docOrderedList)).children(
          h.li.children(
            h.strong("Choose your package source: "),
            "Use an existing ",
            h.code.class(sx(styles.inlineCode)).children("nixpkgs"),
            " attribute (for example ",
            h.code.class(sx(styles.inlineCode)).children("raycast"),
            " or ",
            h.code.class(sx(styles.inlineCode)).children("ghostty"),
            "), or publish a Nix flake exporting ",
            h.code.class(sx(styles.inlineCode)).children("packages.aarch64-darwin.default"),
            " with your ",
            h.code.class(sx(styles.inlineCode)).children(".app"),
            " bundle in ",
            h.code.class(sx(styles.inlineCode)).children("$out/Applications/"),
            ".",
          ),
          h.li.children(
            h.strong("Build a valid protocol URL: "),
            "Encode query parameters with ",
            h.code.class(sx(styles.inlineCode)).children("URLSearchParams"),
            " using ",
            h.code.class(sx(styles.inlineCode)).children("nix-app-store://install?flake=...&name=..."),
            " or ",
            h.code.class(sx(styles.inlineCode)).children("nix-app-store://install?pkg=...&name=..."),
            ".",
          ),
          h.li.children(
            h.strong("Embed the button and fallback link: "),
            "Render a standard anchor tag pointing to the ",
            h.code.class(sx(styles.inlineCode)).children("nix-app-store://"),
            " URL, and place a small helper link to ",
            h.code.class(sx(styles.inlineCode)).children("https://nixappstore.osbyrne.workers.dev/"),
            " for visitors who have not installed Nix App Store yet.",
          ),
          h.li.children(
            h.strong("Test locally on macOS: "),
            "Run ",
            h.code.class(sx(styles.inlineCode)).children('open "nix-app-store://install?..."'),
            " and confirm the native confirmation dialog shows the expected display name, source URL, and output attribute.",
          ),
        ),
      ),

      /* Section 1: Interactive Link & Button Generator */
      h.section.id("generator").class(sx(styles.docSection)).children(
        h.h2.class(sx(styles.docH2)).children("1. Generate Your Install Link"),
        h.p
          .class(sx(styles.docParagraph))
          .children(
            "Enter your custom flake reference or nixpkgs attribute to generate a percent-encoded URL and ready-to-paste embed snippet.",
          ),
        h.div.class(sx(styles.protocolWrap)).children(
          h.div.class(sx(styles.protocolCol)).children(
            h.div.class(sx(styles.modeRow)).children(
              h.button
                .attr("type", "button")
                .class(sx(styles.modeBtn, model.protocolMode === "flake" && styles.modeBtnActive))
                .on("click", handlers.onSelectProtocolMode("flake"))
                .children("Custom Flake"),
              h.button
                .attr("type", "button")
                .class(
                  sx(styles.modeBtn, model.protocolMode === "nixpkgs" && styles.modeBtnActive),
                )
                .on("click", handlers.onSelectProtocolMode("nixpkgs"))
                .children("nixpkgs Package"),
            ),
            h.label.class(sx(styles.fieldLabel)).children(
              model.protocolMode === "flake" ? "Flake Reference" : "nixpkgs Attribute",
              h.input
                .attr("type", "text")
                .class(sx(styles.fieldInput))
                .value(model.protocolTarget)
                .on("input", ({ value }) => handlers.onUpdateProtocolTarget(value)),
            ),
            h.label.class(sx(styles.fieldLabel)).children(
              "Display Name",
              h.input
                .attr("type", "text")
                .class(sx(styles.fieldInput))
                .value(model.protocolName)
                .on("input", ({ value }) => handlers.onUpdateProtocolName(value)),
            ),
            h.div.class(sx(styles.commandBox)).children(
              h.code.class(sx(styles.commandCode)).children(protocolUrl),
              h.button
                .attr("type", "button")
                .class(
                  sx(
                    styles.copyButton,
                    model.copiedKey === "publish-protocol-url" && styles.copyButtonCopied,
                  ),
                )
                .on("click", handlers.onCopy("publish-protocol-url", protocolUrl))
                .children(model.copiedKey === "publish-protocol-url" ? "Copied" : "Copy URL"),
            ),
          ),
          h.div.class(sx(styles.protocolCol)).children(
            h.div.class(sx(styles.previewStage)).children(
              h.span.class(sx(styles.previewLabel)).children("Live Button Preview"),
              h.a.class(sx(styles.nixBadgeLink)).attr("href", protocolUrl).children(
                SnowflakeIcon(h, 18),
                `Install ${model.protocolName.trim() || "App"} with Nix App Store`,
              ),
            ),
            h.div.class(sx(styles.codeBlockWrap)).children(
              h.div.class(sx(styles.codeBlockHeader)).children(
                h.div.class(sx(styles.modeRow)).children(
                  h.button
                    .attr("type", "button")
                    .class(
                      sx(
                        styles.modeBtn,
                        model.snippetFormat === "html" && styles.modeBtnActive,
                      ),
                    )
                    .on("click", handlers.onSelectSnippetFormat("html"))
                    .children("HTML"),
                  h.button
                    .attr("type", "button")
                    .class(
                      sx(
                        styles.modeBtn,
                        model.snippetFormat === "markdown" && styles.modeBtnActive,
                      ),
                    )
                    .on("click", handlers.onSelectSnippetFormat("markdown"))
                    .children("Markdown"),
                ),
                h.button
                  .attr("type", "button")
                  .class(
                    sx(
                      styles.copyButton,
                      model.copiedKey === "publish-protocol-snippet" && styles.copyButtonCopied,
                    ),
                  )
                  .on("click", handlers.onCopy("publish-protocol-snippet", generatedSnippet))
                  .children(model.copiedKey === "publish-protocol-snippet" ? "Copied" : "Copy"),
              ),
              h.pre.class(sx(styles.codeBlockPre)).children(h.code(generatedSnippet)),
            ),
          ),
        ),
      ),

      /* Section 2: Protocol Specification */
      h.section.id("protocol-spec").class(sx(styles.docSection)).children(
        h.h2.class(sx(styles.docH2)).children("2. nix-app-store:// Protocol Specification"),
        h.p
          .class(sx(styles.docParagraph))
          .children(
            "Nix App Store registers the custom URL scheme nix-app-store:// in its macOS Info.plist and parses links strictly in URLSchemeHandler.swift before presenting any UI.",
          ),
        h.h3.class(sx(styles.docH3)).children("Supported Install URL Forms"),
        h.div.class(sx(styles.docGrid)).children(
          h.div.class(sx(styles.docMiniCard)).children(
            h.strong("Custom flake (default package)"),
            h.code
              .class(sx(styles.inlineCode))
              .children("nix-app-store://install?flake=github%3Aowner%2Frepo&name=My%20App"),
          ),
          h.div.class(sx(styles.docMiniCard)).children(
            h.strong("Custom flake (named output via pkg or #attr)"),
            h.code
              .class(sx(styles.inlineCode))
              .children("nix-app-store://install?flake=github%3Aowner%2Frepo&pkg=my-app&name=My%20App"),
          ),
          h.div.class(sx(styles.docMiniCard)).children(
            h.strong("Official nixpkgs package"),
            h.code
              .class(sx(styles.inlineCode))
              .children("nix-app-store://install?pkg=raycast&name=Raycast"),
          ),
          h.div.class(sx(styles.docMiniCard)).children(
            h.strong("nixpkgs path shorthand"),
            h.code.class(sx(styles.inlineCode)).children("nix-app-store://install/raycast"),
          ),
        ),
        h.h3.class(sx(styles.docH3)).children("Query Parameters and Validation Rules"),
        h.div.class(sx(styles.tableWrap)).children(
          h.table.class(sx(styles.specTable)).children(
            h.thead.children(
              h.tr.children(
                h.th.class(sx(styles.specTh)).children("Parameter"),
                h.th.class(sx(styles.specTh)).children("Aliases"),
                h.th.class(sx(styles.specTh)).children("Requirement"),
                h.th.class(sx(styles.specTh)).children("Validation Rules"),
                h.th.class(sx(styles.specTh)).children("Example"),
              ),
            ),
            h.tbody.children(
              ...PROTOCOL_PARAMS.map((param) =>
                h.tr.children(
                  h.td.class(sx(styles.specTd)).children(
                    h.code.class(sx(styles.inlineCode)).children(param.name),
                  ),
                  h.td.class(sx(styles.specTd)).children(param.aliases),
                  h.td.class(sx(styles.specTd)).children(param.required),
                  h.td.class(sx(styles.specTd)).children(param.rules),
                  h.td.class(sx(styles.specTd)).children(
                    h.code.class(sx(styles.inlineCode)).children(param.example),
                  ),
                ),
              ),
            ),
          ),
        ),
        h.h3.class(sx(styles.docH3)).children("Other Supported Actions"),
        h.p
          .class(sx(styles.docParagraph))
          .children(
            "In addition to install, you can link directly to ",
            h.code.class(sx(styles.inlineCode)).children("nix-app-store://updates"),
            ", ",
            h.code.class(sx(styles.inlineCode)).children("nix-app-store://installed"),
            ", ",
            h.code.class(sx(styles.inlineCode)).children("nix-app-store://setup"),
            ", or ",
            h.code.class(sx(styles.inlineCode)).children("nix-app-store://search?q=ghostty"),
            ".",
          ),
      ),

      /* Section 3: Packaging a macOS App Flake */
      h.section.id("flake-packaging").class(sx(styles.docSection)).children(
        h.h2.class(sx(styles.docH2)).children("3. Package Your macOS App as a Nix Flake"),
        h.p
          .class(sx(styles.docParagraph))
          .children(
            "When a user confirms a third-party flake install, Nix App Store adds your flake URL as an input in ~/.config/nix-app-store/flake.nix, records it in apps.json, resolves packages.<system>.<outputAttr> (defaulting to default), and runs darwin-rebuild switch. Any .app bundle inside $out/Applications/ is automatically linked into /Applications/Nix Apps/.",
          ),
        renderCodeBlock(
          h,
          "flake.nix (minimal macOS .app package)",
          "publish-flake-nix",
          FLAKE_APP_SNIPPET,
          model.copiedKey,
          handlers.onCopy,
        ),
      ),

      /* Section 4: Embedding the Button */
      h.section.id("embed-button").class(sx(styles.docSection)).children(
        h.h2.class(sx(styles.docH2)).children('4. Embed the "Install with Nix App Store" Button'),
        h.p
          .class(sx(styles.docParagraph))
          .children(
            "Always percent-encode query parameters with URLSearchParams, escape & as &amp; inside HTML attributes, and include a subtle helper link to https://nixappstore.osbyrne.workers.dev/ for visitors who have not installed Nix App Store yet.",
          ),
        h.h3.class(sx(styles.docH3)).children("Plain HTML Button"),
        renderCodeBlock(
          h,
          "index.html",
          "publish-html-btn",
          HTML_BUTTON_SNIPPET,
          model.copiedKey,
          handlers.onCopy,
        ),
        h.h3.class(sx(styles.docH3)).children("React / TypeScript Component"),
        renderCodeBlock(
          h,
          "InstallWithNixButton.tsx",
          "publish-react-btn",
          REACT_BUTTON_SNIPPET,
          model.copiedKey,
          handlers.onCopy,
        ),
        h.h3.class(sx(styles.docH3)).children("GitHub README Markdown"),
        renderCodeBlock(
          h,
          "README.md",
          "publish-md-btn",
          MARKDOWN_BADGE_SNIPPET,
          model.copiedKey,
          handlers.onCopy,
        ),
      ),

      /* Section 5: Security & Testing */
      h.section.id("verify").class(sx(styles.docSection)).children(
        h.h2.class(sx(styles.docH2)).children("5. Security Model & Local Testing"),
        h.p
          .class(sx(styles.docParagraph))
          .children(
            "Every incoming install link is validated against strict scheme and character allowlists (disallowing path:, file://, whitespace, and shell metacharacters) and always opens a confirmation sheet before executing Nix. If darwin-rebuild fails or Touch ID is canceled, apps.json and flake.nix roll back automatically.",
          ),
        renderCodeBlock(
          h,
          "Terminal (macOS verification)",
          "publish-test-cmds",
          TEST_PROTOCOL_COMMANDS,
          model.copiedKey,
          handlers.onCopy,
        ),
      ),
    ),
  );
}
