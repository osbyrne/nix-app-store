"""Applite-inspired Discover view for Nix App Store GTK4."""

from __future__ import annotations

from pathlib import Path
from typing import Any, Callable, Optional

import gi

gi.require_version("Gtk", "4.0")
gi.require_version("Adw", "1")
from gi.repository import Gdk, GLib, Gtk, Pango  # noqa: E402

from .icon_cache import IconCache, parse_desktop_icon_name

CATEGORIES = [
    "All",
    "Productivity",
    "Developer Tools",
    "Browsers",
    "Communication",
    "Media & Design",
    "Utilities",
]


def _make_app_icon_widget(
    cache: IconCache,
    cache_key: str,
    desktop_path: Optional[str],
    icon_urls: list[str],
    size: int = 52,
) -> Gtk.Widget:
    """Render local .desktop icon or cached/async-fetched PNG icon, with crisp fallback."""
    box = Gtk.Box()
    box.set_size_request(size, size)
    box.set_valign(Gtk.Align.CENTER)
    box.set_halign(Gtk.Align.CENTER)

    def _set_child(widget: Gtk.Widget) -> None:
        child = box.get_first_child()
        while child is not None:
            nxt = child.get_next_sibling()
            box.remove(child)
            child = nxt
        box.append(widget)

    # 1. Local .desktop Icon= if installed
    if desktop_path:
        icon_name = parse_desktop_icon_name(desktop_path)
        if icon_name:
            if icon_name.startswith("/") and Path(icon_name).is_file():
                try:
                    tex = Gdk.Texture.new_from_filename(icon_name)
                    img = Gtk.Image.new_from_paintable(tex)
                    img.set_pixel_size(size)
                    _set_child(img)
                    return box
                except Exception:
                    pass
            else:
                img = Gtk.Image.new_from_icon_name(icon_name)
                img.set_pixel_size(size)
                _set_child(img)
                return box

    # 2. Cached PNG on disk
    cached = cache.cached_png(cache_key)
    if cached is not None:
        try:
            tex = Gdk.Texture.new_from_filename(str(cached))
            img = Gtk.Image.new_from_paintable(tex)
            img.set_pixel_size(size)
            _set_child(img)
            return box
        except Exception:
            pass

    # 3. Clean Adwaita tinted fallback while fetching asynchronously
    fallback = Gtk.Box()
    fallback.set_size_request(size, size)
    fallback.add_css_class("nas-app-icon-fallback")
    fallback.set_halign(Gtk.Align.CENTER)
    fallback.set_valign(Gtk.Align.CENTER)
    glyph = Gtk.Image.new_from_icon_name("application-x-executable-symbolic")
    glyph.set_pixel_size(int(size * 0.5))
    glyph.set_hexpand(True)
    glyph.set_vexpand(True)
    fallback.append(glyph)
    _set_child(fallback)

    def _on_loaded(path: Optional[Path]) -> None:
        if path is None:
            return

        def _apply() -> bool:
            try:
                tex = Gdk.Texture.new_from_filename(str(path))
                img = Gtk.Image.new_from_paintable(tex)
                img.set_pixel_size(size)
                _set_child(img)
            except Exception:
                pass
            return False

        GLib.idle_add(_apply)

    cache.fetch_async(cache_key, icon_urls, _on_loaded)
    return box


def _make_install_button(label: str, icon_name: Optional[str], on_click: Callable[[], None], enabled: bool = True) -> Gtk.Button:
    btn = Gtk.Button()
    btn.add_css_class("nas-install-btn")
    btn.set_valign(Gtk.Align.CENTER)
    btn.set_sensitive(enabled)

    inner = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=5)
    inner.set_halign(Gtk.Align.CENTER)
    if icon_name:
        ico = Gtk.Image.new_from_icon_name(icon_name)
        ico.set_pixel_size(13)
        inner.append(ico)
    lbl = Gtk.Label(label=label)
    inner.append(lbl)
    btn.set_child(inner)
    btn.connect("clicked", lambda _b: on_click())
    return btn


