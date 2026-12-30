import { Buffer } from "node:buffer";

const site = "https://osbyrne.me";
const files = new Bun.Glob("**/*").scanSync({ cwd: "dist", onlyFiles: true });

for (const path of files) {
  const routePath =
    path === "index.html"
      ? "/"
      : path.endsWith("/index.html")
        ? `/${path.slice(0, -"/index.html".length)}`
        : `/${path}`;
  const url = new URL(routePath, site);
  const expected = await Bun.file(`dist/${path}`).bytes();
  for (let attempt = 1; attempt <= 8; attempt++) {
    try {
      const response = await fetch(url, { signal: AbortSignal.timeout(10000) });
      if (!response.ok || !Buffer.from(await response.arrayBuffer()).equals(expected)) {
        throw new Error(`Deployment mismatch at ${url} (HTTP ${response.status})`);
      }
      console.log(`Verified ${url}`);
      break;
    } catch (error) {
      if (attempt === 8) throw error;
      await Bun.sleep(4000);
    }
  }
}

const healthUrl = new URL("/nixappstore/api/health", site);
const healthRes = await fetch(healthUrl, { signal: AbortSignal.timeout(10000) });
if (!healthRes.ok) {
  throw new Error(`Health check failed at ${healthUrl} (HTTP ${healthRes.status})`);
}
const health = (await healthRes.json()) as { status?: string; app?: string };
if (health.status !== "ok") {
  throw new Error(`Unexpected health payload: ${JSON.stringify(health)}`);
}
console.log(`Verified ${healthUrl}:`, health);

const download = await fetch(new URL("/nixappstore/download", site), { redirect: "error" });
if (download.status !== 200 || !download.headers.get("content-disposition")?.includes('.dmg"')) {
  throw new Error(`Invalid DMG download (HTTP ${download.status})`);
}
const image = new Uint8Array(await download.arrayBuffer());
if (new TextDecoder().decode(image.slice(-512, -508)) !== "koly") {
  throw new Error("Missing DMG trailer");
}
console.log("Verified direct DMG download");
