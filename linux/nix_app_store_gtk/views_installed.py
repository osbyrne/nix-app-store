"""Installed apps view for Nix App Store GTK4."""

from __future__ import annotations

from typing import Any

import gi

gi.require_version("Gtk", "4.0")
gi.require_version("Adw", "1")
from gi.repository import Adw, Gtk  # noqa: E402


class InstalledPage(Gtk.ScrolledWindow):
    """Manage, launch, or remove declaratively installed Nix apps."""

    def __init__(self, controller: Any) -> None:
        super().__init__()
        self.controller = controller
        self.filter_mode = "store"  # store | all | gui
        self.filter_text = ""

        self.set_vexpand(True)
        self.set_hexpand(True)
        self.set_policy(Gtk.PolicyType.NEVER, Gtk.PolicyType.AUTOMATIC)

        self.root = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=16)
        self.root.set_margin_top(22)
        self.root.set_margin_bottom(24)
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

        self.refresh_btn = Gtk.Button(label="Refresh")
        self.refresh_btn.set_valign(Gtk.Align.CENTER)
        self.refresh_btn.connect("clicked", lambda _b: self.controller.refresh_local_state())
        hdr.append(self.refresh_btn)
        self.root.append(hdr)

        # Controls row
        ctrl = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=12)
        seg = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=0)
        seg.add_css_class("linked")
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
            seg.append(b)
        ctrl.append(seg)

        spacer = Gtk.Box()
        spacer.set_hexpand(True)
        ctrl.append(spacer)

        self.filter_entry = Gtk.SearchEntry()
        self.filter_entry.set_placeholder_text("Filter installed...")
        self.filter_entry.set_width_chars(22)
        self.filter_entry.connect("search-changed", self._on_filter_changed)
        ctrl.append(self.filter_entry)
        self.root.append(ctrl)

        self.content_box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=16)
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
                btn = Gtk.Button(label="Browse Discover")
                btn.add_css_class("suggested-action")
                btn.add_css_class("pill")
                btn.set_halign(Gtk.Align.CENTER)
                btn.connect("clicked", lambda _b: self.controller.select_tab("discover"))
                status.set_child(btn)
            self.content_box.append(status)
            return

        if filtered_apps:
            group = Adw.PreferencesGroup(title=f"Nix App Store ({len(filtered_apps)})")
            for entry in filtered_apps:
                name = str(entry.get("name") or "App")
                kind = str(entry.get("kind") or "nixpkgs")
                if kind == "githubRelease":
                    repo = entry.get("githubRepo") or name
                    ver = entry.get("releaseVersion") or ""
                    subtitle = f"github:{repo}@{ver}" if ver else f"github:{repo}"
                elif kind == "flake":
                    out = entry.get("outputAttr") or "default"
                    subtitle = f"{entry.get('flakeUrl', 'flake')}#{out}"
                else:
                    subtitle = f"nixpkgs#{entry.get('attr') or name}"

                row = Adw.ActionRow(title=name, subtitle=subtitle)
                attr_key = str(entry.get("attr") or entry.get("outputAttr") or name)
                desktop_path = self.controller.bundle_path_for(attr_key, name)

                if desktop_path:
                    open_btn = Gtk.Button(label="Open")
                    open_btn.set_valign(Gtk.Align.CENTER)
                    open_btn.connect("clicked", lambda _b, p=desktop_path: self.controller.launch_desktop_app(p))
                    row.add_suffix(open_btn)

                rm_btn = Gtk.Button(label="Remove")
                rm_btn.add_css_class("destructive-action")
                rm_btn.set_valign(Gtk.Align.CENTER)
                rm_btn.set_sensitive(not self.controller.is_busy)
                rm_btn.connect("clicked", lambda _b, e=entry: self.controller.confirm_remove_app(e))
                row.add_suffix(rm_btn)
                group.add(row)
            self.content_box.append(group)

        for src in ext_sources:
            sid = str(src.get("id") or "")
            sname = str(src.get("name") or sid)
            res = ext_results.get(sid)
            group = Adw.PreferencesGroup(title=f"{sname} (External)")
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
                    row = Adw.ActionRow(title=pname, subtitle=cur)
                    group.add(row)
            else:
                info_row = Adw.ActionRow(
                    title=str(src.get("sourcePath") or ""),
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
            btn = Gtk.Button(label="Evaluate Flake Now")
            btn.add_css_class("suggested-action")
            btn.add_css_class("pill")
            btn.set_halign(Gtk.Align.CENTER)
            btn.set_sensitive(not self.controller.is_busy)
            btn.connect("clicked", lambda _b: self.controller.check_updates())
            status.set_child(btn)
            self.content_box.append(status)
            return

        q = self.filter_text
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
            src = str(it.get("source") or "")
            row = Adw.ActionRow(title=pname, subtitle=f"{ver}  ({src})" if src else ver)
            bpath = str(it.get("appBundlePath") or "") or self.controller.bundle_path_for(pname, pname)
            if bpath:
                open_btn = Gtk.Button(label="Open")
                open_btn.set_valign(Gtk.Align.CENTER)
                open_btn.connect("clicked", lambda _b, p=bpath: self.controller.launch_desktop_app(p))
                row.add_suffix(open_btn)
            group.add(row)
        self.content_box.append(group)