class DiscoverPage(Gtk.ScrolledWindow):
    """Applite-style Discover grid with top-right category menu and borderless app rows."""

    def __init__(self, controller: Any) -> None:
        super().__init__()
        self.controller = controller
        self.set_vexpand(True)
        self.set_hexpand(True)
        self.set_policy(Gtk.PolicyType.NEVER, Gtk.PolicyType.AUTOMATIC)

        self.root = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=20)
        self.root.set_margin_top(12)
        self.root.set_margin_bottom(28)
        self.root.set_margin_start(24)
        self.root.set_margin_end(24)
        self.set_child(self.root)

        # Header row: Title + subtitle on left; Category selector + GitHub/Flake button on right
        header = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=12)
        title_box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=3)
        title_box.set_hexpand(True)
        title = Gtk.Label(label="Discover")
        title.set_xalign(0)
        title.add_css_class("title-1")
        subtitle = Gtk.Label(
            label="Declarative Nix apps from nixpkgs, Nix flakes, and hash-verified GitHub Releases."
        )
        subtitle.set_xalign(0)
        subtitle.set_wrap(True)
        subtitle.add_css_class("dim-label")
        title_box.append(title)
        title_box.append(subtitle)
        header.append(title_box)

        controls = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=8)
        controls.set_valign(Gtk.Align.CENTER)

        self.category_label = Gtk.Label(label="All")
        cat_inner = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=6)
        cat_inner.append(self.category_label)
        cat_chev = Gtk.Image.new_from_icon_name("pan-down-symbolic")
        cat_chev.set_pixel_size(12)
        cat_inner.append(cat_chev)

        self.category_btn = Gtk.MenuButton()
        self.category_btn.set_has_frame(False)
        self.category_btn.set_child(cat_inner)
        self.category_btn.add_css_class("nas-pill-neutral")
        cat_pop = Gtk.Popover()
        cat_box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=2)
        cat_box.set_margin_top(4)
        cat_box.set_margin_bottom(4)
        cat_box.set_margin_start(4)
        cat_box.set_margin_end(4)
        for cat in CATEGORIES:
            cbtn = Gtk.Button(label=cat)
            cbtn.add_css_class("flat")
            cbtn.set_halign(Gtk.Align.FILL)
            if cbtn.get_child() is not None:
                cbtn.get_child().set_halign(Gtk.Align.START)

            def _pick_cat(_b: Gtk.Button, c: str = cat, pop: Gtk.Popover = cat_pop) -> None:
                pop.popdown()
                self.controller.set_category(c)

            cbtn.connect("clicked", _pick_cat)
            cat_box.append(cbtn)
        cat_pop.set_child(cat_box)
        self.category_btn.set_popover(cat_pop)
        controls.append(self.category_btn)

        self.custom_btn = Gtk.Button()
        self.custom_btn.add_css_class("nas-pill-accent")
        custom_inner = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=5)
        add_ico = Gtk.Image.new_from_icon_name("list-add-symbolic")
        add_ico.set_pixel_size(13)
        custom_inner.append(add_ico)
        custom_inner.append(Gtk.Label(label="GitHub / Flake"))
        self.custom_btn.set_child(custom_inner)
        self.custom_btn.set_tooltip_text("Install from a GitHub Release or Nix flake")
        self.custom_btn.connect("clicked", lambda _b: self.controller.open_custom_install_dialog())
        controls.append(self.custom_btn)

        header.append(controls)
        self.root.append(header)

        # Setup reminder banner (shown when Nix or flake is not initialized yet)
        self.setup_banner = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=12)
        self.setup_banner.add_css_class("nas-warning-card")
        warn_ico = Gtk.Image.new_from_icon_name("dialog-warning-symbolic")
        warn_ico.set_pixel_size(20)
        warn_text = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=2)
        warn_text.set_hexpand(True)
        w1 = Gtk.Label(label="Finish setting up Nix App Store")
        w1.set_xalign(0)
        w1.add_css_class("heading")
        w2 = Gtk.Label(label="Install Nix and initialize your managed store flake before installing apps.")
        w2.set_xalign(0)
        w2.set_wrap(True)
        w2.add_css_class("dim-label")
        w2.add_css_class("caption")
        warn_text.append(w1)
        warn_text.append(w2)
        open_setup = Gtk.Button(label="Open Setup")
        open_setup.add_css_class("nas-pill-accent")
        open_setup.add_css_class("nas-pill-compact")
        open_setup.set_valign(Gtk.Align.CENTER)
        open_setup.connect("clicked", lambda _b: self.controller.select_tab("setup"))
        self.setup_banner.append(warn_ico)
        self.setup_banner.append(warn_text)
        self.setup_banner.append(open_setup)
        self.setup_banner.set_visible(False)
        self.root.append(self.setup_banner)

        # Live search progress / error row
        self.search_status_box = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=8)
        self.search_spinner = Gtk.Spinner()
        self.search_status_label = Gtk.Label(label="")
        self.search_status_label.set_xalign(0)
        self.search_status_label.add_css_class("dim-label")
        self.search_status_box.append(self.search_spinner)
        self.search_status_box.append(self.search_status_label)
        self.search_status_box.set_visible(False)
        self.root.append(self.search_status_box)

        # Live nixpkgs search results section
        self.live_section = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=12)
        live_hdr = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=8)
        self.live_title = Gtk.Label(label="nixpkgs Search Results")
        self.live_title.set_xalign(0)
        self.live_title.set_hexpand(True)
        self.live_title.add_css_class("heading")
        clear_btn = Gtk.Button(label="Clear")
        clear_btn.add_css_class("flat")
        clear_btn.connect("clicked", lambda _b: self.controller.clear_live_search())
        live_hdr.append(self.live_title)
        live_hdr.append(clear_btn)
        self.live_section.append(live_hdr)
        self.live_grid = self._make_flowbox()
        self.live_section.append(self.live_grid)
        self.live_section.set_visible(False)
        self.root.append(self.live_section)

        # Featured apps section
        feat_hdr = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=8)
        self.featured_title = Gtk.Label(label="Featured Apps")
        self.featured_title.set_xalign(0)
        self.featured_title.set_hexpand(True)
        self.featured_title.add_css_class("heading")
        self.featured_meta = Gtk.Label(label="")
        self.featured_meta.add_css_class("dim-label")
        self.featured_meta.add_css_class("caption")
        self.search_nixpkgs_link = Gtk.Button(label="Search all of nixpkgs")
        self.search_nixpkgs_link.add_css_class("flat")
        self.search_nixpkgs_link.set_visible(False)
        self.search_nixpkgs_link.connect("clicked", lambda _b: self.controller.search_nixpkgs_now())
        feat_hdr.append(self.featured_title)
        feat_hdr.append(self.search_nixpkgs_link)
        feat_hdr.append(self.featured_meta)
        self.root.append(feat_hdr)

        self.empty_box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=10)
        self.empty_box.set_halign(Gtk.Align.CENTER)
        self.empty_box.set_margin_top(24)
        self.empty_box.set_margin_bottom(24)
        self.empty_label = Gtk.Label(label="No featured apps matched your search.")
        self.empty_label.add_css_class("dim-label")
        self.empty_search_btn = _make_install_button(
            "Search nixpkgs",
            "system-search-symbolic",
            lambda: self.controller.search_nixpkgs_now(),
        )
        self.empty_box.append(self.empty_label)
        self.empty_box.append(self.empty_search_btn)
        self.empty_box.set_visible(False)
        self.root.append(self.empty_box)

        self.featured_grid = self._make_flowbox()
        self.root.append(self.featured_grid)

    def _make_flowbox(self) -> Gtk.FlowBox:
        fb = Gtk.FlowBox()
        fb.set_valign(Gtk.Align.START)
        fb.set_selection_mode(Gtk.SelectionMode.NONE)
        fb.set_homogeneous(True)
        fb.set_min_children_per_line(1)
        fb.set_max_children_per_line(3)
        fb.set_column_spacing(24)
        fb.set_row_spacing(18)
        return fb

    def _on_category_selected(self, dropdown: Gtk.DropDown, _pspec: Any) -> None:
        idx = dropdown.get_selected()
        if 0 <= idx < len(CATEGORIES):
            self.controller.set_category(CATEGORIES[idx])

    def _clear_flowbox(self, fb: Gtk.FlowBox) -> None:
        child = fb.get_first_child()
        while child is not None:
            nxt = child.get_next_sibling()
            fb.remove(child)
            child = nxt

    def _build_app_row(self, app: dict[str, Any]) -> Gtk.Widget:
        row = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=12)
        row.add_css_class("nas-app-row")
        row.set_hexpand(True)
        attr = str(app.get("attr") or "")
        name = str(app.get("name") or attr)
        summary = str(app.get("summary") or "")
        app_id = str(app.get("id") or attr or name)
        icon_urls = [str(u) for u in (app.get("iconUrls") or []) if isinstance(u, str)]
        row.set_tooltip_text(attr)

        desktop_path = self.controller.bundle_path_for(attr, name)
        installed = self.controller.is_installed(attr)

        icon = _make_app_icon_widget(
            self.controller.icon_cache,
            app_id,
            desktop_path,
            icon_urls,
            size=52,
        )
        row.append(icon)

        text_col = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=3)
        text_col.set_hexpand(True)
        text_col.set_valign(Gtk.Align.CENTER)

        title = Gtk.Label(label=name)
        title.set_xalign(0)
        title.set_ellipsize(Pango.EllipsizeMode.END)
        title.add_css_class("heading")
        text_col.append(title)

        desc = Gtk.Label(label=summary)
        desc.set_xalign(0)
        desc.set_wrap(True)
        desc.set_lines(2)
        desc.set_ellipsize(Pango.EllipsizeMode.END)
        desc.add_css_class("dim-label")
        desc.add_css_class("caption")
        text_col.append(desc)
        row.append(text_col)

        if installed:
            if desktop_path:
                action: Gtk.Widget = _make_install_button(
                    "Open",
                    None,
                    lambda p=desktop_path: self.controller.launch_desktop_app(p),
                )
            else:
                pill = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=4)
                pill.add_css_class("nas-installed-pill")
                pill.set_valign(Gtk.Align.CENTER)
                chk = Gtk.Image.new_from_icon_name("emblem-ok-symbolic")
                chk.set_pixel_size(12)
                pill.append(chk)
                pill.append(Gtk.Label(label="Installed"))
                action = pill
        else:
            action = _make_install_button(
                "Install",
                "go-down-symbolic",
                lambda a=app: self.controller.prompt_install_catalog_app(a),
                enabled=not self.controller.is_busy,
            )
        row.append(action)
        return row

    def refresh(self) -> None:
        self.custom_btn.set_sensitive(not self.controller.is_busy)
        self.setup_banner.set_visible(not self.controller.env_is_ready())

        # Sync category pill label
        cat = self.controller.selected_category
        self.category_label.set_label(cat)

        # Search status
        if self.controller.is_searching_nixpkgs:
            self.search_status_box.set_visible(True)
            self.search_spinner.set_visible(True)
            self.search_spinner.start()
            self.search_status_label.set_label(
                f'Searching nixpkgs for "{self.controller.search_query}"...'
            )
        elif self.controller.search_error:
            self.search_status_box.set_visible(True)
            self.search_spinner.stop()
            self.search_spinner.set_visible(False)
            self.search_status_label.set_label(self.controller.search_error)
        else:
            self.search_spinner.stop()
            self.search_status_box.set_visible(False)

        # Live results
        self._clear_flowbox(self.live_grid)
        live = self.controller.live_search_results
        self.live_section.set_visible(bool(live))
        if live:
            self.live_title.set_label(f"nixpkgs Search Results ({len(live)})")
            for app in live:
                self.live_grid.append(self._build_app_row(app))

        # Featured apps
        filtered = self.controller.filtered_curated_apps()
        self.featured_title.set_label("Featured Apps" if cat == "All" else cat)
        has_query = bool(self.controller.search_query.strip())
        show_search_link = has_query and not self.controller.is_searching_nixpkgs and not live
        self.search_nixpkgs_link.set_visible(show_search_link)
        self.featured_meta.set_visible(not show_search_link)
        self.featured_meta.set_label(f"{len(filtered)} apps")

        self._clear_flowbox(self.featured_grid)
        if not filtered:
            self.featured_grid.set_visible(False)
            self.empty_box.set_visible(True)
            self.empty_label.set_label(
                f'No featured apps matched "{self.controller.search_query}".'
                if has_query
                else "No featured apps in this category."
            )
            self.empty_search_btn.set_visible(has_query)
        else:
            self.empty_box.set_visible(False)
            self.featured_grid.set_visible(True)
            for app in filtered:
                self.featured_grid.append(self._build_app_row(app))
