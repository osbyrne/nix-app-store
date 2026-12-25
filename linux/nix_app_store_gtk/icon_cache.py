"""Asynchronous XDG disk + memory icon cache for real app icons."""

from __future__ import annotations

import os
import threading
import time
import urllib.error
import urllib.request
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path
from typing import Callable, Optional


MISS_TTL_SECONDS = 60 * 60 * 24


def xdg_icon_cache_dir() -> Path:
    base = os.environ.get("XDG_CACHE_HOME", "").strip()
    if base:
        root = Path(base)
    else:
        root = Path.home() / ".cache"
    path = root / "nix-app-store" / "icons"
    path.mkdir(parents=True, exist_ok=True)
    return path


def safe_cache_stem(key: str) -> str:
    cleaned = "".join(
        ch if (ch.isascii() and (ch.isalnum() or ch in "-_")) else "_"
        for ch in key
    )
    return cleaned or "icon"


def parse_desktop_icon_name(desktop_file: str) -> Optional[str]:
    """Read Icon= from a .desktop entry if present."""
    try:
        with open(desktop_file, "r", encoding="utf-8", errors="replace") as fh:
            for raw in fh:
                line = raw.strip()
                if line.startswith("Icon="):
                    val = line[5:].strip()
                    return val or None
    except OSError:
        return None
    return None


class IconCache:
    """Thread-safe icon fetcher and XDG disk cache."""

    def __init__(self, cache_dir: Optional[Path] = None) -> None:
        self.cache_dir = cache_dir or xdg_icon_cache_dir()
        self.cache_dir.mkdir(parents=True, exist_ok=True)
        self._lock = threading.Lock()
        self._failed: set[str] = set()
        self._in_flight: dict[str, list[Callable[[Optional[Path]], None]]] = {}
        self._executor = ThreadPoolExecutor(max_workers=6, thread_name_prefix="nas-icon")

    def png_path(self, key: str) -> Path:
        return self.cache_dir / f"{safe_cache_stem(key)}.png"

    def miss_path(self, key: str) -> Path:
        return self.cache_dir / f"{safe_cache_stem(key)}.miss"

    def cached_png(self, key: str) -> Optional[Path]:
        path = self.png_path(key)
        if path.is_file() and path.stat().st_size > 0:
            return path
        return None

    def _has_fresh_miss(self, key: str) -> bool:
        path = self.miss_path(key)
        if not path.is_file():
            return False
        try:
            age = time.time() - path.stat().st_mtime
            return age < MISS_TTL_SECONDS
        except OSError:
            return False

    def fetch_async(
        self,
        key: str,
        urls: list[str],
        callback: Callable[[Optional[Path]], None],
    ) -> None:
        hit = self.cached_png(key)
        if hit is not None:
            callback(hit)
            return
        if not urls:
            callback(None)
            return

        with self._lock:
            if key in self._failed or self._has_fresh_miss(key):
                self._failed.add(key)
                callback(None)
                return
            waiters = self._in_flight.get(key)
            if waiters is not None:
                waiters.append(callback)
                return
            self._in_flight[key] = [callback]

        self._executor.submit(self._worker, key, list(urls))

    def _worker(self, key: str, urls: list[str]) -> None:
        result: Optional[Path] = None
        png = self.png_path(key)
        miss = self.miss_path(key)
        tmp = self.cache_dir / f"{safe_cache_stem(key)}.tmp.{os.getpid()}"

        for url in urls:
            if not url.startswith("https://"):
                continue
            req = urllib.request.Request(
                url,
                headers={"User-Agent": "NixAppStore/0.6"},
            )
            try:
                with urllib.request.urlopen(req, timeout=8) as resp:
                    if resp.status != 200:
                        continue
                    data = resp.read(2 * 1024 * 1024)
                    # Verify PNG magic bytes before caching
                    if len(data) < 8 or not data.startswith(b"\x89PNG\r\n\x1a\n"):
                        continue
                    tmp.write_bytes(data)
                    tmp.replace(png)
                    if miss.exists():
                        miss.unlink(missing_ok=True)
                    result = png
                    break
            except (OSError, urllib.error.URLError, ValueError):
                continue
            finally:
                if tmp.exists():
                    tmp.unlink(missing_ok=True)

        if result is None:
            try:
                miss.write_bytes(b"")
            except OSError:
                pass

        with self._lock:
            if result is None:
                self._failed.add(key)
            callbacks = self._in_flight.pop(key, [])

        for cb in callbacks:
            cb(result)
