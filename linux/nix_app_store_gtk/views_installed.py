"""Applite-inspired Installed apps view for Nix App Store GTK4."""

from __future__ import annotations

from pathlib import Path
from typing import Any, Callable, Optional

import gi

gi.require_version("Gtk", "4.0")
gi.require_version("Adw", "1")
from gi.repository import Adw, Gtk, Pango  # noqa: E402

from .views_discover import _make_app_icon_widget


def _make_pill_button(
    label: str,
    variant: str = "accent",
    icon_name: Optional[str] = None,
    compact: bool = False,
    enabled: bool = True,
    on_click: Optional[Callable[[], None]] = None,
) -> Gtk.Button:
    btn = Gtk.Button()
    btn.add_css_class(f"nas-pill-{variant}")
    if compact:
        btn.add_css_class("nas-pill-compact")
    btn.set_valign(Gtk.Align.CENTER)
    btn.set_sensitive(enabled)
    inner = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=5)
    inner.set_halign(Gtk.Align.CENTER)
    if icon_name:
        ico = Gtk.Image.new_from_icon_name(icon_name)
        ico.set_pixel_size(13 if not compact else 12)
        inner.append(ico)
    inner.append(Gtk.Label(label=label))
    btn.set_child(inner)
    if on_click is not None:
        btn.connect("clicked", lambda _b: on_click())
    return btn


def _make_icon_button(
    icon_name: str,
    tooltip: str,
    enabled: bool = True,
    on_click: Optional[Callable[[], None]] = None,
) -> Gtk.Button:
    btn = Gtk.Button()
    btn.set_icon_name(icon_name)
    btn.set_tooltip_text(tooltip)
    btn.add_css_class("nas-icon-btn")
    btn.set_valign(Gtk.Align.CENTER)
    btn.set_sensitive(enabled)
    if on_click is not None:
        btn.connect("clicked", lambda _b: on_click())
    return btn


def _make_overflow_menu(
    items: list[tuple[str, str, Callable[[], None], bool]],
    enabled: bool = True,
) -> Gtk.MenuButton:
    """Create a horizontal `…` menu button with clean popover rows."""
    mb = Gtk.MenuButton()
    mb.set_icon_name("view-more-horizontal-symbolic")
    mb.set_has_frame(False)
    mb.add_css_class("nas-icon-btn")
    mb.set_valign(Gtk.Align.CENTER)
    mb.set_tooltip_text("More actions")
    mb.set_sensitive(enabled)

    popover = Gtk.Popover()
    vbox = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=2)
    vbox.set_margin_top(4)
    vbox.set_margin_bottom(4)
    vbox.set_margin_start(4)
    vbox.set_margin_end(4)

    for idx, (label, icon_name, callback, is_destructive) in enumerate(items):
        if is_destructive and idx > 0:
            sep = Gtk.Separator(orientation=Gtk.Orientation.HORIZONTAL)
            sep.set_margin_top(3)
            sep.set_margin_bottom(3)
            vbox.append(sep)
        row_btn = Gtk.Button()
        row_btn.add_css_class("flat")
        if is_destructive:
            row_btn.add_css_class("nas-menu-item-destructive")
        hbox = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=8)
        ico = Gtk.Image.new_from_icon_name(icon_name)
        ico.set_pixel_size(14)
        lbl = Gtk.Label(label=label)
        lbl.set_xalign(0)
        hbox.append(ico)
        hbox.append(lbl)
        row_btn.set_child(hbox)

        def _clicked(_b: Gtk.Button, cb: Callable[[], None] = callback, pop: Gtk.Popover = popover) -> None:
            pop.popdown()
            cb()

        row_btn.connect("clicked", _clicked)
        vbox.append(row_btn)

    popover.set_child(vbox)
    mb.set_popover(popover)
    return mb


