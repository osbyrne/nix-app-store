import { Effect, Schema } from "effect";
import { Command, Component, UiSchema } from "effect/ui";
import { Html } from "effect/ui/html";
import {
  DetectionResultSchema,
  actionLabelForOption,
  buildProtocolUrl,
  formatInstallCommand,
  type InstallOption,
} from "../lib/protocol";
import { muteHost } from "../lib/storage";
import {
  CheckIcon,
  CloseIcon,
  DownloadIcon,
  SearchIcon,
  SnowflakeIcon,
} from "./icons";
import { styles, sx } from "./sx";

const Props = Schema.Struct({
  detection: DetectionResultSchema,
});

const Model = Schema.Struct({
  detection: DetectionResultSchema,
  selectedIndex: Schema.Number,
  dismissed: Schema.Boolean,
  opened: Schema.Boolean,
});

const Message = UiSchema.TaggedEnum({
  SelectedOption: { index: Schema.Number },
  ClickedInstall: {},
  ClickedDismiss: {},
  ClickedMuteSite: {},
  MutedSiteDone: {},
});

const OpenProtocolUrl = Command.make(
  "OpenProtocolUrl",
  { args: { url: Schema.String } },
  ({ url }) =>
    Effect.sync(() => {
      window.location.href = url;
      return Component.noop;
    }),
);

const MuteHostCommand = Command.make(
  "MuteHost",
  { args: { host: Schema.String } },
  ({ host }) => muteHost(host).pipe(Effect.as(Message.MutedSiteDone())),
);

function allOptions(
  primary: InstallOption,
  alternatives: ReadonlyArray<InstallOption>,
): ReadonlyArray<InstallOption> {
  return [primary, ...alternatives];
}

export const FloatingCard = Html.component({
  name: "NixAppStoreFloatingCard",
  props: Props,
  model: Model,
  message: Message,
}).make({
  init: ($) =>
    $.set({
      detection: $.props.detection,
      selectedIndex: 0,
      dismissed: false,
      opened: false,
    }),

  update: {
    SelectedOption: ($, { index }) =>
      $.evolve({ selectedIndex: () => index, opened: () => false }),

    ClickedInstall: ($) => {
      const options = allOptions(
        $.model.detection.primary,
        $.model.detection.alternatives,
      );
      const selected =
        options[$.model.selectedIndex] ?? $.model.detection.primary;
      const url = buildProtocolUrl(selected);

      return $.evolve({ opened: () => true }).run(OpenProtocolUrl.make({ url }));
    },

    ClickedDismiss: ($) => $.evolve({ dismissed: () => true }),

    ClickedMuteSite: ($) =>
      $.evolve({ dismissed: () => true }).run(
        MuteHostCommand.make({ host: $.model.detection.hostname }),
      ),

    MutedSiteDone: ($) => $.model,
  },

  view: (h, model) => {
    if (model.dismissed) {
      return h.div.children();
    }

    const options = allOptions(
      model.detection.primary,
      model.detection.alternatives,
    );
    const active = options[model.selectedIndex] ?? model.detection.primary;
    const isSearch = active.kind === "search";

    return h.div
      .class(sx(styles.floatingWrapper))
      .attr("role", "dialog")
      .attr("aria-label", `Install ${model.detection.appName} with Nix App Store`)
      .children(
        h.div.class(sx(styles.floatingCard)).children(
          h.div.class(sx(styles.headerRow)).children(
            h.div.class(sx(styles.brandRow)).children(
              h.span
                .class(sx(styles.brandIconBox))
                .children(SnowflakeIcon(h, 15)),
              h.span.class(sx(styles.brandLabel)).children("Nix App Store"),
            ),
            h.button
              .class(sx(styles.iconBtn))
              .attr("type", "button")
              .attr("title", "Dismiss")
              .attr("aria-label", "Dismiss")
              .on("click", Message.ClickedDismiss())
              .children(CloseIcon(h, 14)),
          ),

          h.div.class(sx(styles.titleRow)).children(
            h.h2.class(sx(styles.appName)).children(model.detection.appName),
            h.span.class(sx(styles.badge)).children(active.badge),
          ),

          h.p.class(sx(styles.summary)).children(model.detection.summary),

          h.code
            .class(sx(styles.targetPill))
            .children(formatInstallCommand(active)),

          options.length > 1
            ? h.div.class(sx(styles.optionTabs)).children(
                ...options.map((opt, idx) =>
                  h.button
                    .class(
                      sx(
                        styles.optionTab,
                        idx === model.selectedIndex && styles.optionTabActive,
                      ),
                    )
                    .attr("type", "button")
                    .on("click", Message.SelectedOption({ index: idx }))
                    .children(opt.badge),
                ),
              )
            : "",

          h.button
            .class(
              sx(styles.primaryBtn, model.opened && styles.primaryBtnOpened),
            )
            .attr("type", "button")
            .on("click", Message.ClickedInstall())
            .children(
              model.opened
                ? CheckIcon(h, 15)
                : isSearch
                  ? SearchIcon(h, 15)
                  : DownloadIcon(h, 15),
              model.opened
                ? "Opening Nix App Store…"
                : actionLabelForOption(active),
            ),

          h.div.class(sx(styles.footerRow)).children(
            h.span
              .class(sx(styles.footerHint))
              .children("Confirms in app before installing"),
            h.button
              .class(sx(styles.muteBtn))
              .attr("type", "button")
              .on("click", Message.ClickedMuteSite())
              .children("Don't show here"),
          ),
        ),
      );
  },
});
