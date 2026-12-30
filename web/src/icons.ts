import type { Html } from "effect/ui/html";

export const SnowflakeIcon = <M>(h: Html.H<M>, size = 18) =>
  h.svg
    .attrs({
      width: String(size),
      height: String(size),
      viewBox: "0 0 20 20",
      fill: "none",
      stroke: "currentColor",
      "stroke-width": "1.65",
      "stroke-linecap": "round",
      "stroke-linejoin": "round",
      "aria-hidden": "true",
    })
    .children(
      h.path.attr("d", "M10 2v16M3.07 6l13.86 8M16.93 6 3.07 14"),
      h.path.attr(
        "d",
        "M7.8 3.6 10 5.8l2.2-2.2M7.8 16.4 10 14.2l2.2 2.2M16.64 8.71l-3-.81.8-3.01M3.36 11.29l3 .81-.8 3.01M16.64 11.29l-3 .81.8 3.01M3.36 8.71l3-.81-.8-3.01",
      ),
    );

export const ShieldIcon = <M>(h: Html.H<M>, size = 20) =>
  h.svg
    .attrs({
      width: String(size),
      height: String(size),
      viewBox: "0 0 24 24",
      fill: "none",
      stroke: "currentColor",
      "stroke-width": "1.8",
      "stroke-linecap": "round",
      "stroke-linejoin": "round",
      "aria-hidden": "true",
    })
    .children(
      h.path.attr("d", "M12 3 5 6v6c0 5 3.2 8.2 7 9 3.8-.8 7-4 7-9V6l-7-3Z"),
      h.path.attr("d", "m9 12 2 2 4-4"),
    );

export const SearchIcon = <M>(h: Html.H<M>, size = 20) =>
  h.svg
    .attrs({
      width: String(size),
      height: String(size),
      viewBox: "0 0 24 24",
      fill: "none",
      stroke: "currentColor",
      "stroke-width": "1.8",
      "stroke-linecap": "round",
      "stroke-linejoin": "round",
      "aria-hidden": "true",
    })
    .children(
      h.circle.attrs({ cx: "11", cy: "11", r: "7" }),
      h.path.attr("d", "m20 20-3.5-3.5"),
    );

export const BellIcon = <M>(h: Html.H<M>, size = 20) =>
  h.svg
    .attrs({
      width: String(size),
      height: String(size),
      viewBox: "0 0 24 24",
      fill: "none",
      stroke: "currentColor",
      "stroke-width": "1.8",
      "stroke-linecap": "round",
      "stroke-linejoin": "round",
      "aria-hidden": "true",
    })
    .children(
      h.path.attr("d", "M6 8a6 6 0 0 1 12 0c0 7 3 9 3 9H3s3-2 3-9"),
      h.path.attr("d", "M10.3 21a1.94 1.94 0 0 0 3.4 0"),
    );

export const LinkIcon = <M>(h: Html.H<M>, size = 18) =>
  h.svg
    .attrs({
      width: String(size),
      height: String(size),
      viewBox: "0 0 24 24",
      fill: "none",
      stroke: "currentColor",
      "stroke-width": "1.9",
      "stroke-linecap": "round",
      "stroke-linejoin": "round",
      "aria-hidden": "true",
    })
    .children(
      h.path.attr("d", "M10 13a5 5 0 0 0 7.54.54l3-3a5 5 0 0 0-7.07-7.07l-1.72 1.71"),
      h.path.attr("d", "M14 11a5 5 0 0 0-7.54-.54l-3 3a5 5 0 0 0 7.07 7.07l1.71-1.71"),
    );

export const TerminalIcon = <M>(h: Html.H<M>, size = 20) =>
  h.svg
    .attrs({
      width: String(size),
      height: String(size),
      viewBox: "0 0 24 24",
      fill: "none",
      stroke: "currentColor",
      "stroke-width": "1.8",
      "stroke-linecap": "round",
      "stroke-linejoin": "round",
      "aria-hidden": "true",
    })
    .children(
      h.path.attr("d", "m4 17 6-6-6-6"),
      h.path.attr("d", "M12 19h8"),
    );

export const LayersIcon = <M>(h: Html.H<M>, size = 20) =>
  h.svg
    .attrs({
      width: String(size),
      height: String(size),
      viewBox: "0 0 24 24",
      fill: "none",
      stroke: "currentColor",
      "stroke-width": "1.8",
      "stroke-linecap": "round",
      "stroke-linejoin": "round",
      "aria-hidden": "true",
    })
    .children(
      h.path.attr("d", "m12 2 9 5-9 5-9-5 9-5Z"),
      h.path.attr("d", "m3 12 9 5 9-5"),
      h.path.attr("d", "m3 17 9 5 9-5"),
    );

