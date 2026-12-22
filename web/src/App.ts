import { Effect, Schema } from "effect";
import { Command, Component, Subscription, UiSchema } from "effect/ui";
import { Html } from "effect/ui/html";
import {
  CATEGORIES,
  CLANKER_INSTALL_PROMPT,
  CURATED_APPS,
  DARWIN_MODULE_SNIPPET,
  DEFAULT_DMG_DOWNLOAD_URL,
  FAQ_ITEMS,
  FEATURES,
  INITIAL_INSTALLED,
  INITIAL_UPDATES,
  LATEST_RELEASE_API_URL,
  NIX_BUILD_CMD,
  NIX_RUN_CMD,
  REPO_URL,
  SETUP_CHECKS,
  buildHtmlSnippet,
  buildMarkdownSnippet,
  buildProtocolUrl,
  extractLatestDmgRelease,
  formatAppsJson,
  type AppCategory,
  type CatalogApp,
  type ProtocolMode,
} from "./data";
import { renderDemoPage } from "./DemoPage";
import {
  ArrowRightIcon,
  CheckIcon,
  CopyIcon,
  DownloadIcon,
  LayersIcon,
  PlayIcon,
  SnowflakeIcon,
  TerminalIcon,
} from "./icons";
import { renderPublishPage } from "./PublishPage";
import {
  ROUTE_META,
  RouteSchema,
  pathnameForRoute,
  routeFromPathname,
  type AppRoute,
} from "./routes";
import { marker, styles, sx } from "./sx";

const SidebarTabSchema = Schema.Literals(["discover", "installed", "updates", "setup"]);
type SidebarTab = typeof SidebarTabSchema.Type;

const CategorySchema = Schema.Literals([
  "All",
  "Productivity",
  "Developer",
  "Browsers",
  "Communication",
  "Media",
  "Utilities",
]);

const ProtocolModeSchema = Schema.Literals(["flake", "nixpkgs"]);
const SnippetFormatSchema = Schema.Literals(["html", "markdown"]);

const Props = Schema.Struct({
  initialRoute: RouteSchema,
});

const Model = Schema.Struct({
  currentRoute: RouteSchema,
  activeTab: SidebarTabSchema,
  searchQuery: Schema.String,
  selectedCategory: CategorySchema,
  installedAttrs: Schema.Array(Schema.String),
  pendingInstallAttr: Schema.NullOr(Schema.String),
  updatesRemaining: Schema.Array(Schema.String),
  activityMessage: Schema.String,
  copiedKey: Schema.NullOr(Schema.String),
  protocolMode: ProtocolModeSchema,
  protocolTarget: Schema.String,
  protocolName: Schema.String,
  snippetFormat: SnippetFormatSchema,
  latestReleaseVersion: Schema.NullOr(Schema.String),
  latestDmgUrl: Schema.String,
  latestDmgName: Schema.NullOr(Schema.String),
});

type AppModel = typeof Model.Type;