class InstalledPage(Gtk.ScrolledWindow):
    """Manage, launch, update, or remove declaratively installed Nix apps."""

    def __init__(self, controller: Any) -> None:
        super().__init__()
        self.controller = controller
        self.filter_mode = "store"  # store | all | gui
        self.filter_text = ""

        self.set_vexpand(True)
        self.set_hexpand(True)
        self.set_policy(Gtk.PolicyType.NEVER, Gtk.PolicyType.AUTOMATIC)

        self.root = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=18)
        self.root.set_margin_top(12)
        self.root.set_margin_bottom(28)
        self.root.set_margin_start(24)
        self.root.set_margin_end(24)
        self.set_child(self.root)

        # Header
        hdr = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=12)
        tbox = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=3)
        tbox.set_hexpand(True)
        t = Gtk.Label(label="Installed")
        t.set_xalign(0)
        t.add_css_class("title-1")
        sub = Gtk.Label(label="Manage, launch, update, or remove apps in your Nix configuration.")
        sub.set_xalign(0)
        sub.add_css_class("dim-label")
        tbox.append(t)
        tbox.append(sub)
        hdr.append(tbox)

        self.refresh_btn = _make_pill_button(
            "Refresh",
            variant="neutral",
            icon_name="view-refresh-symbolic",
            on_click=lambda: self.controller.refresh_local_state(),
        )
        hdr.append(self.refresh_btn)
        self.root.append(hdr)

        # Controls row: congruent capsule segmented control + capsule search filter
        ctrl = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=12)
        seg = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=3)
        seg.add_css_class("nas-segmented")
        self.btn_store = Gtk.ToggleButton(label="Nix App Store")
        self.btn_store.set_active(True)
        self.btn_all = Gtk.ToggleButton(label="All Flake Packages")
        self.btn_all.set_group(self.btn_store)
        self.btn_gui = Gtk.ToggleButton(label="GUI Apps")
        self.btn_gui.set_group(self.btn_store)
        self.btn_store.connect("toggled", lambda b: self._set_mode("store") if b.get_active() else None)
        self.btn_all.connect("toggled", lambda b: self._set_mode("all") if b.get_active() else None)
        self.btn_gui.connect("toggled", lambda b: self._set_mode("gui") if b.get_active() else None)
        for b in (self.btn_store, self.btn_all, self.btn_gui):
            b.add_css_class("nas-segmented-btn")
            seg.append(b)
        ctrl.append(seg)

        spacer = Gtk.Box()
        spacer.set_hexpand(True)
        ctrl.append(spacer)

        self.filter_entry = Gtk.SearchEntry()
        self.filter_entry.set_placeholder_text("Filter installed...")
        self.filter_entry.set_width_chars(22)
        self.filter_entry.add_css_class("nas-search-pill")
        self.filter_entry.connect("search-changed", self._on_filter_changed)
        ctrl.append(self.filter_entry)
        self.root.append(ctrl)

        self.content_box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=20)
        self.root.append(self.content_box)

    def _set_mode(self, mode: str) -> None:
        self.filter_mode = mode
        self.refresh()

    def _on_filter_changed(self, entry: Gtk.SearchEntry) -> None:
        self.filter_text = entry.get_text().strip().lower()
        self.refresh()

    def _clear_content(self) -> None:
        child = self.content_box.get_first_child()
        while child is not None:
            nxt = child.get_next_sibling()
            self.content_box.remove(child)
            child = nxt

    def _clean_source_subtitle(self, entry: dict[str, Any], is_self: bool) -> str:
        if is_self:
            return f"This app · v{self.controller.app_version()}"
        kind = str(entry.get("kind") or "nixpkgs")
        ver = str(entry.get("releaseVersion") or "")
        if kind == "githubRelease":
            repo = str(entry.get("githubRepo") or entry.get("name") or "")
            return f"{repo} · v{ver}" if ver else repo
        if kind == "flake":
            base = str(entry.get("flakeUrl") or "flake")
            if base.startswith("github:"):
                base = base[len("github:"):]
            out = str(entry.get("outputAttr") or "")
            if out and out != "default":
                return f"{base}#{out}"
            return base
        return f"nixpkgs · {entry.get('attr') or entry.get('name') or ''}"

    def refresh(self) -> None:
        self.refresh_btn.set_sensitive(not self.controller.is_busy)
        self._clear_content()

        if self.filter_mode == "store":
            self._render_store_managed()
        else:
            self._render_evaluated(gui_only=(self.filter_mode == "gui"))

    def _render_store_managed(self) -> None:
        apps = self.controller.manifest.get("apps", [])
        q = self.filter_text
        filtered_apps = [
            a
            for a in apps
            if not q
            or q in str(a.get("name", "")).lower()
            or q in str(a.get("attr", "")).lower()
            or q in str(a.get("githubRepo", "")).lower()
            or q in str(a.get("flakeUrl", "")).lower()
        ]

        ext_sources = self.controller.external_sources
        check_res = self.controller.check_result or {}
        ext_results = {
            str(r.get("sourceID", "")): r
            for r in (check_res.get("externalSources") or [])
        }

        if not filtered_apps and not ext_sources:
            status = Adw.StatusPage()
            status.set_icon_name("package-x-generic-symbolic")
            status.set_title(
                "No apps installed via Nix App Store yet" if not apps else "No matching apps"
            )
            status.set_description(
                "Browse Discover or click a nix-app-store:// link to install apps declaratively."
            )
            if not apps:
                btn = _make_pill_button(
                    "Browse Discover",
                    variant="accent",
                    on_click=lambda: self.controller.select_tab("discover"),
                )
                btn.set_halign(Gtk.Align.CENTER)
                status.set_child(btn)
            self.content_box.append(status)
            return

        if filtered_apps:
            sec = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=10)
            sec_title = Gtk.Label(label=f"Nix App Store ({len(filtered_apps)})")
            sec_title.set_xalign(0)
            sec_title.add_css_class("heading")
            sec.append(sec_title)

            grid = Gtk.FlowBox()
            grid.set_valign(Gtk.Align.START)
            grid.set_selection_mode(Gtk.SelectionMode.NONE)
            grid.set_homogeneous(True)
            grid.set_min_children_per_line(1)
            grid.set_max_children_per_line(2)
            grid.set_column_spacing(16)
            grid.set_row_spacing(12)

            for entry in filtered_apps:
                grid.append(self._build_manifest_card(entry))

            sec.append(grid)
            self.content_box.append(sec)

        for src in ext_sources:
            self._append_external_source_section(src, ext_results, q)

    def _build_manifest_card(self, entry: dict[str, Any]) -> Gtk.Widget:
        busy = self.controller.is_busy
        name = str(entry.get("name") or "App")
        kind = str(entry.get("kind") or "nixpkgs")
        entry_id = str(entry.get("id") or name)
        attr_key = str(entry.get("attr") or entry.get("outputAttr") or name)
        desktop_path = self.controller.bundle_path_for(attr_key, name)
        is_self = self.controller.is_self_entry(entry)
        upd_item = self.controller.update_item_for_entry(entry)
        gh_url = self.controller.github_url_for_entry(entry)

        card = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=12)
        card.add_css_class("nas-app-card")
        card.set_hexpand(True)

        icon = _make_app_icon_widget(
            self.controller.icon_cache,
            attr_key or entry_id,
            desktop_path,
            [],
            size=48,
        )
        card.append(icon)

        text_col = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=2)
        text_col.set_hexpand(True)
        text_col.set_valign(Gtk.Align.CENTER)

        title = Gtk.Label(label=name)
        title.set_xalign(0)
        title.set_ellipsize(Pango.EllipsizeMode.END)
        title.add_css_class("heading")
        text_col.append(title)

        sub_text = self._clean_source_subtitle(entry, is_self)
        if upd_item:
            cur = str(upd_item.get("currentVersion") or "")
            avail = str(upd_item.get("availableVersion") or "")
            sub_text = f"{cur} → {avail}" if cur else f"Update available ({avail})"
        sub = Gtk.Label(label=sub_text)
        sub.set_xalign(0)
        sub.set_ellipsize(Pango.EllipsizeMode.END)
        sub.add_css_class("caption")
        if upd_item:
            sub.add_css_class("accent")
        else:
            sub.add_css_class("dim-label")
        text_col.append(sub)
        card.append(text_col)

        actions = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=6)
        actions.set_valign(Gtk.Align.CENTER)

        # Single primary button matching Applite:
        # 1. Update when an update is available
        # 2. Check for Updates for Nix App Store itself (already open)
        # 3. Open for other GUI apps
        # 4. Direct trash icon for non-GUI CLI programs
        if upd_item is not None:
            def _do_update(e: dict[str, Any] = entry, u: dict[str, Any] = upd_item) -> None:
                if kind == "githubRelease" and entry_id:
                    self.controller.update_github_app(entry_id, name)
                elif u.get("flakeInputName"):
                    self.controller.update_input(str(u["flakeInputName"]))
                else:
                    self.controller.update_all()

            actions.append(
                _make_pill_button(
                    "Update",
                    variant="accent",
                    icon_name="software-update-available-symbolic",
                    enabled=not busy,
                    on_click=_do_update,
                )
            )
        elif is_self:
            actions.append(
                _make_pill_button(
                    "Check for Updates",
                    variant="neutral",
                    enabled=not busy,
                    on_click=lambda: self.controller.check_updates(),
                )
            )
        elif desktop_path:
            actions.append(
                _make_pill_button(
                    "Open",
                    variant="accent",
                    on_click=lambda p=desktop_path: self.controller.launch_desktop_app(p),
                )
            )
        else:
            actions.append(
                _make_icon_button(
                    "user-trash-symbolic",
                    f"Remove {name}",
                    enabled=not busy,
                    on_click=lambda e=entry: self.controller.confirm_remove_app(e),
                )
            )

        # Overflow `…` menu
        menu_items: list[tuple[str, str, Callable[[], None], bool]] = []
        if upd_item is not None and desktop_path and not is_self:
            menu_items.append(
                ("Open", "media-playback-start-symbolic", lambda p=desktop_path: self.controller.launch_desktop_app(p), False)
            )
        if gh_url:
            menu_items.append(
                ("View on GitHub", "web-browser-symbolic", lambda u=gh_url: self.controller.open_url(u), False)
            )
        if desktop_path:
            menu_items.append(
                ("Reveal App Location", "folder-open-symbolic", lambda p=desktop_path: self.controller.reveal_path(p), False)
            )
        menu_items.append(
            ("Remove", "user-trash-symbolic", lambda e=entry: self.controller.confirm_remove_app(e), True)
        )
        actions.append(_make_overflow_menu(menu_items, enabled=not busy))

        card.append(actions)
        return card

    def _append_external_source_section(
        self,
        src: dict[str, Any],
        ext_results: dict[str, dict[str, Any]],
        q: str,
    ) -> None:
        busy = self.controller.is_busy
        sid = str(src.get("id") or "")
        sname = str(src.get("name") or sid)
        src_path = str(src.get("sourcePath") or "")
        src_filename = Path(src_path).name if src_path else "Nix file"
        res = ext_results.get(sid)

        group = Adw.PreferencesGroup(title=f"{sname} (External)")
        hdr_actions = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=6)
        if src_path:
            hdr_actions.append(
                _make_pill_button(
                    "Edit Nix File",
                    variant="neutral",
                    icon_name="document-edit-symbolic",
                    compact=True,
                    on_click=lambda p=src_path: self.controller.open_path_in_editor(p),
                )
            )
        hdr_actions.append(
            _make_icon_button(
                "user-trash-symbolic",
                f"Stop tracking {sname}",
                enabled=not busy,
                on_click=lambda s=src: self.controller.confirm_remove_external_source(s),
            )
        )
        group.set_header_suffix(hdr_actions)

        if res and res.get("errorMessage"):
            err_row = Adw.ActionRow(title="Error", subtitle=str(res.get("errorMessage")))
            group.add(err_row)
        elif res:
            pkgs = [
                p
                for p in (res.get("packages") or [])
                if p.get("isInstalled") and (not q or q in str(p.get("pname", "")).lower() or q in sname.lower())
            ]
            for p in pkgs:
                pname = str(p.get("pname") or "")
                cur = str(p.get("currentVersion") or "")
                avail = str(p.get("availableVersion") or "")
                has_upd = bool(cur and avail and cur != avail)
                subtitle = f"{cur} → {avail}" if has_upd else cur

                row = Adw.ActionRow(title=pname, subtitle=subtitle)

                cli_icon = Gtk.Box()
                cli_icon.set_size_request(32, 32)
                cli_icon.set_valign(Gtk.Align.CENTER)
                cli_icon.add_css_class("nas-cli-icon-fallback")
                term = Gtk.Image.new_from_icon_name("utilities-terminal-symbolic")
                term.set_pixel_size(14)
                term.set_hexpand(True)
                term.set_vexpand(True)
                cli_icon.append(term)
                row.add_prefix(cli_icon)

                if has_upd:
                    row.add_suffix(
                        _make_pill_button(
                            "Update",
                            variant="accent",
                            compact=True,
                            enabled=not busy,
                            on_click=lambda s=sid, n=sname: self.controller.update_external_source(s, n),
                        )
                    )

                if src_path:
                    row.add_suffix(
                        _make_icon_button(
                            "user-trash-symbolic",
                            f"Open {src_filename} to remove {pname}",
                            on_click=lambda p_path=src_path: self.controller.open_path_in_editor(p_path),
                        )
                    )
                    ext_menu: list[tuple[str, str, Callable[[], None], bool]] = [
                        (f"Remove in {src_filename}...", "document-edit-symbolic", lambda p_path=src_path: self.controller.open_path_in_editor(p_path), False),
                        ("Reveal Nix File", "folder-open-symbolic", lambda p_path=src_path: self.controller.reveal_path(p_path), False),
                        ("Copy Package Name", "edit-copy-symbolic", lambda n=pname: self.controller.copy_to_clipboard(n), False),
                    ]
                    row.add_suffix(_make_overflow_menu(ext_menu))
                group.add(row)
        else:
            info_row = Adw.ActionRow(
                title=src_path or sname,
                subtitle="Run Check Now in Updates to inspect installed versions.",
            )
            group.add(info_row)
        self.content_box.append(group)

    def _render_evaluated(self, gui_only: bool) -> None:
        check_res = self.controller.check_result
        if not check_res:
            status = Adw.StatusPage()
            status.set_icon_name("view-refresh-symbolic")
            status.set_title("Evaluate your flake to inspect all packages")
            status.set_description("Run an update check to load packages evaluated from your flake.")
            btn = _make_pill_button(
                "Evaluate Flake Now",
                variant="accent",
                enabled=not self.controller.is_busy,
                on_click=lambda: self.controller.check_updates(),
            )
            btn.set_halign(Gtk.Align.CENTER)
            status.set_child(btn)
            self.content_box.append(status)
            return

        q = self.filter_text
        busy = self.controller.is_busy
        flake_file = str(Path(str(self.controller.config.get("flakePath") or "~/.config/nix-app-store")).expanduser() / "flake.nix")
        items = [
            it
            for it in (check_res.get("items") or [])
            if (not gui_only or it.get("isGuiApp") or it.get("appBundlePath"))
            and (not q or q in str(it.get("pname", "")).lower())
        ]
        group = Adw.PreferencesGroup(title=f"Packages ({len(items)})")
        for it in items:
            pname = str(it.get("pname") or "")
            ver = str(it.get("currentVersion") or "")
            avail = str(it.get("availableVersion") or "")
            src = str(it.get("source") or "")
            has_upd = bool(ver and avail and ver != avail)
            ver_text = f"{ver} → {avail}" if has_upd else ver
            subtitle = f"{ver_text} · {src}" if src else ver_text

            row = Adw.ActionRow(title=pname, subtitle=subtitle)
            bpath = str(it.get("appBundlePath") or "") or self.controller.bundle_path_for(pname, pname)
            manifest_entry = self.controller.manifest_entry_for_item(it)
            is_self = manifest_entry is not None and self.controller.is_self_entry(manifest_entry)

            if has_upd:
                inp = str(it.get("flakeInputName") or "")
                eid = str(it.get("manifestEntryID") or "")

                def _upd(s: str = src, e: str = eid, i: str = inp, n: str = pname) -> None:
                    if s == "github" and e:
                        self.controller.update_github_app(e, n)
                    elif i:
                        self.controller.update_input(i)
                    else:
                        self.controller.update_all()

                row.add_suffix(_make_pill_button("Update", variant="accent", compact=True, enabled=not busy, on_click=_upd))
            elif bpath and not is_self:
                row.add_suffix(
                    _make_pill_button(
                        "Open",
                        variant="accent",
                        compact=True,
                        on_click=lambda p=bpath: self.controller.launch_desktop_app(p),
                    )
                )
            elif manifest_entry is not None:
                row.add_suffix(
                    _make_icon_button(
                        "user-trash-symbolic",
                        f"Remove {pname}",
                        enabled=not busy,
                        on_click=lambda e=manifest_entry: self.controller.confirm_remove_app(e),
                    )
                )
            else:
                row.add_suffix(
                    _make_icon_button(
                        "user-trash-symbolic",
                        f"Open flake.nix to remove {pname}",
                        on_click=lambda fp=flake_file: self.controller.open_path_in_editor(fp),
                    )
                )

            menu_items: list[tuple[str, str, Callable[[], None], bool]] = [
                ("Copy Package Name", "edit-copy-symbolic", lambda n=pname: self.controller.copy_to_clipboard(n), False),
            ]
            if manifest_entry is not None:
                menu_items.append(
                    ("Remove", "user-trash-symbolic", lambda e=manifest_entry: self.controller.confirm_remove_app(e), True)
                )
            else:
                menu_items.append(
                    ("Open flake.nix...", "document-edit-symbolic", lambda fp=flake_file: self.controller.open_path_in_editor(fp), False)
                )
            row.add_suffix(_make_overflow_menu(menu_items, enabled=not busy))
            group.add(row)
        self.content_box.append(group)
