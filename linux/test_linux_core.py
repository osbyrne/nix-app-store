"""Cross-platform unit + integration tests for the Linux GTK4 shell's core client and icon cache."""

from __future__ import annotations

import os
import tempfile
import unittest
from pathlib import Path

from nix_app_store_gtk.core_client import CoreClient
from nix_app_store_gtk.icon_cache import IconCache, parse_desktop_icon_name, safe_cache_stem


class IconCacheTests(unittest.TestCase):
    def test_safe_cache_stem(self) -> None:
        self.assertEqual(safe_cache_stem("kdePackages.kdenlive"), "kdePackages_kdenlive")
        self.assertEqual(safe_cache_stem("firefox-bin"), "firefox-bin")
        self.assertEqual(safe_cache_stem(""), "icon")

    def test_parse_desktop_icon_name(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            desk = Path(tmp) / "ghostty.desktop"
            desk.write_text("[Desktop Entry]\nName=Ghostty\nIcon=com.mitchellh.ghostty\n", encoding="utf-8")
            self.assertEqual(parse_desktop_icon_name(str(desk)), "com.mitchellh.ghostty")

    def test_cached_png_hit(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            cache = IconCache(cache_dir=Path(tmp))
            png = cache.png_path("ghostty")
            png.write_bytes(b"\x89PNG\r\n\x1a\nfake")
            self.assertEqual(cache.cached_png("ghostty"), png)
            self.assertIsNone(cache.cached_png("missing"))


class CoreClientIntegrationTests(unittest.TestCase):
    def _find_local_core(self) -> str | None:
        repo = Path(__file__).resolve().parent.parent
        for candidate in (
            repo / "target" / "release" / "Nix App Store.app" / "Contents" / "MacOS" / "nix-app-store-core",
            repo / "target" / "nix-app-store-core",
        ):
            if candidate.is_file() and os.access(candidate, os.X_OK):
                return str(candidate)
        return None

    def test_worker_get_state_and_parse_link(self) -> None:
        core_bin = self._find_local_core()
        if core_bin is None:
            self.skipTest("nix-app-store-core binary not built yet")

        client = CoreClient(core_bin=core_bin)
        try:
            resp = client.call("get_state", timeout=10)
            self.assertEqual(resp.get("kind"), "ok")
            data = resp.get("data") or {}
            self.assertIn("curatedApps", data)
            self.assertGreater(len(data["curatedApps"]), 20)
            self.assertIn("iconUrls", data["curatedApps"][0])

            link_resp = client.call(
                "parse_link",
                {"input": "nix-app-store://install?github=osbyrne/nix-app-store&name=Nix%20App%20Store"},
                timeout=10,
            )
            self.assertEqual(link_resp.get("kind"), "ok")
            link_data = link_resp.get("data") or {}
            self.assertEqual(link_data.get("kind"), "install")
            self.assertEqual(link_data["request"]["kind"], "githubRelease")

            built = client.call(
                "build_link",
                {"kind": "githubRelease", "target": "osbyrne/nix-app-store", "name": "Nix App Store"},
                timeout=10,
            )
            self.assertEqual(built.get("kind"), "ok")
            self.assertIn("github=osbyrne/nix-app-store", (built.get("data") or {}).get("url", ""))
        finally:
            client.stop()


if __name__ == "__main__":
    unittest.main()
