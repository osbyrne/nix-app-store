import { Effect, Schema } from "effect";
import { Command, Component, Subscription, UiSchema } from "effect/ui";
import { Html } from "effect/ui/html";
import {
  CHROME_EXTENSION_URL,
  CLANKER_INSTALL_PROMPT,
  DARWIN_MODULE_SNIPPET,
  DEFAULT_DMG_DOWNLOAD_URL,
  EXTENSION_BAR_DISMISSED_STORAGE_KEY,
  FAQ_ITEMS,
  FEATURES,
  LATEST_RELEASE_API_URL,
  NIX_BUILD_CMD,
  NIX_RUN_CMD,
  REPO_URL,
  buildHtmlSnippet,
  buildMarkdownSnippet,
  buildProtocolUrl,
  extractLatestDmgRelease,
  protocolModes,
  protocolOptions,
  type ProtocolMode,
} from "./data";
import { renderDemoPage } from "./DemoPage";
import {
  ArrowRightIcon,
  CheckIcon,
  ChromeIcon,
  CloseIcon,
  CopyIcon,
  DownloadIcon,
  LayersIcon,
  PlayIcon,
  SnowflakeIcon,
  TerminalIcon,
} from "./icons";
import { AttachExtensionTagPhysics } from "./extensionTagMount";
import { renderPrivacyPage } from "./PrivacyPage";
import { renderPublishPage } from "./PublishPage";
import {
  ROUTE_META,
  RouteSchema,
  pathnameForRoute,
  routeFromPathname,
  type AppRoute,
} from "./routes";
import { marker, styles, sx } from "./sx";

const ProtocolModeSchema = Schema.Literals(protocolModes);
const SnippetFormatSchema = Schema.Literals(["html", "markdown"]);

const Props = Schema.Struct({
  initialRoute: RouteSchema,
});

const Model = Schema.Struct({
  currentRoute: RouteSchema,
  copiedKey: Schema.NullOr(Schema.String),
  protocolMode: ProtocolModeSchema,
  protocolTarget: Schema.String,
  protocolName: Schema.String,
  snippetFormat: SnippetFormatSchema,
  latestReleaseVersion: Schema.NullOr(Schema.String),
  latestDmgName: Schema.NullOr(Schema.String),
  extensionBarDismissed: Schema.Boolean,
});

type AppModel = typeof Model.Type;

const Message = UiSchema.TaggedEnum({
  NavigatedToRoute: { route: RouteSchema },
  SyncedRouteFromHistory: { route: RouteSchema },
  RequestedCopy: { key: Schema.String, text: Schema.String },
  SucceededCopy: { key: Schema.String },
  FailedCopy: {},
  ClearedCopied: { key: Schema.String },
  SelectedProtocolMode: { mode: ProtocolModeSchema },
  UpdatedProtocolTarget: { value: Schema.String },
  UpdatedProtocolName: { value: Schema.String },
  SelectedSnippetFormat: { format: SnippetFormatSchema },
  LoadedLatestRelease: {
    version: Schema.NullOr(Schema.String),
    dmgUrl: Schema.String,
    dmgName: Schema.NullOr(Schema.String),
  },
  FailedLatestRelease: {},
  DismissedExtensionBar: {},
  SyncedExtensionBarDismissed: { dismissed: Schema.Boolean },
});

type AppMessage = typeof Message.Type;

const CopyText = Command.make(
  "CopyText",
  { args: { key: Schema.String, text: Schema.String } },
  ({ key, text }) =>
    Effect.tryPromise(() => navigator.clipboard.writeText(text)).pipe(
      Effect.match({
        onSuccess: () => Message.SucceededCopy({ key }),
        onFailure: () => Message.FailedCopy(),
      }),
    ),
);

const ResetCopied = Command.make(
  "ResetCopied",
  { args: { key: Schema.String } },
  ({ key }) => Effect.sleep("1800 millis").pipe(Effect.as(Message.ClearedCopied({ key }))),
);

const PushBrowserRoute = Command.make(
  "PushBrowserRoute",
  { args: { route: RouteSchema } },
  ({ route }) =>
    Effect.sync(() => {
      if (typeof window !== "undefined") {
        const nextPath = pathnameForRoute(route);
        if (window.location.pathname !== nextPath) {
          window.history.pushState({ route }, "", nextPath);
        }
        document.title = ROUTE_META[route].title;
        window.scrollTo({ top: 0, behavior: "instant" as ScrollBehavior });
      }
      return Component.noop;
    }),
);

