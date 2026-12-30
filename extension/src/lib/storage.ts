import { Effect } from "effect";
import type { GithubInspection } from "./github";

const MUTED_HOSTS_KEY = "nix_app_store_muted_hosts";
const AUTO_POPUP_KEY = "nix_app_store_auto_popup";
const GITHUB_CACHE_KEY = "nix_app_store_github_cache";

const CACHE_HIT_TTL_MS = 30 * 60 * 1000; // 30 minutes
const CACHE_MISS_TTL_MS = 10 * 60 * 1000; // 10 minutes
const MAX_CACHE_ENTRIES = 100;

function normalizeHost(host: string): string {
  return host.trim().toLowerCase().replace(/^www\./, "");
}

export function getMutedHosts(): Effect.Effect<ReadonlyArray<string>> {
  return Effect.tryPromise({
    try: async () => {
      const data = await browser.storage.local.get(MUTED_HOSTS_KEY);
      const raw = data[MUTED_HOSTS_KEY];
      return Array.isArray(raw) ? raw.filter((v): v is string => typeof v === "string") : [];
    },
    catch: () => [] as ReadonlyArray<string>,
  }).pipe(Effect.catch(() => Effect.succeed([] as ReadonlyArray<string>)));
}

export function isHostMuted(hostname: string): Effect.Effect<boolean> {
  const target = normalizeHost(hostname);
  return getMutedHosts().pipe(Effect.map((hosts) => hosts.includes(target)));
}

export function muteHost(hostname: string): Effect.Effect<ReadonlyArray<string>> {
  const target = normalizeHost(hostname);
  return Effect.gen(function* () {
    const existing = yield* getMutedHosts();
    if (existing.includes(target)) return existing;
    const next = [...existing, target].sort();
    yield* Effect.tryPromise({
      try: () => browser.storage.local.set({ [MUTED_HOSTS_KEY]: next }),
      catch: () => undefined,
    }).pipe(Effect.catch(() => Effect.void));
    return next;
  });
}

export function unmuteHost(hostname: string): Effect.Effect<ReadonlyArray<string>> {
  const target = normalizeHost(hostname);
  return Effect.gen(function* () {
    const existing = yield* getMutedHosts();
    const next = existing.filter((h) => h !== target);
    yield* Effect.tryPromise({
      try: () => browser.storage.local.set({ [MUTED_HOSTS_KEY]: next }),
      catch: () => undefined,
    }).pipe(Effect.catch(() => Effect.void));
    return next;
  });
}

export function getAutoPopupEnabled(): Effect.Effect<boolean> {
  return Effect.tryPromise({
    try: async () => {
      const data = await browser.storage.local.get(AUTO_POPUP_KEY);
      const raw = data[AUTO_POPUP_KEY];
      return typeof raw === "boolean" ? raw : true;
    },
    catch: () => true,
  }).pipe(Effect.catch(() => Effect.succeed(true)));
}

export function setAutoPopupEnabled(enabled: boolean): Effect.Effect<boolean> {
  return Effect.tryPromise({
    try: async () => {
      await browser.storage.local.set({ [AUTO_POPUP_KEY]: enabled });
      return enabled;
    },
    catch: () => enabled,
  }).pipe(Effect.catch(() => Effect.succeed(enabled)));
}

type GithubCacheMap = Record<string, GithubInspection>;

export function getCachedGithubInspection(
  fullName: string,
): Effect.Effect<GithubInspection | null> {
  const key = fullName.toLowerCase();
  return Effect.tryPromise({
    try: async () => {
      const data = await browser.storage.local.get(GITHUB_CACHE_KEY);
      const map = (data[GITHUB_CACHE_KEY] ?? {}) as GithubCacheMap;
      const entry = map[key];
      if (!entry) return null;

      const ttl = entry.bestMacAsset || entry.hasFlakeNix
        ? CACHE_HIT_TTL_MS
        : CACHE_MISS_TTL_MS;

      if (Date.now() - entry.fetchedAt > ttl) {
        return null;
      }
      return entry;
    },
    catch: () => null,
  }).pipe(Effect.catch(() => Effect.succeed(null)));
}

export function setCachedGithubInspection(
  inspection: GithubInspection,
): Effect.Effect<void> {
  const key = inspection.fullName.toLowerCase();
  return Effect.tryPromise({
    try: async () => {
      const data = await browser.storage.local.get(GITHUB_CACHE_KEY);
      const map: GithubCacheMap = { ...((data[GITHUB_CACHE_KEY] ?? {}) as GithubCacheMap) };
      map[key] = inspection;

      const keys = Object.keys(map);
      if (keys.length > MAX_CACHE_ENTRIES) {
        const sorted = keys.sort(
          (a, b) => (map[a]?.fetchedAt ?? 0) - (map[b]?.fetchedAt ?? 0),
        );
        for (const oldKey of sorted.slice(0, keys.length - MAX_CACHE_ENTRIES)) {
          delete map[oldKey];
        }
      }

      await browser.storage.local.set({ [GITHUB_CACHE_KEY]: map });
    },
    catch: () => undefined,
  }).pipe(Effect.catch(() => Effect.void));
}
