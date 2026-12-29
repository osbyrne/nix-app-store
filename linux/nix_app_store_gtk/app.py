"""Main GTK4 + libadwaita Application and Window for Nix App Store Linux."""

from __future__ import annotations

import os
import shutil
import subprocess
import sys
from pathlib import Path
from typing import Any, Callable, Optional

import gi

gi.require_version("Gtk", "4.0")
gi.require_version("Adw", "1")
from gi.repository import Adw, Gdk, Gio, GLib, Gtk  # noqa: E402

from . import __version__
from .core_client import CoreClient, CoreError, resolve_core_binary
from .dialogs import (
    present_confirm_dialog,
    present_custom_install_dialog,
    present_external_source_dialog,
    present_install_confirmation,
)
from .icon_cache import IconCache
from .styles import APP_CSS
from .views_discover import DiscoverPage
from .views_installed import InstalledPage
from .views_setup import SetupPage
from .views_updates import UpdatesPage

TABS = [
    ("discover", "Discover", "compass-symbolic"),
    ("installed", "Installed", "package-x-generic-symbolic"),
    ("updates", "Updates", "software-update-available-symbolic"),
    ("setup", "Setup & System", "emblem-system-symbolic"),
]


class NixAppStoreWindow(Adw.ApplicationWindow):
    """Applite-inspired native GTK4 + libadwaita window backed by nix-app-store-core."""

    def __init__(self, app: Adw.Application) -> None:
        super().__init__(application=app, title="Nix App Store")
        self.set_default_size(1020, 680)
        self.set_size_request(780, 520)

        # Shared client + state
        self.icon_cache = IconCache()
        self.core = CoreClient(on_log=self._on_worker_log)

        self.selected_tab = "discover"
        self.selected_category = "All"
        self.search_query = ""
        self.config: dict[str, Any] = {}
        self.env_status: dict[str, Any] = {}
        self.manifest: dict[str, Any] = {"version": 1, "apps": []}
        self.external_sources: list[dict[str, Any]] = []
        self.check_result: Optional[dict[str, Any]] = None
        self.installed_bundles: dict[str, str] = {}
        self.curated_apps: list[dict[str, Any]] = []
        self.live_search_results: list[dict[str, Any]] = []
        self.is_searching_nixpkgs = False
        self.search_error: Optional[str] = None
        self.phase: tuple[str, str] = ("idle", "")
        self.is_busy = False
        self.logs: list[str] = []

        self._sidebar_rows: dict[str, Gtk.ListBoxRow] = {}
        self._updates_badge: Optional[Gtk.Label] = None
        self._setup_warn_icon: Optional[Gtk.Image] = None

        self._build_ui()
        self.connect("close-request", self._on_close)
        self.refresh_local_state(initial=True)

    def _build_ui(self) -> None:
        self.toast_overlay = Adw.ToastOverlay()
        self.set_content(self.toast_overlay)

        self.split = Adw.NavigationSplitView()
        self.split.set_min_sidebar_width(215)
        self.split.set_max_sidebar_width(268)
        self.toast_overlay.set_child(self.split)

        # --- Sidebar (Search bar on top + subtle divider + spacious navigation list) ---
        sidebar_toolbar = Adw.ToolbarView()
        if hasattr(sidebar_toolbar, "set_top_bar_style"):
            sidebar_toolbar.set_top_bar_style(Adw.ToolbarStyle.FLAT)
        sidebar_header = Adw.HeaderBar()
        sidebar_header.set_show_title(False)
        sidebar_toolbar.add_top_bar(sidebar_header)

        sidebar_box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=6)
        sidebar_box.set_margin_start(12)
        sidebar_box.set_margin_end(12)
        sidebar_box.set_margin_bottom(12)

        self.search_entry = Gtk.SearchEntry()
        self.search_entry.set_placeholder_text("Search")
        self.search_entry.add_css_class("nas-search-pill")
        self.search_entry.connect("search-changed", self._on_search_changed)
        self.search_entry.connect("activate", self._on_search_activate)
        sidebar_box.append(self.search_entry)

        sidebar_sep = Gtk.Separator(orientation=Gtk.Orientation.HORIZONTAL)
        sidebar_sep.add_css_class("nas-sidebar-divider")
        sidebar_box.append(sidebar_sep)

        self.sidebar_list = Gtk.ListBox()
        self.sidebar_list.add_css_class("navigation-sidebar")
        self.sidebar_list.add_css_class("nas-sidebar-list")
        self.sidebar_list.set_selection_mode(Gtk.SelectionMode.SINGLE)
        self.sidebar_list.connect("row-selected", self._on_sidebar_selected)

        for tab_id, label, icon_name in TABS:
            row = Gtk.ListBoxRow()
            row._nas_tab_id = tab_id  # type: ignore[attr-defined]
            hbox = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=12)
            hbox.set_margin_top(8)
            hbox.set_margin_bottom(8)
            hbox.set_margin_start(8)
            hbox.set_margin_end(8)

            ico = Gtk.Image.new_from_icon_name(icon_name)
            ico.set_pixel_size(17)
            lbl = Gtk.Label(label=label)
            lbl.set_xalign(0)
            lbl.set_hexpand(True)
            lbl.add_css_class("nas-sidebar-label")
            hbox.append(ico)
            hbox.append(lbl)

            if tab_id == "updates":
                badge = Gtk.Label(label="0")
                badge.add_css_class("nas-sidebar-badge")
                badge.set_visible(False)
                self._updates_badge = badge
                hbox.append(badge)
            elif tab_id == "setup":
                warn = Gtk.Image.new_from_icon_name("dialog-warning-symbolic")
                warn.set_pixel_size(14)
                warn.add_css_class("nas-dot-warn")
                warn.set_visible(False)
                self._setup_warn_icon = warn
                hbox.append(warn)

            row.set_child(hbox)
            self.sidebar_list.append(row)
            self._sidebar_rows[tab_id] = row

        sidebar_box.append(self.sidebar_list)
        sidebar_toolbar.set_content(sidebar_box)
        sidebar_page = Adw.NavigationPage.new(sidebar_toolbar, "Nix App Store")
        self.split.set_sidebar(sidebar_page)

        # --- Content pane (flat seamless top bar, no hard bar above scrolled pages) ---
        content_toolbar = Adw.ToolbarView()
        if hasattr(content_toolbar, "set_top_bar_style"):
            content_toolbar.set_top_bar_style(Adw.ToolbarStyle.FLAT)
        content_header = Adw.HeaderBar()
        content_header.set_show_title(False)
        content_toolbar.add_top_bar(content_header)

        # Transient activity banner (only shown outside Setup while busy / finished)
        self.banner = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=10)
        self.banner.add_css_class("nas-banner")
        self.banner_spinner = Gtk.Spinner()
        self.banner_label = Gtk.Label(label="")
        self.banner_label.set_xalign(0)
        self.banner_label.set_hexpand(True)
        self.banner_dismiss = Gtk.Button(label="Dismiss")
        self.banner_dismiss.add_css_class("nas-pill-neutral")
        self.banner_dismiss.add_css_class("nas-pill-compact")
        self.banner_dismiss.connect("clicked", lambda _b: self.dismiss_phase())
        self.banner.append(self.banner_spinner)
        self.banner.append(self.banner_label)
        self.banner.append(self.banner_dismiss)
        self.banner.set_visible(False)
        content_toolbar.add_top_bar(self.banner)

        self.stack = Gtk.Stack()
        self.stack.set_vexpand(True)
        self.stack.set_hexpand(True)
        self.stack.set_transition_type(Gtk.StackTransitionType.CROSSFADE)
        self.stack.set_transition_duration(120)

        self.discover_page = DiscoverPage(self)
        self.installed_page = InstalledPage(self)
        self.updates_page = UpdatesPage(self)
        self.setup_page = SetupPage(self)

        self.stack.add_named(self.discover_page, "discover")
        self.stack.add_named(self.installed_page, "installed")
        self.stack.add_named(self.updates_page, "updates")
        self.stack.add_named(self.setup_page, "setup")

        content_toolbar.set_content(self.stack)
        content_page = Adw.NavigationPage.new(content_toolbar, "Discover")
        self.split.set_content(content_page)

        self.select_tab("discover")

    def _on_close(self, _win: Any) -> bool:
        self.core.stop()
        return False

    def _on_worker_log(self, line: str) -> None:
        def _append() -> bool:
            self.logs.append(line)
            if len(self.logs) > 2000:
                self.logs = self.logs[-1500:]
            if self.selected_tab == "setup":
                self.setup_page.refresh()
            return False

        GLib.idle_add(_append)

    def _on_sidebar_selected(self, _lb: Gtk.ListBox, row: Optional[Gtk.ListBoxRow]) -> None:
        if row is None:
            return
        tab_id = getattr(row, "_nas_tab_id", None)
        if tab_id:
            self.selected_tab = tab_id
            self.stack.set_visible_child_name(tab_id)
            self._refresh_banner()
            self._refresh_active_page()

    def select_tab(self, tab_id: str) -> None:
        self.selected_tab = tab_id
        row = self._sidebar_rows.get(tab_id)
        if row is not None:
            self.sidebar_list.select_row(row)
        self.stack.set_visible_child_name(tab_id)
        self._refresh_banner()
        self._refresh_active_page()

    def _on_search_changed(self, entry: Gtk.SearchEntry) -> None:
        self.search_query = entry.get_text()
        if not self.search_query.strip():
            self.live_search_results = []
            self.search_error = None
        elif self.selected_tab != "discover":
            self.select_tab("discover")
        self.discover_page.refresh()

    def _on_search_activate(self, _entry: Gtk.SearchEntry) -> None:
        if self.search_query.strip():
            self.select_tab("discover")
            self.search_nixpkgs_now()

    def set_category(self, category: str) -> None:
        self.selected_category = category
        self.discover_page.refresh()

    def clear_live_search(self) -> None:
        self.live_search_results = []
        self.search_error = None
        self.discover_page.refresh()

    # --- State helpers ---

    def env_is_ready(self) -> bool:
        return bool(self.env_status.get("nixInstalled")) and bool(self.env_status.get("flakeExists"))

    def is_installed(self, attr: str) -> bool:
        low = attr.lower()
        for entry in self.manifest.get("apps", []):
            if str(entry.get("attr") or "").lower() == low:
                return True
            if str(entry.get("name") or "").lower() == low:
                return True
        return False

    def bundle_path_for(self, attr: str, name: str) -> Optional[str]:
        candidates = [
            attr,
            attr.lower(),
            attr.split(".")[-1].lower(),
            name,
            name.lower(),
        ]
        for key in candidates:
            hit = self.installed_bundles.get(key)
            if hit:
                return hit
        return None

    def filtered_curated_apps(self) -> list[dict[str, Any]]:
        q = self.search_query.strip().lower()
        out = []
        for app in self.curated_apps:
            cat = str(app.get("category") or "")
            if self.selected_category != "All" and cat != self.selected_category:
                continue
            if (
                not q
                or q in str(app.get("name", "")).lower()
                or q in str(app.get("attr", "")).lower()
                or q in str(app.get("summary", "")).lower()
            ):
                out.append(app)
        return out

    def updates_count(self) -> int:
        res = self.check_result or {}
        count = 0
        for it in res.get("items") or []:
            if it.get("currentVersion") and it.get("availableVersion") and it.get("currentVersion") != it.get("availableVersion"):
                count += 1
        for er in res.get("externalSources") or []:
            for p in er.get("packages") or []:
                if (
                    p.get("isInstalled")
                    and p.get("currentVersion")
                    and p.get("availableVersion")
                    and p.get("currentVersion") != p.get("availableVersion")
                ):
                    count += 1
        return count

    def has_any_update(self) -> bool:
        if self.updates_count() > 0:
            return True
        res = self.check_result or {}
        return bool(res.get("flakeLockChanged")) or bool(res.get("flakeInputUpdates"))

    # --- UI updates ---

    def _refresh_all(self) -> None:
        self._refresh_sidebar_badges()
        self._refresh_banner()
        self.discover_page.refresh()
        self.installed_page.refresh()
        self.updates_page.refresh()
        self.setup_page.refresh()

    def _refresh_active_page(self) -> None:
        if self.selected_tab == "discover":
            self.discover_page.refresh()
        elif self.selected_tab == "installed":
            self.installed_page.refresh()
        elif self.selected_tab == "updates":
            self.updates_page.refresh()
        elif self.selected_tab == "setup":
            self.setup_page.refresh()

    def _refresh_sidebar_badges(self) -> None:
        count = self.updates_count()
        if self._updates_badge is not None:
            self._updates_badge.set_label(str(count))
            self._updates_badge.set_visible(count > 0)
        if self._setup_warn_icon is not None:
            self._setup_warn_icon.set_visible(not self.env_is_ready())

    def _refresh_banner(self) -> None:
        kind, text = self.phase
        if self.selected_tab == "setup" or kind == "idle":
            self.banner.set_visible(False)
            self.banner_spinner.stop()
            return
        self.banner.set_visible(True)
        self.banner_label.set_label(text)
        if kind == "busy":
            self.banner_spinner.set_visible(True)
            self.banner_spinner.start()
            self.banner_dismiss.set_visible(False)
        else:
            self.banner_spinner.stop()
            self.banner_spinner.set_visible(False)
            self.banner_dismiss.set_visible(True)

    def dismiss_phase(self) -> None:
        self.phase = ("idle", "")
        self._refresh_banner()
        self.setup_page.refresh()

    def show_toast(self, message: str) -> None:
        self.toast_overlay.add_toast(Adw.Toast.new(message))

    def copy_to_clipboard(self, text: str) -> None:
        if not text:
            return
        display = Gdk.Display.get_default()
        if display is not None:
            display.get_clipboard().set(text)
            self.show_toast("Copied to clipboard")

    def copy_logs(self) -> None:
        self.copy_to_clipboard("\n".join(self.logs))

    def clear_logs(self) -> None:
        self.logs.clear()
        self.setup_page.refresh()

    def app_version(self) -> str:
        return __version__

    def is_self_entry(self, entry: dict[str, Any]) -> bool:
        name = str(entry.get("name") or "").lower().strip()
        repo = str(entry.get("githubRepo") or "").lower().strip()
        flake_url = str(entry.get("flakeUrl") or "").lower().strip()
        attr = str(entry.get("attr") or "").lower().strip()
        return (
            name == "nix app store"
            or repo == "osbyrne/nix-app-store"
            or "nix-app-store" in flake_url
            or attr == "nix-app-store"
        )

    def github_url_for_entry(self, entry: dict[str, Any]) -> Optional[str]:
        repo = str(entry.get("githubRepo") or "").strip()
        if repo:
            return f"https://github.com/{repo}"
        flake_url = str(entry.get("flakeUrl") or "").strip()
        if flake_url.startswith("github:"):
            parts = flake_url[len("github:"):].split("#", 1)[0].split("?", 1)[0].split("/")
            if len(parts) >= 2:
                return f"https://github.com/{parts[0]}/{parts[1]}"
        return None

    def update_item_for_entry(self, entry: dict[str, Any]) -> Optional[dict[str, Any]]:
        res = self.check_result or {}
        eid = str(entry.get("id") or "")
        key = str(entry.get("attr") or entry.get("outputAttr") or entry.get("name") or "").lower()
        for it in res.get("items") or []:
            cur = str(it.get("currentVersion") or "")
            avail = str(it.get("availableVersion") or "")
            if not avail or cur == avail:
                continue
            if eid and str(it.get("manifestEntryID") or "") == eid:
                return it
            if key and str(it.get("pname") or "").lower() == key:
                return it
        return None

    def manifest_entry_for_item(self, item: dict[str, Any]) -> Optional[dict[str, Any]]:
        eid = str(item.get("manifestEntryID") or "")
        pname = str(item.get("pname") or "").lower()
        for entry in self.manifest.get("apps", []):
            if eid and str(entry.get("id") or "") == eid:
                return entry
            ekey = str(entry.get("attr") or entry.get("outputAttr") or entry.get("name") or "").lower()
            if pname and (ekey == pname or str(entry.get("name") or "").lower() == pname):
                return entry
        return None

    def open_url(self, url: str) -> None:
        if not url:
            return
        if sys.platform == "darwin":
            subprocess.Popen(["open", url], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
            return
        xdg = shutil.which("xdg-open")
        if xdg:
            subprocess.Popen([xdg, url], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
            return
        self.show_toast(url)

    def open_path_in_editor(self, path: str) -> None:
        expanded = str(Path(path).expanduser())
        if not os.path.exists(expanded):
            self.show_toast(f"Not found: {path}")
            return
        if sys.platform == "darwin":
            subprocess.Popen(["open", expanded], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
            return
        xdg = shutil.which("xdg-open")
        if xdg:
            subprocess.Popen([xdg, expanded], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
            return
        self.show_toast(expanded)

    def reveal_path(self, path: str) -> None:
        expanded = Path(path).expanduser()
        if not expanded.exists():
            self.show_toast(f"Not found: {path}")
            return
        if sys.platform == "darwin":
            subprocess.Popen(["open", "-R", str(expanded)], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
            return
        parent = str(expanded if expanded.is_dir() else expanded.parent)
        xdg = shutil.which("xdg-open")
        if xdg:
            subprocess.Popen([xdg, parent], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
            return
        self.show_toast(parent)

    def launch_desktop_app(self, desktop_path: str) -> None:
        if sys.platform == "darwin" and desktop_path.endswith(".app"):
            subprocess.Popen(
                ["open", desktop_path],
                stdout=subprocess.DEVNULL,
                stderr=subprocess.DEVNULL,
                start_new_session=True,
            )
            return
        gio_bin = shutil.which("gio")
        if gio_bin:
            subprocess.Popen(
                [gio_bin, "launch", desktop_path],
                stdout=subprocess.DEVNULL,
                stderr=subprocess.DEVNULL,
                start_new_session=True,
            )
            return
        gtk_launch = shutil.which("gtk-launch")
        if gtk_launch:
            stem = Path(desktop_path).stem
            subprocess.Popen(
                [gtk_launch, stem],
                stdout=subprocess.DEVNULL,
                stderr=subprocess.DEVNULL,
                start_new_session=True,
            )
            return
        self.show_toast(f"Desktop entry: {desktop_path}")

    # --- Core RPC calls ---

    def _apply_state_data(self, data: dict[str, Any]) -> None:
        if "config" in data and isinstance(data["config"], dict):
            self.config = data["config"]
        if "envStatus" in data and isinstance(data["envStatus"], dict):
            self.env_status = data["envStatus"]
        if "manifest" in data and isinstance(data["manifest"], dict):
            self.manifest = data["manifest"]
        if "externalSources" in data and isinstance(data["externalSources"], list):
            self.external_sources = data["externalSources"]
        if "installedBundles" in data and isinstance(data["installedBundles"], dict):
            self.installed_bundles = data["installedBundles"]
        if "curatedApps" in data and isinstance(data["curatedApps"], list):
            self.curated_apps = data["curatedApps"]
        if "cachedCheck" in data and isinstance(data["cachedCheck"], dict):
            self.check_result = data["cachedCheck"]

    def _run_core(
        self,
        op: str,
        params: Optional[dict[str, Any]],
        busy_label: Optional[str],
        on_ok: Callable[[dict[str, Any]], None],
        on_err: Optional[Callable[[str], None]] = None,
    ) -> None:
        if busy_label is not None:
            self.is_busy = True
            self.phase = ("busy", busy_label)
            self._refresh_all()

        fut = self.core.call_async(op, params)

        def _done(f: Any) -> None:
            try:
                resp = f.result()
                err_msg: Optional[str] = None
            except CoreError as exc:
                resp = None
                err_msg = str(exc)
            except Exception as exc:
                resp = None
                err_msg = str(exc)

            def _ui_finish() -> bool:
                if busy_label is not None:
                    self.is_busy = False
                if err_msg is not None:
                    if busy_label is not None:
                        self.phase = ("err", err_msg)
                    if on_err is not None:
                        on_err(err_msg)
                    else:
                        self.show_toast(err_msg)
                elif resp is not None:
                    if busy_label is not None:
                        self.phase = ("ok", str(resp.get("message") or "Done."))
                    on_ok(resp)
                self._refresh_all()
                return False

            GLib.idle_add(_ui_finish)

        fut.add_done_callback(_done)

    def refresh_local_state(self, initial: bool = False) -> None:
        op = "get_state" if initial else "refresh_local"
        self._run_core(
            op=op,
            params={},
            busy_label=None,
            on_ok=lambda resp: self._apply_state_data(resp.get("data") or {}),
        )

    def search_nixpkgs_now(self) -> None:
        q = self.search_query.strip()
        if not q or self.is_searching_nixpkgs:
            return
        self.is_searching_nixpkgs = True
        self.search_error = None
        self.discover_page.refresh()

        def _ok(resp: dict[str, Any]) -> None:
            self.is_searching_nixpkgs = False
            data = resp.get("data")
            self.live_search_results = data if isinstance(data, list) else []
            if not self.live_search_results:
                self.search_error = f'No nixpkgs packages matched "{q}".'

        def _err(msg: str) -> None:
            self.is_searching_nixpkgs = False
            self.search_error = msg

        self._run_core("search_nixpkgs", {"query": q}, None, _ok, _err)

    def prompt_install_catalog_app(self, app: dict[str, Any]) -> None:
        attr = str(app.get("attr") or "")
        req = {
            "displayName": str(app.get("name") or attr),
            "kind": "nixpkgs",
            "nixpkgsAttr": attr,
            "targetSummary": f"nixpkgs#{attr}",
            "description": str(app.get("summary") or ""),
        }
        present_install_confirmation(self, req, self.install_app)

    def open_custom_install_dialog(self) -> None:
        present_custom_install_dialog(
            self,
            lambda req: present_install_confirmation(self, req, self.install_app),
        )

    def install_app(self, request: dict[str, Any]) -> None:
        name = str(request.get("displayName") or "App")
        self._run_core(
            op="install_app",
            params={**request, "config": self.config},
            busy_label=f"Installing {name}...",
            on_ok=lambda resp: self._apply_state_data(resp.get("data") or {}),
        )

    def confirm_remove_app(self, entry: dict[str, Any]) -> None:
        name = str(entry.get("name") or "app")
        eid = str(entry.get("id") or "")
        present_confirm_dialog(
            parent=self,
            heading=f"Remove {name}?",
            body="This removes the app from apps.json and rebuilds your managed Linux Nix profile.",
            confirm_label=f"Remove {name}",
            destructive=True,
            on_confirm=lambda: self._run_core(
                op="remove_app",
                params={"id": eid, "config": self.config},
                busy_label=f"Removing {name}...",
                on_ok=lambda resp: self._apply_state_data(resp.get("data") or {}),
            ),
        )

    def check_updates(self) -> None:
        def _ok(resp: dict[str, Any]) -> None:
            data = resp.get("data")
            if isinstance(data, dict):
                self.check_result = data

        self._run_core("check_updates", {"config": self.config}, "Checking for updates...", _ok)

    def update_all(self) -> None:
        res = self.check_result or {}
        ext_ids = [
            str(er.get("sourceID"))
            for er in (res.get("externalSources") or [])
            if any(
                p.get("isInstalled") and p.get("currentVersion") != p.get("availableVersion")
                for p in (er.get("packages") or [])
            )
        ]

        def _ok(resp: dict[str, Any]) -> None:
            data = resp.get("data")
            if isinstance(data, dict):
                self.check_result = data

        self._run_core(
            "update_all",
            {"config": self.config, "externalSourceIds": ext_ids},
            "Updating all packages...",
            _ok,
        )

    def update_input(self, input_name: str) -> None:
        def _ok(resp: dict[str, Any]) -> None:
            data = resp.get("data")
            if isinstance(data, dict):
                self.check_result = data

        self._run_core(
            "update_input",
            {"config": self.config, "inputName": input_name, "displayName": input_name},
            f"Updating {input_name}...",
            _ok,
        )

    def update_github_app(self, entry_id: str, name: str) -> None:
        def _ok(resp: dict[str, Any]) -> None:
            data = resp.get("data")
            if isinstance(data, dict):
                self.check_result = data

        self._run_core(
            "update_github_app",
            {"config": self.config, "id": entry_id},
            f"Updating {name}...",
            _ok,
        )

    def update_external_source(self, source_id: str, name: str) -> None:
        def _ok(resp: dict[str, Any]) -> None:
            data = resp.get("data")
            if isinstance(data, dict):
                self.check_result = data

        self._run_core(
            "update_external",
            {"config": self.config, "sourceId": source_id},
            f"Updating {name}...",
            _ok,
        )

    def install_determinate_nix(self) -> None:
        self._run_core(
            "install_determinate_nix",
            {"config": self.config},
            "Installing Determinate Nix...",
            lambda resp: self._apply_state_data(resp.get("data") or {}),
        )

    def init_flake(self) -> None:
        self._run_core(
            "init_flake",
            {"config": self.config},
            "Initializing Nix App Store flake...",
            lambda resp: self._apply_state_data(resp.get("data") or {}),
        )

    def save_config(self, new_cfg: dict[str, Any]) -> None:
        def _ok(resp: dict[str, Any]) -> None:
            self._apply_state_data(resp.get("data") or {})
            self.show_toast("Configuration saved")

        self._run_core("save_config", {"config": new_cfg}, None, _ok)

    def toggle_launch_agent(self, enable: bool) -> None:
        core_bin = resolve_core_binary()
        self._run_core(
            "toggle_launch_agent",
            {"enabled": enable, "executablePath": core_bin, "config": self.config},
            "Updating background timer...",
            lambda resp: self._apply_state_data(resp.get("data") or {}),
        )

    def open_external_source_dialog(self) -> None:
        present_external_source_dialog(
            self,
            lambda payload: self._run_core(
                "add_external",
                {"source": payload, "config": self.config},
                None,
                lambda resp: (
                    self._apply_state_data(resp.get("data") or {}),
                    self.show_toast("External source added"),
                ),
            ),
        )

    def confirm_remove_external_source(self, source: dict[str, Any]) -> None:
        name = str(source.get("name") or "source")
        sid = str(source.get("id") or "")
        present_confirm_dialog(
            parent=self,
            heading=f"Stop tracking {name}?",
            body="This only removes the tracking entry. The external Nix installation itself is not modified.",
            confirm_label="Remove External Source",
            destructive=True,
            on_confirm=lambda: self._run_core(
                "remove_external",
                {"id": sid, "config": self.config},
                None,
                lambda resp: self._apply_state_data(resp.get("data") or {}),
            ),
        )

    def build_link(self, kind: str, target: str, name: str, callback: Callable[[str], None]) -> None:
        def _ok(resp: dict[str, Any]) -> None:
            data = resp.get("data") or {}
            url = str(data.get("url") or "")
            if url:
                callback(url)

        self._run_core("build_link", {"kind": kind, "target": target, "name": name}, None, _ok)

    def handle_deep_link(self, raw_url: str) -> None:
        def _ok(resp: dict[str, Any]) -> None:
            data = resp.get("data") or {}
            kind = str(data.get("kind") or "")
            if kind == "install" and isinstance(data.get("request"), dict):
                present_install_confirmation(self, data["request"], self.install_app)
            elif kind == "openUpdates":
                self.select_tab("updates")
            elif kind == "openInstalled":
                self.select_tab("installed")
            elif kind == "openSetup":
                self.select_tab("setup")
            elif kind == "search":
                q = str(data.get("query") or "")
                self.select_tab("discover")
                self.search_entry.set_text(q)
                if q:
                    self.search_nixpkgs_now()

        self._run_core("parse_link", {"input": raw_url}, None, _ok)


class NixAppStoreApplication(Adw.Application):
    """Single-instance Adwaita application supporting nix-app-store:// deep links."""

    def __init__(self) -> None:
        super().__init__(
            application_id="dev.osbyrne.NixAppStore",
            flags=Gio.ApplicationFlags.HANDLES_COMMAND_LINE,
        )
        self.window: Optional[NixAppStoreWindow] = None
        self._css_loaded = False

    def _ensure_css(self) -> None:
        if self._css_loaded:
            return
        display = Gdk.Display.get_default()
        if display is None:
            return
        provider = Gtk.CssProvider()
        if hasattr(provider, "load_from_string"):
            provider.load_from_string(APP_CSS)
        else:
            provider.load_from_data(APP_CSS.encode("utf-8"))
        Gtk.StyleContext.add_provider_for_display(
            display,
            provider,
            Gtk.STYLE_PROVIDER_PRIORITY_APPLICATION,
        )
        self._css_loaded = True

    def do_activate(self) -> None:
        self._ensure_css()
        if self.window is None:
            self.window = NixAppStoreWindow(self)
        self.window.present()

    def do_command_line(self, command_line: Gio.ApplicationCommandLine) -> int:
        args = command_line.get_arguments()[1:]
        self.activate()
        pending_url: Optional[str] = None
        i = 0
        while i < len(args):
            a = args[i]
            if a == "--open-url" and i + 1 < len(args):
                pending_url = args[i + 1]
                i += 2
                continue
            if a.startswith("nix-app-store://"):
                pending_url = a
            i += 1
        if pending_url and self.window is not None:
            self.window.handle_deep_link(pending_url)
        return 0


def main(argv: Optional[list[str]] = None) -> int:
    args = list(sys.argv[1:] if argv is None else argv)

    # Headless background update check: forward directly to nix-app-store-core (no display needed)
    if "--check" in args:
        core_bin = resolve_core_binary()
        os.execv(core_bin, [core_bin, "--check"])

    if "--version" in args:
        core_bin = resolve_core_binary()
        os.execv(core_bin, [core_bin, "--version"])

    app = NixAppStoreApplication()
    return int(app.run([sys.argv[0], *args]))