const Message = UiSchema.TaggedEnum({
  NavigatedToRoute: { route: RouteSchema },
  SyncedRouteFromHistory: { route: RouteSchema },
  SelectedTab: { tab: SidebarTabSchema },
  UpdatedSearch: { value: Schema.String },
  SelectedCategory: { category: CategorySchema },
  PromptedInstall: { attr: Schema.String },
  CanceledInstall: {},
  ConfirmedInstall: {},
  OpenedApp: { name: Schema.String },
  RemovedApp: { attr: Schema.String, name: Schema.String },
  UpdatedAllApps: {},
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
      const res = await fetch("/api/latest-release", {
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

function filterApps(category: AppCategory, query: string): ReadonlyArray<CatalogApp> {
  const q = query.trim().toLowerCase();
  return CURATED_APPS.filter((app) => {
    if (category !== "All" && app.category !== category) return false;
    if (q.length === 0) return true;
    return (
      app.name.toLowerCase().includes(q) ||
      app.attr.toLowerCase().includes(q) ||
      app.summary.toLowerCase().includes(q)
    );
  });
}

function renderSidebar(h: Html.H<AppMessage>, model: AppModel) {
  const tabs: ReadonlyArray<{
    readonly id: SidebarTab;
    readonly label: string;
    readonly count: number | null;
    readonly accent: boolean;
  }> = [
    { id: "discover", label: "Discover", count: null, accent: false },
    { id: "installed", label: "Installed", count: model.installedAttrs.length, accent: false },
    { id: "updates", label: "Updates", count: model.updatesRemaining.length, accent: true },
    { id: "setup", label: "Setup", count: null, accent: false },
  ];

  return h.aside.class(sx(styles.sidebar)).children(
    ...tabs.map((tab) => {
      const isActive = model.activeTab === tab.id;
      return h.button
        .attr("type", "button")
        .class(sx(styles.sidebarBtn, isActive && styles.sidebarBtnActive))
        .on("click", Message.SelectedTab({ tab: tab.id }))
        .children(
          h.span.class(sx(styles.sidebarLabel)).children(tab.label),
          tab.count !== null && tab.count > 0
            ? h.span
                .class(
                  sx(
                    styles.sidebarCount,
                    tab.accent && !isActive && styles.sidebarCountAccent,
                    isActive && styles.sidebarCountOnActive,
                  ),
                )
                .children(String(tab.count))
            : "",
        );
    }),
  );
}

function renderDiscoverPane(h: Html.H<AppMessage>, model: AppModel) {
  const visibleApps = filterApps(model.selectedCategory, model.searchQuery).slice(0, 6);
  const installedSet = new Set(model.installedAttrs);

  return h.div.class(sx(styles.pane)).children(
    h.div.class(sx(styles.paneHeader)).children(
      h.div.children(
        h.h2.class(sx(styles.paneHeading)).children("Discover"),
        h.p
          .class(sx(styles.paneSub))
          .children("Declarative macOS apps powered by Determinate Nix and nix-darwin."),
      ),
    ),
    h.input
      .attr("type", "search")
      .attr("aria-label", "Filter featured macOS apps")
      .attr("placeholder", "Filter curated apps (e.g. raycast, ghostty, zed)...")
      .class(sx(styles.searchInput))
      .value(model.searchQuery)
      .on("input", ({ value }) => Message.UpdatedSearch({ value })),
    h.div.class(sx(styles.pillRow)).children(
      ...CATEGORIES.map((category) =>
        h.button
          .attr("type", "button")
          .class(sx(styles.catPill, model.selectedCategory === category && styles.catPillActive))
          .on("click", Message.SelectedCategory({ category }))
          .children(category),
      ),
    ),
    visibleApps.length === 0
      ? h.div
          .class(sx(styles.listRow))
          .children(
            h.span.children(
              `No curated apps match "${model.searchQuery}". In the native app, press Return to search all of nixpkgs.`,
            ),
          )
      : h.div.class(sx(styles.appGrid)).children(
          ...visibleApps.map((app) => {
            const isInstalled = installedSet.has(app.attr);
            return h.article.class(sx(styles.appCard)).children(
              h.span.class(sx(styles.appIconBox)).attr("aria-hidden", "true").children(app.monogram),
              h.div.class(sx(styles.appCardContent)).children(
                h.span.class(sx(styles.appCardName)).children(app.name),
                h.p.class(sx(styles.appCardSummary)).children(app.summary),
                h.div.class(sx(styles.appCardFoot)).children(
                  h.code.class(sx(styles.attrChip)).children(app.attr),
                  isInstalled
                    ? h.button
                        .attr("type", "button")
                        .class(sx(styles.openBtn))
                        .on("click", Message.OpenedApp({ name: app.name }))
                        .children("Open")
                    : h.button
                        .attr("type", "button")
                        .class(sx(styles.getBtn))
                        .on("click", Message.PromptedInstall({ attr: app.attr }))
                        .children("Get"),
                ),
              ),
            );
          }),
        ),
  );
}

function renderInstalledPane(h: Html.H<AppMessage>, model: AppModel) {
  const installedApps = CURATED_APPS.filter((a) => model.installedAttrs.includes(a.attr));

  return h.div.class(sx(styles.pane)).children(
    h.div.class(sx(styles.paneHeader)).children(
      h.div.children(
        h.h2.class(sx(styles.paneHeading)).children("Installed"),
        h.p
          .class(sx(styles.paneSub))
          .children("Managed declaratively in ~/.config/nix-app-store/apps.json."),
      ),
    ),
    h.div.class(sx(styles.listStack)).children(
      ...installedApps.map((app) =>
        h.div.class(sx(styles.listRow)).children(
          h.div.class(sx(styles.listRowLeft)).children(
            h.span.class(sx(styles.appIconBox)).attr("aria-hidden", "true").children(app.monogram),
            h.div.class(sx(styles.listRowText)).children(
              h.div.class(sx(styles.appCardName)).children(app.name),
              h.code.class(sx(styles.attrChip)).children(`nixpkgs#${app.attr}`),
            ),
          ),
          h.div.class(sx(styles.sheetActions)).children(
            h.button
              .attr("type", "button")
              .class(sx(styles.openBtn))
              .on("click", Message.OpenedApp({ name: app.name }))
              .children("Open"),
            h.button
              .attr("type", "button")
              .class(sx(styles.removeBtn))
              .on("click", Message.RemovedApp({ attr: app.attr, name: app.name }))
              .children("Remove"),
          ),
        ),
      ),
    ),
    h.pre.class(sx(styles.manifestBox)).children(h.code(formatAppsJson(model.installedAttrs))),
  );
}

function renderUpdatesPane(h: Html.H<AppMessage>, model: AppModel) {
  const pending = INITIAL_UPDATES.filter((u) => model.updatesRemaining.includes(u.attr));

  return h.div.class(sx(styles.pane)).children(
    h.div.class(sx(styles.paneHeader)).children(
      h.div.children(
        h.h2.class(sx(styles.paneHeading)).children("Updates"),
        h.p
          .class(sx(styles.paneSub))
          .children("Checked in an isolated temp flake without touching your flake.lock."),
      ),
      pending.length > 0
        ? h.button
            .attr("type", "button")
            .class(sx(styles.sheetConfirm))
            .on("click", Message.UpdatedAllApps())
            .children(`Update All (${pending.length})`)
        : h.span.class(sx(styles.statusGood)).children("All apps up to date"),
    ),
    pending.length === 0
      ? h.div
          .class(sx(styles.listRow))
          .children(
            h.span.children("Your flake.lock and installed macOS apps are completely up to date."),
          )
      : h.div.class(sx(styles.listStack)).children(
          ...pending.map((u) =>
            h.div.class(sx(styles.listRow)).children(
              h.div.class(sx(styles.listRowText)).children(
                h.div.class(sx(styles.appCardName)).children(u.name),
                h.code.class(sx(styles.attrChip)).children(`nixpkgs#${u.attr}`),
              ),
              h.span.class(sx(styles.versionDelta)).children(`${u.from} -> ${u.to}`),
            ),
          ),
        ),
  );
}

function renderSetupPane(h: Html.H<AppMessage>) {
  return h.div.class(sx(styles.pane)).children(
    h.div.class(sx(styles.paneHeader)).children(
      h.div.children(
        h.h2.class(sx(styles.paneHeading)).children("Environment Setup"),
        h.p
          .class(sx(styles.paneSub))
          .children("One-time bootstrap for Determinate Nix and nix-darwin."),
      ),
    ),
    h.div.class(sx(styles.listStack)).children(
      ...SETUP_CHECKS.map((step) =>
        h.div.class(sx(styles.listRow)).children(
          h.div.class(sx(styles.listRowText)).children(
            h.div.class(sx(styles.appCardName)).children(step.title),
            h.p.class(sx(styles.paneSub)).children(step.detail),
          ),
          h.span.class(sx(styles.statusGood)).children(step.status),
        ),
      ),
    ),
  );
}

function renderInstallSheet(h: Html.H<AppMessage>, attr: string) {
  const app = CURATED_APPS.find((c) => c.attr === attr);
  if (!app) return "";

  return h.div
    .class(sx(styles.sheetBackdrop))
    .attr("role", "dialog")
    .attr("aria-modal", "true")
    .attr("aria-label", `Install ${app.name}`)
    .children(
      h.div.class(sx(styles.sheetCard)).children(
        h.div.children(
          h.h3.class(sx(styles.sheetTitle)).children(`Install ${app.name}?`),
          h.p.class(sx(styles.sheetMeta)).children("Official nixpkgs Package"),
        ),
        h.p.class(sx(styles.paneSub)).children(app.summary),
        h.div.class(sx(styles.sheetDetails)).children(
          h.div(`Target: nixpkgs#${app.attr}`),
          h.div(`Manifest: ~/.config/nix-app-store/apps.json`),
          h.div(`Switch: darwin-rebuild switch --flake ~/.config/nix-app-store`),
        ),
        h.div.class(sx(styles.sheetActions)).children(
          h.button
            .attr("type", "button")
            .class(sx(styles.sheetCancel))
            .on("click", Message.CanceledInstall())
            .children("Cancel"),
          h.button
            .attr("type", "button")
            .class(sx(styles.sheetConfirm))
            .on("click", Message.ConfirmedInstall())
            .children("Install with Nix App Store"),
        ),
      ),
    );
}

function renderActivePane(h: Html.H<AppMessage>, model: AppModel) {
  switch (model.activeTab) {
    case "discover":
      return renderDiscoverPane(h, model);
    case "installed":
      return renderInstalledPane(h, model);
    case "updates":
      return renderUpdatesPane(h, model);
    case "setup":
      return renderSetupPane(h);
  }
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
              href: model.latestDmgUrl,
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
            .attr("href", "/demo")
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

    /* Interactive macOS App Window */
    h.section
      .class(sx(styles.window))
      .attr("aria-label", "Interactive Nix App Store preview")
      .children(
        h.div.class(sx(styles.windowBar)).children(
          h.div.class(sx(styles.windowBarLeft)).children(
            h.i.class(sx(styles.lights)).attr("aria-hidden", "true"),
            h.span.class(sx(styles.windowTitle)).children("Nix App Store"),
          ),
          h.span
            .class(sx(styles.windowFlakeBadge))
            .children("~/.config/nix-app-store/apps.json"),
        ),
        h.div.class(sx(styles.windowWorkspace)).children(
          renderSidebar(h, model),
          renderActivePane(h, model),
        ),
        h.div.class(sx(styles.activityBar)).children(
          h.span.class(sx(styles.activityLeft)).children(
            h.span.class(sx(styles.statusDot)).attr("aria-hidden", "true"),
            model.activityMessage,
          ),
          h.span
            .class(sx(styles.activityCount))
            .children(`${model.installedAttrs.length} installed`),
        ),
        model.pendingInstallAttr ? renderInstallSheet(h, model.pendingInstallAttr) : "",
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
            h.button
              .attr("type", "button")
              .class(sx(styles.modeBtn, model.protocolMode === "flake" && styles.modeBtnActive))
              .on("click", Message.SelectedProtocolMode({ mode: "flake" }))
              .children("Custom Flake"),
            h.button
              .attr("type", "button")
              .class(
                sx(styles.modeBtn, model.protocolMode === "nixpkgs" && styles.modeBtnActive),
              )
              .on("click", Message.SelectedProtocolMode({ mode: "nixpkgs" }))
              .children("nixpkgs Package"),
          ),
          h.label.class(sx(styles.fieldLabel)).children(
            model.protocolMode === "flake" ? "Flake Reference" : "nixpkgs Attribute",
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
            .attr("href", "/publish")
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
      activeTab: "discover" as SidebarTab,
      searchQuery: "",
      selectedCategory: "All" as AppCategory,
      installedAttrs: [...INITIAL_INSTALLED],
      pendingInstallAttr: null,
      updatesRemaining: INITIAL_UPDATES.map((u) => u.attr),
      activityMessage: "Ready (~/.config/nix-app-store#mac)",
      copiedKey: null,
      protocolMode: "flake" as ProtocolMode,
      protocolTarget: "github:osbyrne/MacUp",
      protocolName: "MacUp",
      snippetFormat: "html" as const,
      latestReleaseVersion: null,
      latestDmgUrl: DEFAULT_DMG_DOWNLOAD_URL,
      latestDmgName: null,
    }).run(FetchLatestRelease.make({})),
  subscriptions: () => [PopStateSubscription],
  update: {
    NavigatedToRoute: ($, { route }) =>
      $.evolve({
        currentRoute: () => route,
      }).run(PushBrowserRoute.make({ route })),
    SyncedRouteFromHistory: ($, { route }) =>
      $.evolve({ currentRoute: () => route }).run(SyncDocumentTitle.make({ route })),
    SelectedTab: ($, { tab }) => $.evolve({ activeTab: () => tab }),
    UpdatedSearch: ($, { value }) => $.evolve({ searchQuery: () => value }),
    SelectedCategory: ($, { category }) => $.evolve({ selectedCategory: () => category }),
    PromptedInstall: ($, { attr }) => $.evolve({ pendingInstallAttr: () => attr }),
    CanceledInstall: ($) => $.evolve({ pendingInstallAttr: () => null }),
    ConfirmedInstall: ($) => {
      const attr = $.model.pendingInstallAttr;
      if (!attr) return $.model;
      const app = CURATED_APPS.find((a) => a.attr === attr);
      const nextInstalled = $.model.installedAttrs.includes(attr)
        ? $.model.installedAttrs
        : [...$.model.installedAttrs, attr];
      return $.evolve({
        pendingInstallAttr: () => null,
        installedAttrs: () => nextInstalled,
        activityMessage: () => `Installed ${app?.name ?? attr} via darwin-rebuild switch`,
      });
    },
    OpenedApp: ($, { name }) =>
      $.evolve({ activityMessage: () => `Launched ${name}.app` }),
    RemovedApp: ($, { attr, name }) =>
      $.evolve({
        installedAttrs: (list) => list.filter((item) => item !== attr),
        activityMessage: () => `Removed ${name} from apps.json and switched nix-darwin`,
      }),
    UpdatedAllApps: ($) => {
      const count = $.model.updatesRemaining.length;
      return $.evolve({
        updatesRemaining: () => [],
        activityMessage: () => `Updated ${count} package${count === 1 ? "" : "s"} in flake.lock`,
      });
    },
    RequestedCopy: ($, { key, text }) => $.run(CopyText.make({ key, text })),
    SucceededCopy: ($, { key }) =>
      $.evolve({ copiedKey: () => key }).run(ResetCopied.make({ key })),
    FailedCopy: ($) => $.model,
    ClearedCopied: ($, { key }) =>
      $.model.copiedKey === key ? $.evolve({ copiedKey: () => null }) : $.model,
    SelectedProtocolMode: ($, { mode }) =>
      $.evolve({
        protocolMode: () => mode,
        protocolTarget: () => (mode === "flake" ? "github:osbyrne/MacUp" : "raycast"),
        protocolName: () => (mode === "flake" ? "MacUp" : "Raycast"),
      }),
    UpdatedProtocolTarget: ($, { value }) => $.evolve({ protocolTarget: () => value }),
    UpdatedProtocolName: ($, { value }) => $.evolve({ protocolName: () => value }),
    SelectedSnippetFormat: ($, { format }) => $.evolve({ snippetFormat: () => format }),
    LoadedLatestRelease: ($, { version, dmgUrl, dmgName }) =>
      $.evolve({
        latestReleaseVersion: () => version,
        latestDmgUrl: () => dmgUrl,
        latestDmgName: () => dmgName,
      }),
    FailedLatestRelease: ($) => $.model,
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
          : renderHomePage(h, model);

    return h.div.class(sx(styles.root)).children(
      h.div.class(sx(styles.sky)).attr("aria-hidden", "true"),

      h.header.class(sx(styles.header)).children(
        h.a
          .class(sx(styles.link, styles.brand))
          .attr("href", "/")
          .on("click", navRouteHandler("home"), { preventDefault: true })
          .children(
            h.img
              .class(sx(styles.brandIcon))
              .attrs({ src: "/icon.png", alt: "", width: "36", height: "36" }),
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
            .attr("href", "/demo")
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
            .attr("href", "/publish")
            .on("click", navRouteHandler("publish"), { preventDefault: true })
            .children("Publish"),
          h.a
            .class(sx(styles.link, styles.navLink, styles.navLinkMobileHide))
            .attr("href", model.currentRoute === "home" ? "#install" : "/#install")
            .children("Install"),
          h.a
            .class(sx(styles.link, styles.navLink, styles.navLinkMobileHide))
            .attr("href", model.currentRoute === "home" ? "#faq" : "/#faq")
            .children("FAQ"),
          h.a
            .class(sx(styles.link, styles.navLink))
            .attrs({ href: REPO_URL, target: "_blank", rel: "noopener noreferrer" })
            .children("GitHub ↗"),
        ),
      ),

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
                src: "/avatar.jpg",
                alt: "",
                width: "20",
                height: "20",
              }),
              "@osbyrneagain",
            ),
          " with care",
        ),
        h.a
          .class(sx(styles.link, styles.navLink))
          .attrs({ href: REPO_URL, target: "_blank", rel: "noopener noreferrer" })
          .children("GitHub ↗"),
      ),
    );
  },
});
