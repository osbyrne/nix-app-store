import { transformFileSync } from "@babel/core";
import plugin, { type Rule } from "@stylexjs/babel-plugin";
import { mkdirSync } from "node:fs";

mkdirSync("src/.generated", { recursive: true });

const result = transformFileSync("src/ui/styles.ts", {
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
  ":host { all: initial; color-scheme: light dark; }",
  "*, *::before, *::after { box-sizing: border-box; }",
  plugin.processStylexRules(rules),
].join("\n");

await Bun.write("src/.generated/styles.js", result.code);
await Bun.write(
  "src/.generated/styles.d.ts",
  'export { styles } from "../ui/styles";\n',
);
await Bun.write("src/.generated/stylex.css", css);