const SyncDocumentTitle = Command.make(
  "SyncDocumentTitle",
  { args: { route: RouteSchema } },
  ({ route }) =>
    Effect.sync(() => {
      if (typeof document !== "undefined") {
        document.title = ROUTE_META[route].title;
      }
      return Component.noop;
    }),
);

const FetchLatestRelease = Command.make("FetchLatestRelease", {}, () => {
  if (typeof window === "undefined") {
    return Effect.succeed(Message.FailedLatestRelease());
  }
  return Effect.tryPromise(async () => {
    try {
      const res = await fetch("/nixappstore/api/latest-release", {
        headers: { Accept: "application/json" },
      });
      if (res.ok) {
        const data = (await res.json()) as {
          version?: unknown;
          dmgUrl?: unknown;
          dmgName?: unknown;
        };
        if (typeof data.dmgUrl === "string" && data.dmgUrl.length > 0) {
          return {
            version: typeof data.version === "string" ? data.version : null,
            dmgUrl: data.dmgUrl,
            dmgName: typeof data.dmgName === "string" ? data.dmgName : null,
          };
        }
      }
    } catch {
      // Fall back to GitHub Releases API in local dev without Worker
    }

    const ghRes = await fetch(LATEST_RELEASE_API_URL, {
      headers: { Accept: "application/vnd.github+json" },
    });
    if (!ghRes.ok) {
      throw new Error(`GitHub API HTTP ${ghRes.status}`);
    }
    return extractLatestDmgRelease(await ghRes.json());
  }).pipe(
    Effect.match({
      onSuccess: (release) => Message.LoadedLatestRelease(release),
      onFailure: () => Message.FailedLatestRelease(),
    }),
  );
});

const PersistExtensionBarDismissal = Command.make(
  "PersistExtensionBarDismissal",
  {},
  () =>
    Effect.sync(() => {
      if (typeof window !== "undefined") {
        try {
          window.localStorage.setItem(EXTENSION_BAR_DISMISSED_STORAGE_KEY, "1");
        } catch {
          // Storage can be unavailable in private browsing; dismissal still applies.
        }
      }
      return Component.noop;
    }),
);

const ExtensionBarDismissalSubscription = Subscription.direct<null, AppMessage>(
  "extension-bar-dismissal",
  undefined,
  null,
  (_context, controls) => {
    if (typeof window === "undefined") {
      return () => {};
    }
    return {
      start: () => {
        try {
          if (window.localStorage.getItem(EXTENSION_BAR_DISMISSED_STORAGE_KEY) === "1") {
            controls.emit(Message.SyncedExtensionBarDismissed({ dismissed: true }));
          }
        } catch {
          // Ignore storage errors and leave the mobile top bar visible.
        }
      },
      close: () => {},
    };
  },
);

const PopStateSubscription = Subscription.direct<null, AppMessage>(
  "browser-popstate",
  undefined,
  null,
  (_context, controls) => {
    if (typeof window === "undefined") {
      return () => {};
    }
    const listener = () => {
      const nextRoute = routeFromPathname(window.location.pathname);
      controls.emit(Message.SyncedRouteFromHistory({ route: nextRoute }));
    };
    window.addEventListener("popstate", listener);
    return () => {
      window.removeEventListener("popstate", listener);
    };
  },
);

function isPrimaryNavClick(e: {
  readonly button: number;
  readonly meta: boolean;
  readonly ctrl: boolean;
  readonly shift: boolean;
  readonly alt: boolean;
}): boolean {
  return e.button === 0 && !e.meta && !e.ctrl && !e.shift && !e.alt;
}

