import { Effect } from "effect";

interface Env {
  ASSETS: {
    fetch(request: Request): Promise<Response>;
  };
}

const handleRequest = (request: Request, env: Env) =>
  Effect.gen(function* () {
    const url = new URL(request.url);

    if (url.pathname === "/api/health") {
      return Response.json({
        app: "Nix App Store",
        status: "ok",
        runtime: "cloudflare-workers",
      });
    }

    return yield* Effect.tryPromise({
      try: () => env.ASSETS.fetch(request),
      catch: () => new Response("Not Found", { status: 404 }),
    });
  });

export default {
  fetch(request: Request, env: Env): Promise<Response> {
    return Effect.runPromise(
      handleRequest(request, env).pipe(
        Effect.catch((res) => Effect.succeed(res)),
      ),
    );
  },
};
