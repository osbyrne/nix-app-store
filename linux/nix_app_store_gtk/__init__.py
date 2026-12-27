"""Thin native GTK4 + libadwaita Linux UI shell for Nix App Store."""

import os
from pathlib import Path


def _read_version() -> str:
    env_ver = os.environ.get("NIX_APP_STORE_VERSION", "").strip()
    if env_ver:
        return env_ver
    here = Path(__file__).resolve()
    candidates = [
        here.parent.parent / "versionnumber.txt",
        here.parents[2] / "versionnumber.txt",
    ]
    for path in candidates:
        try:
            text = path.read_text(encoding="utf-8").strip()
            if text:
                return text
        except OSError:
            continue
    return "0.0.0-dev"


__version__ = _read_version()
