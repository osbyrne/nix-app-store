"""Updates view for Nix App Store GTK4."""

from __future__ import annotations

from datetime import datetime, timezone
from typing import Any

import gi

gi.require_version("Gtk", "4.0")
gi.require_version("Adw", "1")
from gi.repository import Adw, Gio, Gtk  # noqa: E402


def _short_flake_rev(fu: dict[str, Any], rev_key: str, hash_key: str) -> str:
    rev = str(fu.get(rev_key) or "")
    if rev:
        return rev[:7]
    nar = str(fu.get(hash_key) or "")
    if nar.startswith("sha256-"):
        nar = nar[7:]
    return nar[:8]


def _format_epoch(ts: Any) -> str:
    try:
        val = int(ts or 0)
    except (TypeError, ValueError):
        return ""
    if val <= 0:
        return ""
    return datetime.fromtimestamp(val, tz=timezone.utc).strftime("%Y-%m-%d")


def _flake_input_subtitle(fu: dict[str, Any]) -> str:
    parts: list[str] = []
    source = str(fu.get("sourceLabel") or "")
    if source:
        parts.append(source)
    kind = str(fu.get("changeKind") or "updated")
    old_r = _short_flake_rev(fu, "oldRev", "oldNarHash")
    new_r = _short_flake_rev(fu, "newRev", "newNarHash")
    if kind == "added":
        parts.append(f"added ({new_r})" if new_r else "added")
    elif kind == "removed":
        parts.append(f"removed ({old_r})" if old_r else "removed")
    elif old_r and new_r:
        parts.append(f"{old_r} -> {new_r}")
    elif new_r:
        parts.append(new_r)

    old_d = _format_epoch(fu.get("oldLastModified"))
    new_d = _format_epoch(fu.get("newLastModified"))
    if old_d and new_d and old_d != new_d:
        parts.append(f"{old_d} -> {new_d}")
    elif new_d:
        parts.append(new_d)
    elif old_d:
        parts.append(old_d)

    if not fu.get("isDirect", True):
        ip = str(fu.get("inputPath") or "")
        if "/" in ip:
            parent = ip.rsplit("/", 1)[0]
            parts.append(f"via {parent}")
    return " · ".join(parts)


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
        has_any_update = self.controller.has_any_update()
        self.update_all_btn.set_sensitive(not busy and has_any_update)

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

        flake_inputs = res.get("flakeInputUpdates") or []
        flake_lock_changed = bool(res.get("flakeLockChanged"))

        if not items and not ext_with_updates and not flake_inputs and not flake_lock_changed:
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

        if flake_inputs:
            group = Adw.PreferencesGroup(title=f"Flake Inputs ({len(flake_inputs)})")
            for fu in flake_inputs:
                name = str(fu.get("name") or "")
                display = str(fu.get("displayName") or name)
                title = f"{display} ({name})" if display and name and display != name else (display or name)
                subtitle = _flake_input_subtitle(fu)
                row = Adw.ActionRow(title=title, subtitle=subtitle)

                compare_url = str(fu.get("compareUrl") or "")
                if compare_url:
                    diff_btn = Gtk.Button(label="Diff")
                    diff_btn.add_css_class("nas-pill-neutral")
                    diff_btn.set_valign(Gtk.Align.CENTER)
                    diff_btn.connect(
                        "clicked",
                        lambda _b, u=compare_url: Gio.AppInfo.launch_default_for_uri(u, None),
                    )
                    row.add_suffix(diff_btn)

                if fu.get("isDirect", True) and str(fu.get("changeKind") or "updated") != "removed" and name:
                    btn = Gtk.Button(label="Update")
                    btn.add_css_class("nas-pill-accent")
                    btn.set_valign(Gtk.Align.CENTER)
                    btn.set_sensitive(not busy)
                    btn.connect("clicked", lambda _b, i=name: self.controller.update_input(i))
                    row.add_suffix(btn)

                group.add(row)
            self.content_box.append(group)
        elif flake_lock_changed:
            group = Adw.PreferencesGroup(title="System Flake Updates")
            row = Adw.ActionRow(
                title="Flake lockfile has newer revisions",
                subtitle="Run Check Now to inspect the exact flake inputs and commit revisions.",
            )
            group.add(row)
            self.content_box.append(group)