export const DownloadIcon = <M>(h: Html.H<M>, size = 18) =>
  h.svg
    .attrs({
      width: String(size),
      height: String(size),
      viewBox: "0 0 24 24",
      fill: "none",
      stroke: "currentColor",
      "stroke-width": "2",
      "stroke-linecap": "round",
      "stroke-linejoin": "round",
      "aria-hidden": "true",
    })
    .children(
      h.path.attr("d", "M21 15v4a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2v-4"),
      h.path.attr("d", "m7 10 5 5 5-5"),
      h.path.attr("d", "M12 15V3"),
    );

export const CopyIcon = <M>(h: Html.H<M>, size = 14) =>
  h.svg
    .attrs({
      width: String(size),
      height: String(size),
      viewBox: "0 0 24 24",
      fill: "none",
      stroke: "currentColor",
      "stroke-width": "2",
      "stroke-linecap": "round",
      "stroke-linejoin": "round",
      "aria-hidden": "true",
    })
    .children(
      h.rect.attrs({ width: "14", height: "14", x: "8", y: "8", rx: "2", ry: "2" }),
      h.path.attr("d", "M4 16c-1.1 0-2-.9-2-2V4c0-1.1.9-2 2-2h10c1.1 0 2 .9 2 2"),
    );

export const CheckIcon = <M>(h: Html.H<M>, size = 14) =>
  h.svg
    .attrs({
      width: String(size),
      height: String(size),
      viewBox: "0 0 24 24",
      fill: "none",
      stroke: "currentColor",
      "stroke-width": "2.2",
      "stroke-linecap": "round",
      "stroke-linejoin": "round",
      "aria-hidden": "true",
    })
    .children(h.path.attr("d", "M20 6 9 17l-5-5"));

export const PlayIcon = <M>(h: Html.H<M>, size = 16) =>
  h.svg
    .attrs({
      width: String(size),
      height: String(size),
      viewBox: "0 0 24 24",
      fill: "currentColor",
      "aria-hidden": "true",
    })
    .children(h.path.attr("d", "M6.5 4.8a1 1 0 0 1 1.52-.85l11.2 7.2a1 1 0 0 1 0 1.7l-11.2 7.2a1 1 0 0 1-1.52-.85V4.8Z"));

export const ArrowRightIcon = <M>(h: Html.H<M>, size = 16) =>
  h.svg
    .attrs({
      width: String(size),
      height: String(size),
      viewBox: "0 0 24 24",
      fill: "none",
      stroke: "currentColor",
      "stroke-width": "2.1",
      "stroke-linecap": "round",
      "stroke-linejoin": "round",
      "aria-hidden": "true",
    })
    .children(
      h.path.attr("d", "M5 12h14"),
      h.path.attr("d", "m13 5 7 7-7 7"),
    );

export const BookIcon = <M>(h: Html.H<M>, size = 16) =>
  h.svg
    .attrs({
      width: String(size),
      height: String(size),
      viewBox: "0 0 24 24",
      fill: "none",
      stroke: "currentColor",
      "stroke-width": "1.9",
      "stroke-linecap": "round",
      "stroke-linejoin": "round",
      "aria-hidden": "true",
    })
    .children(
      h.path.attr("d", "M4 19.5v-15A2.5 2.5 0 0 1 6.5 2H19a1 1 0 0 1 1 1v18a1 1 0 0 1-1 1H6.5a1 1 0 0 1 0-5H20"),
    );

export const CloseIcon = <M>(h: Html.H<M>, size = 16) =>
  h.svg
    .attrs({
      width: String(size),
      height: String(size),
      viewBox: "0 0 24 24",
      fill: "none",
      stroke: "currentColor",
      "stroke-width": "2.1",
      "stroke-linecap": "round",
      "stroke-linejoin": "round",
      "aria-hidden": "true",
    })
    .children(h.path.attr("d", "M6 6l12 12M18 6 6 18"));

export const ChromeIcon = <M>(h: Html.H<M>, size = 22) =>
  h.svg
    .attrs({
      width: String(size),
      height: String(size),
      viewBox: "0 0 24 24",
      fill: "none",
      "aria-hidden": "true",
    })
    .children(
      h.path.attrs({
        d: "M12 2a10 10 0 0 1 8.95 5.5H12a4.5 4.5 0 0 0-3.9 2.25L4.7 3.88A9.96 9.96 0 0 1 12 2Z",
        fill: "#EA4335",
      }),
      h.path.attrs({
        d: "M12 7.5h8.95A10 10 0 0 1 11.4 21.98l4.5-7.79A4.5 4.5 0 0 0 12 7.5Z",
        fill: "#FBBC05",
      }),
      h.path.attrs({
        d: "M4.7 3.88 8.1 9.75a4.5 4.5 0 0 0 7.8 4.44l-4.5 7.79A10 10 0 0 1 4.7 3.88Z",
        fill: "#34A853",
      }),
      h.circle.attrs({ cx: "12", cy: "12", r: "4.6", fill: "#FFFFFF" }),
      h.circle.attrs({ cx: "12", cy: "12", r: "3.5", fill: "#4285F4" }),
    );