function renderHomePage(h: Html.H<AppMessage>, model: AppModel) {
  const protocolUrl = buildProtocolUrl(
    model.protocolMode,
    model.protocolTarget,
    model.protocolName,
  );
  const snippetText =
    model.snippetFormat === "html"
      ? buildHtmlSnippet(protocolUrl, model.protocolName)
      : buildMarkdownSnippet(protocolUrl, model.protocolName);

  return h.main.children(
    /* Hero */
    h.section.class(sx(styles.hero)).children(
      h.h1.class(sx(styles.title)).children("The App Store", h.br, "for Nix on Mac."),
      h.p
        .class(sx(styles.intro))
        .children("App store convenience on Nix-solid foundations"),
      h.div.class(sx(styles.heroActions)).children(
        h.div.class(sx(styles.heroActionRow)).children(
          h.a
            .class(sx(styles.link, styles.primaryDownloadPill))
            .attrs({
              href: DEFAULT_DMG_DOWNLOAD_URL,
              ...(model.latestDmgName ? { download: model.latestDmgName } : {}),
            })
            .children(
              DownloadIcon(h, 18),
              model.latestReleaseVersion
                ? `Download ${model.latestReleaseVersion}`
                : "Download for macOS",
              h.span.class(sx(styles.downloadBadge)).children(".dmg"),
            ),
          h.a
            .class(sx(styles.link, styles.secondaryPill))
            .attr("href", "/nixappstore/demo")
            .on(
              "click",
              (e) =>
                isPrimaryNavClick(e)
                  ? Message.NavigatedToRoute({ route: "demo" })
                  : undefined,
              { preventDefault: true },
            )
            .children(PlayIcon(h, 15), "See Demo"),
        ),
        h.p.class(sx(styles.clankerSubtext)).children(
          "or, copy this prompt for your clanker to install it with nix",
          h.button
            .attr("type", "button")
            .attr("aria-label", "Copy prompt to install Nix App Store with idiomatic Nix")
            .class(
              sx(
                styles.clankerCopyBtn,
                model.copiedKey === "clanker-prompt" && styles.clankerCopyBtnCopied,
              ),
            )
            .on(
              "click",
              Message.RequestedCopy({
                key: "clanker-prompt",
                text: CLANKER_INSTALL_PROMPT,
              }),
            )
            .children(
              model.copiedKey === "clanker-prompt" ? CheckIcon(h, 13) : CopyIcon(h, 13),
              model.copiedKey === "clanker-prompt" ? "Copied" : "Copy prompt",
            ),
        ),
      ),
    ),

    h.picture.class(sx(styles.window)).children(
      h.source.attrs({
        media: "(prefers-color-scheme: dark)",
        srcset: "/nixappstore/store-dark.webp",
      }),
      h.img.class(sx(styles.windowImage)).attrs({
        src: "/nixappstore/store-light.webp",
        alt: "Nix App Store on macOS showing the search field and installed apps",
        width: "1960",
        height: "1360",
      }),
    ),

    /* Features */
    h.section.id("features").class(sx(styles.section)).children(
      h.div.class(sx(styles.sectionHead)).children(
        h.h2.class(sx(styles.heading)).children("Declarative macOS apps, without the friction."),
        h.p
          .class(sx(styles.sectionSub))
          .children(
            "All the reproducibility of Nix flakes wrapped in a fast, native macOS interface.",
          ),
      ),
      h.div.class(sx(styles.featureTextGrid)).children(
        ...FEATURES.map((feature) =>
          h.div.class(sx(styles.featureTextItem)).children(
            h.h3.class(sx(styles.featureTextTitle)).children(feature.title),
            h.p.class(sx(styles.featureTextBody)).children(feature.body),
          ),
        ),
      ),
    ),

    /* Interactive nix-app-store:// Protocol Builder */
    h.section.id("protocol").class(sx(styles.section)).children(
      h.div.class(sx(styles.sectionHead)).children(
        h.h2.class(sx(styles.heading)).children("Install apps with one click."),
        h.p
          .class(sx(styles.sectionSub))
          .children(
            'Embed a "Download with Nix App Store" button on any landing page or README. Every link is validated and opens a confirmation sheet before running Nix.',
          ),
      ),
      h.div.class(sx(styles.protocolWrap)).children(
        h.div.class(sx(styles.protocolCol)).children(
          h.div.class(sx(styles.modeRow)).children(
            ...protocolModes.map((mode) =>
              h.button
                .attr("type", "button")
                .class(sx(styles.modeBtn, model.protocolMode === mode && styles.modeBtnActive))
                .on("click", Message.SelectedProtocolMode({ mode }))
                .children(protocolOptions[mode].label),
            ),
          ),
          h.label.class(sx(styles.fieldLabel)).children(
            protocolOptions[model.protocolMode].field,
            h.input
              .attr("type", "text")
              .class(sx(styles.fieldInput))
              .value(model.protocolTarget)
              .on("input", ({ value }) => Message.UpdatedProtocolTarget({ value })),
          ),
          h.label.class(sx(styles.fieldLabel)).children(
            "Display Name",
            h.input
              .attr("type", "text")
              .class(sx(styles.fieldInput))
              .value(model.protocolName)
              .on("input", ({ value }) => Message.UpdatedProtocolName({ value })),
          ),
          h.div.class(sx(styles.commandBox)).children(
            h.code.class(sx(styles.commandCode)).children(protocolUrl),
            h.button
              .attr("type", "button")
              .class(
                sx(
                  styles.copyButton,
                  model.copiedKey === "protocol-url" && styles.copyButtonCopied,
                ),
              )
              .on("click", Message.RequestedCopy({ key: "protocol-url", text: protocolUrl }))
              .children(model.copiedKey === "protocol-url" ? "Copied" : "Copy URL"),
          ),
          h.a
            .class(sx(styles.link, styles.demoNextHintBtn))
            .attr("href", "/nixappstore/publish")
            .on(
              "click",
              (e) =>
                isPrimaryNavClick(e)
                  ? Message.NavigatedToRoute({ route: "publish" })
                  : undefined,
              { preventDefault: true },
            )
            .children("Read the full Publish tutorial", ArrowRightIcon(h, 14)),
        ),
        h.div.class(sx(styles.protocolCol)).children(
          h.div.class(sx(styles.previewStage)).children(
            h.span.class(sx(styles.previewLabel)).children("Live Button Preview"),
            h.a.class(sx(styles.nixBadgeLink)).attr("href", protocolUrl).children(
              SnowflakeIcon(h, 18),
              `Download ${model.protocolName.trim() || "App"} with Nix App Store`,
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
                  .on("click", Message.SelectedSnippetFormat({ format: "html" }))
                  .children("HTML"),
                h.button
                  .attr("type", "button")
                  .class(
                    sx(
                      styles.modeBtn,
                      model.snippetFormat === "markdown" && styles.modeBtnActive,
                    ),
                  )
                  .on("click", Message.SelectedSnippetFormat({ format: "markdown" }))
                  .children("Markdown"),
              ),
              h.button
                .attr("type", "button")
                .class(
                  sx(
                    styles.copyButton,
                    model.copiedKey === "protocol-snippet" && styles.copyButtonCopied,
                  ),
                )
                .on(
                  "click",
                  Message.RequestedCopy({ key: "protocol-snippet", text: snippetText }),
                )
                .children(model.copiedKey === "protocol-snippet" ? "Copied" : "Copy"),
            ),
            h.pre.class(sx(styles.codeBlockPre)).children(h.code(snippetText)),
          ),
        ),
      ),
    ),

    /* Install & Existing Dotfiles */
    h.section.id("install").class(sx(styles.section)).children(
      h.div.class(sx(styles.sectionHead)).children(
        h.h2.class(sx(styles.heading)).children("Get started in seconds."),
        h.p
          .class(sx(styles.sectionSub))
          .children(
            "Run directly from the flake, or wire the darwin module into your existing dotfiles.",
          ),
      ),
      h.div.class(sx(styles.twoColGrid)).children(
        h.article.class(sx(styles.card)).children(
          h.div.class(sx(styles.cardHeader)).children(
            h.div.class(sx(styles.cardTitleGroup)).children(
              h.span
                .class(sx(styles.cardIcon))
                .attr("aria-hidden", "true")
                .children(TerminalIcon(h, 20)),
              h.div.children(
                h.h3.class(sx(styles.cardTitle)).children("Run or Build with Nix"),
                h.p.class(sx(styles.cardMeta)).children("macOS · Apple Silicon & Intel"),
              ),
            ),
            h.span.class(sx(styles.pillTag)).children("Flake"),
          ),
          h.p
            .class(sx(styles.cardBody))
            .children(
              "Launch Nix App Store immediately from GitHub or build the signed .app bundle locally.",
            ),
          h.div.class(sx(styles.commandBox)).children(
            h.code.class(sx(styles.commandCode)).children(NIX_RUN_CMD),
            h.button
              .attr("type", "button")
              .class(
                sx(styles.copyButton, model.copiedKey === "run-cmd" && styles.copyButtonCopied),
              )
              .on("click", Message.RequestedCopy({ key: "run-cmd", text: NIX_RUN_CMD }))
              .children(model.copiedKey === "run-cmd" ? "Copied" : "Copy"),
          ),
          h.div.class(sx(styles.commandBox)).children(
            h.code.class(sx(styles.commandCode)).children(NIX_BUILD_CMD),
            h.button
              .attr("type", "button")
              .class(
                sx(
                  styles.copyButton,
                  model.copiedKey === "build-cmd" && styles.copyButtonCopied,
                ),
              )
              .on("click", Message.RequestedCopy({ key: "build-cmd", text: NIX_BUILD_CMD }))
              .children(model.copiedKey === "build-cmd" ? "Copied" : "Copy"),
          ),
          h.div.class(sx(styles.cardActions)).children(
            h.a
              .class(sx(styles.link, styles.cardButton))
              .attrs({ href: REPO_URL, target: "_blank", rel: "noopener noreferrer" })
              .children("View on GitHub ↗"),
            h.a
              .class(sx(styles.link, styles.cardButtonSecondary))
              .attrs({
                href: `${REPO_URL}/blob/main/flake.nix`,
                target: "_blank",
                rel: "noopener noreferrer",
              })
              .children("flake.nix ↗"),
          ),
        ),

        h.article.class(sx(styles.card)).children(
          h.div.class(sx(styles.cardHeader)).children(
            h.div.class(sx(styles.cardTitleGroup)).children(
              h.span
                .class(sx(styles.cardIcon))
                .attr("aria-hidden", "true")
                .children(LayersIcon(h, 20)),
              h.div.children(
                h.h3.class(sx(styles.cardTitle)).children("Use with Existing Dotfiles"),
                h.p.class(sx(styles.cardMeta)).children("nix-darwin module"),
              ),
            ),
            h.span.class(sx(styles.pillTag)).children("darwinModule"),
          ),
          h.div.class(sx(styles.codeBlockWrap)).children(
            h.div.class(sx(styles.codeBlockHeader)).children(
              h.span("flake.nix"),
              h.button
                .attr("type", "button")
                .class(
                  sx(
                    styles.copyButton,
                    model.copiedKey === "darwin-module" && styles.copyButtonCopied,
                  ),
                )
                .on(
                  "click",
                  Message.RequestedCopy({
                    key: "darwin-module",
                    text: DARWIN_MODULE_SNIPPET,
                  }),
                )
                .children(model.copiedKey === "darwin-module" ? "Copied" : "Copy"),
            ),
            h.pre.class(sx(styles.codeBlockPre)).children(h.code(DARWIN_MODULE_SNIPPET)),
          ),
        ),
      ),
    ),

    /* FAQ */
    h.section
      .id("faq")
      .class(sx(styles.faq))
      .attr("aria-label", "Frequently asked questions")
      .children(
        ...FAQ_ITEMS.map((item) =>
          h.details.class(sx(styles.details, marker)).children(
            h.summary.class(sx(styles.summary)).children(item.question),
            item.answer,
          ),
        ),
      ),
  );
}

