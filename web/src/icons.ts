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
