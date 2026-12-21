import { Effect, Layer } from "effect";
import type { Renderer } from "effect/ui";
import { BrowserHost, HtmlHydrate } from "effect/ui/html";
import { App } from "./App";

const root = document.getElementById("app");
if (!root) {
  throw new Error("Missing #app mount element");
}

const stateScript = document.getElementById("eui-state");
const rawState = stateScript?.textContent?.trim();

const Main = rawState
  ? HtmlHydrate.hydrate(App, {}, root, JSON.parse(rawState) as Renderer.State, {
      head: false,
    })
  : BrowserHost.mount(App, {}, root, { head: false });

Effect.runFork(Layer.launch(Main));
