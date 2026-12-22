import { Effect, Layer } from "effect";
import type { Renderer } from "effect/ui";
import { BrowserHost, HtmlHydrate } from "effect/ui/html";
import { App } from "./App";
import { routeFromPathname } from "./routes";

const root = document.getElementById("app");
if (!root) {
  throw new Error("Missing #app mount element");
}

const initialRoute = routeFromPathname(window.location.pathname);
const stateScript = document.getElementById("eui-state");
const rawState = stateScript?.textContent?.trim();

const Main = rawState
  ? HtmlHydrate.hydrate(
      App,
      { initialRoute },
      root,
      JSON.parse(rawState) as Renderer.State,
      { head: false },
    )
  : BrowserHost.mount(App, { initialRoute }, root, { head: false });

Effect.runFork(Layer.launch(Main));
