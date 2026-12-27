"""Updates view for Nix App Store GTK4."""

from __future__ import annotations

from typing import Any

import gi

gi.require_version("Gtk", "4.0")
gi.require_version("Adw", "1")
from gi.repository import Adw, Gtk  # noqa: E402


class UpdatesPage(Gtk.ScrolledWindow):
    """Shows available updates across nixpkgs, flake inputs, GitHub Releases, and external sources."""

    def __init__(self, controller: Any) -> None:
        super().__init__()
        self.controller = controller
        self.set_vexpand(True)
        self.set_hexpand(True)
        self.set_policy(Gtk.PolicyType.NEVER, Gtk.PolicyType.AUTOMATIC)

        self.root = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=18)
        self.root.set_margin_top(12)
        self.root.set_margin_bottom(28)
        self.root.set_margin_start(24)
        self.root.set_margin_end(24)
        self.set_child(self.root)

        hdr = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=12)
        tbox = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=3)
        tbox.set_hexpand(True)
        title = Gtk.Label(label="Updates")
        title.set_xalign(0)
        title.add_css_class("title-1")
        self.subtitle = Gtk.Label(label="Check your flake inputs, GitHub Releases, and external sources.")
        self.subtitle.set_xalign(0)
        self.subtitle.add_css_class("dim-label")
        tbox.append(title)
        tbox.append(self.subtitle)
        hdr.append(tbox)

        btn_box = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=8)
        btn_box.set_valign(Gtk.Align.CENTER)
        self.check_btn = Gtk.Button(label="Check Now")
        self.check_btn.add_css_class("nas-pill-neutral")
        self.check_btn.connect("clicked", lambda _b: self.controller.check_updates())
        self.update_all_btn = Gtk.Button(label="Update All")
        self.update_all_btn.add_css_class("nas-pill-accent")
        self.update_all_btn.connect("clicked", lambda _b: self.controller.update_all())
        btn_box.append(self.check_btn)
        btn_box.append(self.update_all_btn)
        hdr.append(btn_box)
        self.root.append(hdr)

        self.content_box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=16)
        self.root.append(self.content_box)

    def _clear_content(self) -> None:
        child = self.content_box.get_first_child()
        while child is not None:
            nxt = child.get_next_sibling()
            self.content_box.remove(child)
            child = nxt

    def refresh(self) -> None:
        busy = self.controller.is_busy
        self.check_btn.set_sensitive(not busy)
        updates_count = self.controller.updates_count()
        self.update_all_btn.set_sensitive(not busy and updates_count > 0)

        self._clear_content()
        res = self.controller.check_result
        if not res:
            self.subtitle.set_label("Not checked yet in this session.")
            status = Adw.StatusPage()
            status.set_icon_name("software-update-available-symbolic")
            status.set_title("Check for updates")
            status.set_description(
                "Nix App Store evaluates your flake in an isolated temporary directory without modifying flake.lock."
            )
            btn = Gtk.Button(label="Check Now")
            btn.add_css_class("nas-pill-accent")
            btn.set_halign(Gtk.Align.CENTER)
            btn.set_sensitive(not busy)
            btn.connect("clicked", lambda _b: self.controller.check_updates())
            status.set_child(btn)
            self.content_box.append(status)
            return

        checked_at = str(res.get("checkedAt") or "")
        if checked_at:
            self.subtitle.set_label(f"Last checked: {checked_at}")

        items = [
            it
            for it in (res.get("items") or [])
            if it.get("currentVersion") and it.get("availableVersion") and it.get("currentVersion") != it.get("availableVersion")
        ]
        ext_results = res.get("externalSources") or []
        ext_with_updates = []
        for er in ext_results:
            pkgs = [
                p
                for p in (er.get("packages") or [])
                if p.get("isInstalled")
                and p.get("currentVersion")
                and p.get("availableVersion")
                and p.get("currentVersion") != p.get("availableVersion")
            ]
            if pkgs:
                ext_with_updates.append((er, pkgs))

        if not items and not ext_with_updates:
            status = Adw.StatusPage()
            status.set_icon_name("emblem-ok-symbolic")
            status.set_title("Everything is up to date")
            status.set_description("All tracked Nix packages, GitHub Releases, and external sources match their latest versions.")
            self.content_box.append(status)
            return

        if items:
            group = Adw.PreferencesGroup(title=f"Available Updates ({len(items)})")
            for it in items:
                pname = str(it.get("pname") or "")
                cur = str(it.get("currentVersion") or "")
                avail = str(it.get("availableVersion") or "")
                src = str(it.get("source") or "")
                inp = str(it.get("flakeInputName") or "")
                entry_id = str(it.get("manifestEntryID") or "")

                row = Adw.ActionRow(title=pname, subtitle=f"{cur} -> {avail}")
                if src == "github" and entry_id:
                    btn = Gtk.Button(label="Update")
                    btn.add_css_class("nas-pill-accent")
                    btn.set_valign(Gtk.Align.CENTER)
                    btn.set_sensitive(not busy)
                    btn.connect("clicked", lambda _b, eid=entry_id, n=pname: self.controller.update_github_app(eid, n))
                    row.add_suffix(btn)
                elif inp:
                    btn = Gtk.Button(label=f"Update {inp}")
                    btn.add_css_class("nas-pill-accent")
                    btn.set_valign(Gtk.Align.CENTER)
                    btn.set_sensitive(not busy)
                    btn.connect("clicked", lambda _b, i=inp: self.controller.update_input(i))
                    row.add_suffix(btn)
                group.add(row)
            self.content_box.append(group)

        for er, pkgs in ext_with_updates:
            sid = str(er.get("sourceID") or "")
            sname = str(er.get("sourceName") or sid)
            group = Adw.PreferencesGroup(title=f"{sname} (External)")
            upd_btn = Gtk.Button(label="Update Source")
            upd_btn.add_css_class("nas-pill-accent")
            upd_btn.add_css_class("nas-pill-compact")
            upd_btn.set_sensitive(not busy)
            upd_btn.connect("clicked", lambda _b, s=sid, n=sname: self.controller.update_external_source(s, n))
            group.set_header_suffix(upd_btn)
            for p in pkgs:
                row = Adw.ActionRow(
                    title=str(p.get("pname") or ""),
                    subtitle=f"{p.get('currentVersion', '')} -> {p.get('availableVersion', '')}",
                )
                group.add(row)
            self.content_box.append(group)