export const App = Html.component({
  name: "NixAppStoreLanding",
  props: Props,
  model: Model,
  message: Message,
}).make({
  init: ($) =>
    $.set({
      currentRoute: $.props.initialRoute,
      copiedKey: null,
      protocolMode: "flake" as ProtocolMode,
      protocolTarget: "github:osbyrne/MacUp",
      protocolName: "MacUp",
      snippetFormat: "html" as const,
      latestReleaseVersion: null,
      latestDmgName: null,
      extensionBarDismissed: false,
    }).run(FetchLatestRelease.make({})),
  subscriptions: () => [PopStateSubscription, ExtensionBarDismissalSubscription],
  update: {
    NavigatedToRoute: ($, { route }) =>
      $.evolve({
        currentRoute: () => route,
      }).run(PushBrowserRoute.make({ route })),
    SyncedRouteFromHistory: ($, { route }) =>
      $.evolve({ currentRoute: () => route }).run(SyncDocumentTitle.make({ route })),
    RequestedCopy: ($, { key, text }) => $.run(CopyText.make({ key, text })),
    SucceededCopy: ($, { key }) =>
      $.evolve({ copiedKey: () => key }).run(ResetCopied.make({ key })),
    FailedCopy: ($) => $.model,
    ClearedCopied: ($, { key }) =>
      $.model.copiedKey === key ? $.evolve({ copiedKey: () => null }) : $.model,
    SelectedProtocolMode: ($, { mode }) =>
      $.evolve({
        protocolMode: () => mode,
        protocolTarget: () => protocolOptions[mode].target,
        protocolName: () => protocolOptions[mode].name,
      }),
    UpdatedProtocolTarget: ($, { value }) => $.evolve({ protocolTarget: () => value }),
    UpdatedProtocolName: ($, { value }) => $.evolve({ protocolName: () => value }),
    SelectedSnippetFormat: ($, { format }) => $.evolve({ snippetFormat: () => format }),
    LoadedLatestRelease: ($, { version, dmgName }) =>
      $.evolve({
        latestReleaseVersion: () => version,
        latestDmgName: () => dmgName,
      }),
    FailedLatestRelease: ($) => $.model,
    DismissedExtensionBar: ($) =>
      $.evolve({ extensionBarDismissed: () => true }).run(
        PersistExtensionBarDismissal.make({}),
      ),
    SyncedExtensionBarDismissed: ($, { dismissed }) =>
      dismissed && !$.model.extensionBarDismissed
        ? $.evolve({ extensionBarDismissed: () => true })
        : $.model,
  },
  view: (h, model) => {
    const navRouteHandler = (route: AppRoute) =>
      (e: {
        readonly button: number;
        readonly meta: boolean;
        readonly ctrl: boolean;
        readonly shift: boolean;
        readonly alt: boolean;
      }) => (isPrimaryNavClick(e) ? Message.NavigatedToRoute({ route }) : undefined);

    const mainContent =
      model.currentRoute === "demo"
        ? renderDemoPage(
            h,
            (route) => Message.NavigatedToRoute({ route }),
            isPrimaryNavClick,
          )
        : model.currentRoute === "publish"
          ? renderPublishPage(h, model, {
              onCopy: (key, text) => Message.RequestedCopy({ key, text }),
              onSelectProtocolMode: (mode) => Message.SelectedProtocolMode({ mode }),
              onUpdateProtocolTarget: (value) => Message.UpdatedProtocolTarget({ value }),
              onUpdateProtocolName: (value) => Message.UpdatedProtocolName({ value }),
              onSelectSnippetFormat: (format) => Message.SelectedSnippetFormat({ format }),
            })
          : model.currentRoute === "privacy"
            ? renderPrivacyPage(h)
            : renderHomePage(h, model);

    const isHome = model.currentRoute === "home";

    return h.div.class(sx(styles.root)).children(
      h.div.class(sx(styles.sky)).attr("aria-hidden", "true"),

      /* Mobile-only dismissible Chrome Extension top bar (takes layout space) */
      isHome && !model.extensionBarDismissed
        ? h.div.class(sx(styles.extensionTopBar)).children(
            h.div.class(sx(styles.extensionTopBarInner)).children(
              h.span
                .class(sx(styles.extensionTopBarIcon))
                .attr("aria-hidden", "true")
                .children(ChromeIcon(h, 18)),
              h.span.class(sx(styles.extensionTopBarCopy)).children(
                h.span
                  .class(sx(styles.extensionTopBarTitle))
                  .children("Download our Chrome Extension"),
                h.span
                  .class(sx(styles.extensionTopBarSub))
                  .children("1-click installs from any site"),
              ),
              h.a
                .class(sx(styles.link, styles.extensionTopBarCta))
                .attrs({
                  href: CHROME_EXTENSION_URL,
                  target: "_blank",
                  rel: "noopener noreferrer",
                })
                .children("Get"),
              h.button
                .attr("type", "button")
                .attr("aria-label", "Dismiss Chrome extension banner")
                .class(sx(styles.extensionTopBarClose))
                .on("click", Message.DismissedExtensionBar())
                .children(CloseIcon(h, 16)),
            ),
          )
        : "",

      h.header.class(sx(styles.header, isHome && styles.headerWithHanger)).children(
        h.a
          .class(sx(styles.link, styles.brand))
          .attr("href", "/nixappstore/")
          .on("click", navRouteHandler("home"), { preventDefault: true })
          .children(
            h.img
              .class(sx(styles.brandIcon))
              .attrs({ src: "/nixappstore/icon.png", alt: "", width: "36", height: "36" }),
            "Nix App Store",
          ),
        h.nav.class(sx(styles.nav)).children(
          h.a
            .class(
              sx(
                styles.link,
                styles.navLink,
                model.currentRoute === "demo" && styles.navLinkActive,
              ),
            )
            .attr("href", "/nixappstore/demo")
            .on("click", navRouteHandler("demo"), { preventDefault: true })
            .children("Demo"),
          h.a
            .class(
              sx(
                styles.link,
                styles.navLink,
                model.currentRoute === "publish" && styles.navLinkActive,
              ),
            )
            .attr("href", "/nixappstore/publish")
            .on("click", navRouteHandler("publish"), { preventDefault: true })
            .children("Publish"),
          h.a
            .class(sx(styles.link, styles.navLink, styles.navLinkMobileHide))
            .attr("href", model.currentRoute === "home" ? "#install" : "/nixappstore/#install")
            .children("Install"),
          h.a
            .class(sx(styles.link, styles.navLink, styles.navLinkMobileHide))
            .attr("href", model.currentRoute === "home" ? "#faq" : "/nixappstore/#faq")
            .children("FAQ"),
          h.a
            .class(sx(styles.link, styles.navLink))
            .attrs({ href: REPO_URL, target: "_blank", rel: "noopener noreferrer" })
            .children("GitHub ↗"),
        ),
      ),

      /* Desktop-only hanging physics tag */
      isHome
        ? h.div.class(sx(styles.extensionLayer)).children(
            h.a
              .class(sx(styles.link, styles.extensionHanger, marker))
              .attrs({
                href: CHROME_EXTENSION_URL,
                target: "_blank",
                rel: "noopener noreferrer",
                draggable: "false",
                "aria-label": "Download our Chrome Extension for Nix App Store",
              })
              .onMount(AttachExtensionTagPhysics({}))
              .children(
                h.span.class(sx(styles.extensionCord)).attr("aria-hidden", "true"),
                h.span.class(sx(styles.extensionTag)).children(
                  h.span.class(sx(styles.extensionEyelet)).attr("aria-hidden", "true"),
                  h.span.class(sx(styles.extensionTagTop)).children(
                    h.span
                      .class(sx(styles.extensionIconRing))
                      .attr("aria-hidden", "true")
                      .children(ChromeIcon(h, 20)),
                    h.span.class(sx(styles.extensionTagBadge)).children("New"),
                  ),
                  h.span.class(sx(styles.extensionCopy)).children(
                    h.span
                      .class(sx(styles.extensionTagTitle))
                      .children("Download our Chrome Extension"),
                    h.span
                      .class(sx(styles.extensionTagSub))
                      .children("1-click installs from any site ↗"),
                  ),
                ),
              ),
          )
        : "",

      mainContent,


      /* Footer */
      h.footer.class(sx(styles.footer)).children(
        h.span("Nix App Store"),
        h.span.class(sx(styles.credit)).children(
          "made by ",
          h.a
            .class(sx(styles.link, styles.authorPill))
            .attrs({
              href: "https://x.com/osbyrneagain",
              target: "_blank",
              rel: "noopener noreferrer",
            })
            .children(
              h.img.class(sx(styles.authorAvatar)).attrs({
                src: "/nixappstore/avatar.jpg",
                alt: "",
                width: "20",
                height: "20",
              }),
              "@osbyrneagain",
            ),
          " with care",
        ),
        h.div.class(sx(styles.footerLinks)).children(
          h.a
            .class(
              sx(
                styles.link,
                styles.navLink,
                model.currentRoute === "privacy" && styles.navLinkActive,
              ),
            )
            .attr("href", "/nixappstore/privacy")
            .on("click", navRouteHandler("privacy"), { preventDefault: true })
            .children("Privacy Policy"),
          h.a
            .class(sx(styles.link, styles.navLink))
            .attrs({ href: REPO_URL, target: "_blank", rel: "noopener noreferrer" })
            .children("GitHub ↗"),
        ),
      ),
    );
  },
});
