import { cpSync, rmSync } from "node:fs";
import { Effect } from "effect";
import { HtmlServer } from "effect/ui/html";
import { App } from "../src/App";

rmSync("dist", { recursive: true, force: true });

const buildResult = await Bun.build({
  entrypoints: ["./index.html"],
  outdir: "./dist",
  minify: true,
  target: "browser",
});

if (!buildResult.success) {
  for (const log of buildResult.logs) {
    console.error(log);
  }
  process.exit(1);
}

cpSync("public", "dist", { recursive: true });

const rendered = await Effect.runPromise(
  HtmlServer.renderToHtml(App, {}, { static: true }),
);

if (rendered.failures.length > 0) {
  throw new Error(`SSR rendered with failures: ${JSON.stringify(rendered.failures)}`);
}

const serializedState = HtmlServer.serializeState(rendered.state);
const builtHtml = await Bun.file("dist/index.html").text();

const prerenderedHtml = new HTMLRewriter()
  .on("#app", {
    element(el) {
      el.setInnerContent(rendered.html, { html: true });
      el.after(
        `<script id="eui-state" type="application/json">${serializedState}</script>`,
        { html: true },
      );
    },
  })
  .transform(builtHtml);

await Bun.write("dist/index.html", prerenderedHtml);
console.log("Built and prerendered dist/index.html");
