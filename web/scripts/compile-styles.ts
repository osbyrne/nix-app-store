import { transformFileSync } from "@babel/core";
import plugin, { type Rule } from "@stylexjs/babel-plugin";
import { mkdirSync } from "node:fs";

mkdirSync(".generated", { recursive: true });

const result = transformFileSync("src/styles.ts", {
  plugins: [[plugin, { dev: false, runtimeInjection: false }]],
});

if (!result?.code) {
  throw new Error("StyleX compilation produced no code");
}

const { stylex: rules } = result.metadata as { stylex?: Rule[] };
if (!rules?.length) {
  throw new Error("StyleX compilation produced no CSS rules");
}

const css = [
  "/* Compiled by StyleX */",
  "html, body { margin: 0; padding: 0; color-scheme: light dark; }",
  "summary::-webkit-details-marker { display: none; }",
  plugin.processStylexRules(rules),
].join("\n");

await Bun.write(".generated/styles.js", result.code);
await Bun.write(
  ".generated/styles.d.ts",
  'export { styles, marker } from "../src/styles";\n',
);
await Bun.write(".generated/stylex.css", css);
