import type { Html } from "effect/ui/html";

export const SnowflakeIcon = <M>(h: Html.H<M>, size = 15) =>
  h.svg
    .attrs({
      width: String(size),
      height: String(size),
      viewBox: "0 0 20 20",
      fill: "none",
      stroke: "currentColor",
      "stroke-width": "1.75",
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

export const DownloadIcon = <M>(h: Html.H<M>, size = 15) =>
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

export const CheckIcon = <M>(h: Html.H<M>, size = 15) =>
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

export const CloseIcon = <M>(h: Html.H<M>, size = 14) =>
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
      h.path.attr("d", "M18 6 6 18"),
      h.path.attr("d", "m6 6 12 12"),
    );

export const SearchIcon = <M>(h: Html.H<M>, size = 15) =>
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
      h.circle.attrs({ cx: "11", cy: "11", r: "7" }),
      h.path.attr("d", "m20 20-3.5-3.5"),
    );
