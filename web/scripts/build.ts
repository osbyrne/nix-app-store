import { cpSync, mkdirSync, rmSync } from "node:fs";
import { dirname } from "node:path";
import { Effect } from "effect";
import { HtmlServer } from "effect/ui/html";
import { App } from "../src/App";
import { LLMS_TXT, PUBLISH_MARKDOWN_DOC } from "../src/publishDoc";
import { ROUTE_META, type AppRoute } from "../src/routes";

rmSync("dist", { recursive: true, force: true });

const buildResult = await Bun.build({
  entrypoints: ["./index.html"],
  outdir: "./dist/nixappstore",
  publicPath: "/nixappstore/",
  minify: true,
  target: "browser",
});

if (!buildResult.success) {
  for (const log of buildResult.logs) {
    console.error(log);
  }
  process.exit(1);
}

cpSync("public", "dist/nixappstore", { recursive: true });

const builtHtml = await Bun.file("dist/nixappstore/index.html").text();

const routesToPrerender: ReadonlyArray<{
  readonly route: AppRoute;
  readonly outFile: string;
}> = [
  { route: "home", outFile: "dist/nixappstore/index.html" },
  { route: "demo", outFile: "dist/nixappstore/demo/index.html" },
  { route: "publish", outFile: "dist/nixappstore/publish/index.html" },
  { route: "privacy", outFile: "dist/nixappstore/privacy/index.html" },
];

for (const { route, outFile } of routesToPrerender) {
  const rendered = await Effect.runPromise(
    HtmlServer.renderToHtml(App, { initialRoute: route }, { static: true }),
  );

  if (rendered.failures.length > 0) {
    throw new Error(
      `SSR rendered route "${route}" with failures: ${JSON.stringify(rendered.failures)}`,
    );
  }

  const serializedState = HtmlServer.serializeState(rendered.state);
  const meta = ROUTE_META[route];

  const prerenderedHtml = new HTMLRewriter()
    .on("title", {
      element(el) {
        el.setInnerContent(meta.title);
      },
    })
    .on('meta[name="description"]', {
      element(el) {
        el.setAttribute("content", meta.description);
      },
    })
    .on('meta[property="og:url"]', {
      element(el) {
        el.setAttribute("content", meta.canonicalUrl);
      },
    })
    .on('meta[property="og:title"]', {
      element(el) {
        el.setAttribute("content", meta.title);
      },
    })
    .on('meta[property="og:description"]', {
      element(el) {
        el.setAttribute("content", meta.description);
      },
    })
    .on("head", {
      element(el) {
        if (meta.alternateMarkdown) {
          el.append(
            `<link rel="alternate" type="text/markdown" href="${meta.alternateMarkdown}" title="LLM-readable Markdown guide" />`,
            { html: true },
          );
        }
      },
    })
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

  mkdirSync(dirname(outFile), { recursive: true });
  await Bun.write(outFile, prerenderedHtml);
  console.log(`Built and prerendered ${outFile} (${meta.path})`);
}

await Bun.write("dist/nixappstore/publish.md", PUBLISH_MARKDOWN_DOC);
await Bun.write("dist/nixappstore/llms.txt", LLMS_TXT);
console.log("Wrote dist/nixappstore/publish.md and dist/nixappstore/llms.txt");
