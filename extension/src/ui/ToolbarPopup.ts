import { Effect, Schema } from "effect";
import { Command, Component, UiSchema } from "effect/ui";
import { Html } from "effect/ui/html";
import {
  DetectionResultSchema,
  actionLabelForOption,
  buildProtocolUrl,
  formatInstallCommand,
} from "../lib/protocol";
import { setAutoPopupEnabled, unmuteHost } from "../lib/storage";
import { DownloadIcon, SearchIcon, SnowflakeIcon } from "./icons";
import { styles, sx } from "./sx";

const Props = Schema.Struct({
  detection: Schema.NullOr(DetectionResultSchema),
  autoPopupEnabled: Schema.Boolean,
  mutedHosts: Schema.Array(Schema.String),
});

const Model = Schema.Struct({
  detection: Schema.NullOr(DetectionResultSchema),
  autoPopupEnabled: Schema.Boolean,
  mutedHosts: Schema.Array(Schema.String),
  searchQuery: Schema.String,
});

const Message = UiSchema.TaggedEnum({
  UpdatedSearch: { value: Schema.String },
  SubmittedSearch: {},
  ClickedInstall: {},
  ToggledAutoPopup: {},
  SavedAutoPopup: { enabled: Schema.Boolean },
  ClickedUnmute: { host: Schema.String },
  UpdatedMutedHosts: { hosts: Schema.Array(Schema.String) },
});

const OpenInActiveTab = Command.make(
  "OpenInActiveTab",
  { args: { url: Schema.String } },
  ({ url }) =>
    Effect.tryPromise({
      try: async () => {
        const [tab] = await browser.tabs.query({
          active: true,
          currentWindow: true,
        });
        if (tab?.id !== undefined) {
          await browser.tabs.update(tab.id, { url });
        } else {
          window.open(url, "_blank");
        }
        return Component.noop;
      },
      catch: () => Component.noop,
    }).pipe(Effect.catch(() => Effect.succeed(Component.noop))),
);

const SaveAutoPopup = Command.make(
  "SaveAutoPopup",
  { args: { enabled: Schema.Boolean } },
  ({ enabled }) =>
    setAutoPopupEnabled(enabled).pipe(
      Effect.map((saved) => Message.SavedAutoPopup({ enabled: saved })),
    ),
);

const UnmuteHostCommand = Command.make(
  "UnmuteHost",
  { args: { host: Schema.String } },
  ({ host }) =>
    unmuteHost(host).pipe(
      Effect.map((hosts) => Message.UpdatedMutedHosts({ hosts: [...hosts] })),
    ),
);

export const ToolbarPopup = Html.component({
  name: "NixAppStoreToolbarPopup",
  props: Props,
  model: Model,
  message: Message,
}).make({
  init: ($) =>
    $.set({
      detection: $.props.detection,
      autoPopupEnabled: $.props.autoPopupEnabled,
      mutedHosts: [...$.props.mutedHosts],
      searchQuery: "",
    }),

  update: {
    UpdatedSearch: ($, { value }) => $.evolve({ searchQuery: () => value }),

    SubmittedSearch: ($) => {
      const q = $.model.searchQuery.trim();
      if (!q) return $.model;
      const url = `nix-app-store://search?q=${encodeURIComponent(q)}`;
      return $.run(OpenInActiveTab.make({ url }));
    },

    ClickedInstall: ($) => {
      const detection = $.model.detection;
      if (!detection) return $.model;
      const url = buildProtocolUrl(detection.primary);
      return $.run(OpenInActiveTab.make({ url }));
    },

    ToggledAutoPopup: ($) => {
      const next = !$.model.autoPopupEnabled;
      return $.evolve({ autoPopupEnabled: () => next }).run(
        SaveAutoPopup.make({ enabled: next }),
      );
    },

    SavedAutoPopup: ($, { enabled }) =>
      $.evolve({ autoPopupEnabled: () => enabled }),

    ClickedUnmute: ($, { host }) =>
      $.run(UnmuteHostCommand.make({ host })),

    UpdatedMutedHosts: ($, { hosts }) =>
      $.evolve({ mutedHosts: () => [...hosts] }),
  },

  view: (h, model) => {
    const det = model.detection;

    return h.div.class(sx(styles.popupRoot)).children(
      h.div.class(sx(styles.headerRow)).children(
        h.div.class(sx(styles.brandRow)).children(
          h.span.class(sx(styles.brandIconBox)).children(SnowflakeIcon(h, 15)),
          h.strong.children("Nix App Store"),
        ),
      ),

      h.div.class(sx(styles.sectionCard)).children(
        h.div.class(sx(styles.sectionLabel)).children("Current Page"),
        det
          ? h.div.children(
              h.div.class(sx(styles.titleRow)).children(
                h.h2.class(sx(styles.appName)).children(det.appName),
                h.span.class(sx(styles.badge)).children(det.primary.badge),
              ),
              h.p.class(sx(styles.summary)).children(det.summary),
              h.code
                .class(sx(styles.targetPill))
                .children(formatInstallCommand(det.primary)),
              h.button
                .class(sx(styles.primaryBtn))
                .attr("type", "button")
                .on("click", Message.ClickedInstall())
                .children(
                  det.primary.kind === "search"
                    ? SearchIcon(h, 15)
                    : DownloadIcon(h, 15),
                  actionLabelForOption(det.primary),
                ),
            )
          : h.p
              .class(sx(styles.emptyState))
              .children(
                "No macOS app detected on this page. Visit an app landing page or GitHub repo with macOS releases.",
              ),
      ),

      h.div.class(sx(styles.sectionCard)).children(
        h.div.class(sx(styles.sectionLabel)).children("Quick Search"),
        h.div.class(sx(styles.searchForm)).children(
          h.input
            .class(sx(styles.searchInput))
            .attr("type", "text")
            .attr("placeholder", "Search nixpkgs apps (e.g. ghostty)…")
            .value(model.searchQuery)
            .on("input", ({ value }) => Message.UpdatedSearch({ value })),
          h.button
            .class(sx(styles.secondaryBtn))
            .attr("type", "button")
            .on("click", Message.SubmittedSearch())
            .children("Search"),
        ),
      ),

      h.div.class(sx(styles.sectionCard)).children(
        h.div.class(sx(styles.settingRow)).children(
          h.span.children("Auto-show popup on pages"),
          h.button
            .class(sx(styles.secondaryBtn))
            .attr("type", "button")
            .on("click", Message.ToggledAutoPopup())
            .children(model.autoPopupEnabled ? "On" : "Off"),
        ),
      ),

      model.mutedHosts.length > 0
        ? h.div.class(sx(styles.sectionCard)).children(
            h.div.class(sx(styles.sectionLabel)).children("Muted Sites"),
            h.div.class(sx(styles.mutedList)).children(
              ...model.mutedHosts.map((host) =>
                h.div.class(sx(styles.mutedRow)).children(
                  h.span.children(host),
                  h.button
                    .class(sx(styles.muteBtn))
                    .attr("type", "button")
                    .on("click", Message.ClickedUnmute({ host }))
                    .children("Restore"),
                ),
              ),
            ),
          )
        : "",
    );
  },
});
