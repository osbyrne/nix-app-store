"""Setup & System view for Nix App Store GTK4 (includes Status + Developer Options)."""

from __future__ import annotations

from typing import Any

import gi

gi.require_version("Gtk", "4.0")
gi.require_version("Adw", "1")
from gi.repository import Adw, Gtk  # noqa: E402


class SetupPage(Gtk.ScrolledWindow):
    """Environment checklist, configuration, external sources, link builder, and Developer Options."""

    def __init__(self, controller: Any) -> None:
        super().__init__()
        self.controller = controller
        self.set_vexpand(True)
        self.set_hexpand(True)
        self.set_policy(Gtk.PolicyType.NEVER, Gtk.PolicyType.AUTOMATIC)

        clamp = Adw.Clamp()
        clamp.set_maximum_size(820)
        clamp.set_tightening_threshold(620)
        self.set_child(clamp)

        self.root = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=20)
        self.root.set_margin_top(12)
        self.root.set_margin_bottom(28)
        self.root.set_margin_start(24)
        self.root.set_margin_end(24)
        clamp.set_child(self.root)

        # Header
        hdr = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=12)
        tbox = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=3)
        tbox.set_hexpand(True)
        title = Gtk.Label(label="Setup & System")
        title.set_xalign(0)
        title.add_css_class("title-1")
        sub = Gtk.Label(label="Nix environment, store flake configuration, external sources, and logs.")
        sub.set_xalign(0)
        sub.add_css_class("dim-label")
        tbox.append(title)
        tbox.append(sub)
        hdr.append(tbox)

        self.recheck_btn = Gtk.Button(label="Re-check")
        self.recheck_btn.add_css_class("nas-pill-neutral")
        self.recheck_btn.set_valign(Gtk.Align.CENTER)
        self.recheck_btn.connect("clicked", lambda _b: self.controller.refresh_local_state())
        hdr.append(self.recheck_btn)
        self.root.append(hdr)

        # 1. Status group
        self.status_group = Adw.PreferencesGroup(title="Status")
        self.status_row = Adw.ActionRow(title="Ready", subtitle="")
        self.status_spinner = Gtk.Spinner()
        self.status_spinner.set_visible(False)
        self.status_row.add_prefix(self.status_spinner)
        self.status_group.add(self.status_row)
        self.root.append(self.status_group)

        # 2. Environment checklist
        self.env_group = Adw.PreferencesGroup(title="Linux Nix Environment")

        self.nix_row = Adw.ActionRow(title="Nix", subtitle="Checking...")
        self.install_nix_btn = Gtk.Button(label="Install Determinate Nix")
        self.install_nix_btn.add_css_class("nas-pill-accent")
        self.install_nix_btn.set_valign(Gtk.Align.CENTER)
        self.install_nix_btn.connect("clicked", lambda _b: self.controller.install_determinate_nix())
        self.nix_row.add_suffix(self.install_nix_btn)
        self.env_group.add(self.nix_row)

        self.flake_row = Adw.ActionRow(title="Managed Store Flake", subtitle="Checking...")
        self.init_flake_btn = Gtk.Button(label="Initialize Flake")
        self.init_flake_btn.add_css_class("nas-pill-accent")
        self.init_flake_btn.set_valign(Gtk.Align.CENTER)
        self.init_flake_btn.connect("clicked", lambda _b: self.controller.init_flake())
        self.flake_row.add_suffix(self.init_flake_btn)
        self.env_group.add(self.flake_row)

        self.timer_row = Adw.SwitchRow(
            title="Background Update Checks (systemd Timer)",
            subtitle="Periodically checks your flake and sends desktop notifications.",
        )
        self._suppress_timer_signal = False
        self.timer_row.connect("notify::active", self._on_timer_toggled)
        self.env_group.add(self.timer_row)

        self.root.append(self.env_group)

        # 3. Store configuration
        self.config_group = Adw.PreferencesGroup(title="Store Configuration")
        self.flake_path_row = Adw.EntryRow(title="Flake Directory")
        self.host_name_row = Adw.EntryRow(title="Host Name")
        self.nix_bin_row = Adw.EntryRow(title="Nix Binary Path")
        self.unfree_row = Adw.SwitchRow(
            title="Allow Unfree Packages",
            subtitle="Sets nixpkgs.config.allowUnfree = true in the managed flake.",
        )
        save_btn = Gtk.Button(label="Save Configuration")
        save_btn.add_css_class("nas-pill-accent")
        save_btn.add_css_class("nas-pill-compact")
        save_btn.connect("clicked", lambda _b: self._save_config())
        self.config_group.set_header_suffix(save_btn)
        for row in (self.flake_path_row, self.host_name_row, self.nix_bin_row, self.unfree_row):
            self.config_group.add(row)
        self.root.append(self.config_group)

        # 4. External sources
        self.ext_group = Adw.PreferencesGroup(
            title="External Nix Sources",
            description="Track flakes or standalone nix-build profiles outside apps.json.",
        )
        add_ext_btn = Gtk.Button(label="Add External Source")
        add_ext_btn.add_css_class("nas-pill-neutral")
        add_ext_btn.add_css_class("nas-pill-compact")
        add_ext_btn.connect("clicked", lambda _b: self.controller.open_external_source_dialog())
        self.ext_group.set_header_suffix(add_ext_btn)
        self._ext_rows: list[Gtk.Widget] = []
        self.root.append(self.ext_group)

        # 5. Link builder
        self.link_group = Adw.PreferencesGroup(
            title="nix-app-store:// Link Builder",
            description="Generate install links for GitHub Releases, flakes, or nixpkgs.",
        )
        self.link_kind_dropdown = Gtk.DropDown.new_from_strings(["GitHub Release", "Nix Flake", "nixpkgs"])
        kind_row = Adw.ActionRow(title="Source Kind")
        self.link_kind_dropdown.set_valign(Gtk.Align.CENTER)
        kind_row.add_suffix(self.link_kind_dropdown)
        self.link_target_row = Adw.EntryRow(title="Target (owner/repo, github:owner/repo, or attr)")
        self.link_name_row = Adw.EntryRow(title="Display Name")
        self.link_output_row = Adw.ActionRow(title="Generated URL", subtitle="Click Build Link below.")
        copy_link_btn = Gtk.Button(label="Copy")
        copy_link_btn.add_css_class("nas-pill-neutral")
        copy_link_btn.add_css_class("nas-pill-compact")
        copy_link_btn.set_valign(Gtk.Align.CENTER)
        copy_link_btn.connect("clicked", lambda _b: self.controller.copy_to_clipboard(self._built_url))
        self.link_output_row.add_suffix(copy_link_btn)
        self._built_url = ""

        build_link_btn = Gtk.Button(label="Build Link")
        build_link_btn.add_css_class("nas-pill-accent")
        build_link_btn.add_css_class("nas-pill-compact")
        build_link_btn.connect("clicked", lambda _b: self._build_link())
        self.link_group.set_header_suffix(build_link_btn)
        for row in (kind_row, self.link_target_row, self.link_name_row, self.link_output_row):
            self.link_group.add(row)
        self.root.append(self.link_group)

        # 6. Developer Options (Logs)
        self.dev_group = Adw.PreferencesGroup(title="Developer Options")
        dev_actions = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=8)
        self.copy_logs_btn = Gtk.Button(label="Copy Logs")
        self.copy_logs_btn.add_css_class("nas-pill-neutral")
        self.copy_logs_btn.add_css_class("nas-pill-compact")
        self.copy_logs_btn.connect("clicked", lambda _b: self.controller.copy_logs())
        self.clear_logs_btn = Gtk.Button(label="Clear")
        self.clear_logs_btn.add_css_class("nas-pill-neutral")
        self.clear_logs_btn.add_css_class("nas-pill-compact")
        self.clear_logs_btn.connect("clicked", lambda _b: self.controller.clear_logs())
        dev_actions.append(self.copy_logs_btn)
        dev_actions.append(self.clear_logs_btn)
        self.dev_group.set_header_suffix(dev_actions)

        self.logs_expander = Adw.ExpanderRow(
            title="Diagnostics &amp; Command Logs",
            subtitle="0 lines captured in this session",
        )
        log_scroll = Gtk.ScrolledWindow()
        log_scroll.set_min_content_height(180)
        log_scroll.set_max_content_height(280)
        self.log_view = Gtk.TextView()
        self.log_view.set_editable(False)
        self.log_view.set_monospace(True)
        self.log_view.set_wrap_mode(Gtk.WrapMode.WORD_CHAR)
        self.log_view.add_css_class("nas-log-view")
        log_scroll.set_child(self.log_view)
        self.logs_expander.add_row(log_scroll)
        self.dev_group.add(self.logs_expander)
        self.root.append(self.dev_group)

    def _on_timer_toggled(self, row: Adw.SwitchRow, _pspec: Any) -> None:
        if self._suppress_timer_signal:
            return
        self.controller.toggle_launch_agent(row.get_active())

    def _save_config(self) -> None:
        cfg = dict(self.controller.config)
        cfg["flakePath"] = self.flake_path_row.get_text().strip() or cfg.get("flakePath", "~/.config/nix-app-store")
        cfg["hostName"] = self.host_name_row.get_text().strip() or cfg.get("hostName", "linux")
        cfg["nixBin"] = self.nix_bin_row.get_text().strip() or cfg.get("nixBin", "/nix/var/nix/profiles/default/bin/nix")
        cfg["allowUnfree"] = self.unfree_row.get_active()
        self.controller.save_config(cfg)

    def _build_link(self) -> None:
        idx = self.link_kind_dropdown.get_selected()
        kind = ["githubRelease", "flake", "nixpkgs"][idx] if 0 <= idx < 3 else "githubRelease"
        target = self.link_target_row.get_text().strip()
        name = self.link_name_row.get_text().strip()
        if not target:
            return

        def _on_built(url: str) -> None:
            self._built_url = url
            self.link_output_row.set_subtitle(url)

        self.controller.build_link(kind, target, name, _on_built)

    def refresh(self) -> None:
        busy = self.controller.is_busy
        self.recheck_btn.set_sensitive(not busy)

        # Status
        phase_kind, phase_text = self.controller.phase
        if phase_kind == "busy":
            self.status_row.set_title(phase_text)
            self.status_row.set_subtitle("Operation in progress")
            self.status_spinner.set_visible(True)
            self.status_spinner.start()
        else:
            self.status_spinner.stop()
            self.status_spinner.set_visible(False)
            if phase_kind == "ok":
                self.status_row.set_title("Completed")
                self.status_row.set_subtitle(phase_text)
            elif phase_kind == "err":
                self.status_row.set_title("Last operation failed")
                self.status_row.set_subtitle(phase_text)
            else:
                fp = self.controller.config.get("flakePath", "~/.config/nix-app-store")
                arch = self.controller.env_status.get("architecture", "linux")
                self.status_row.set_title("Ready" if self.controller.env_is_ready() else "Setup required")
                self.status_row.set_subtitle(f"{fp} ({arch})")

        # Environment
        env = self.controller.env_status
        nix_ok = bool(env.get("nixInstalled"))
        nix_ver = str(env.get("nixVersion") or "")
        self.nix_row.set_subtitle(
            nix_ver if nix_ok else "Not installed. Install Determinate Nix to get started."
        )
        self.install_nix_btn.set_visible(not nix_ok)
        self.install_nix_btn.set_sensitive(not busy)

        flake_ok = bool(env.get("flakeExists"))
        is_managed = bool(env.get("isManagedStoreFlake"))
        self.flake_row.set_subtitle(
            "Managed Nix App Store flake active"
            if (flake_ok and is_managed)
            else ("Custom flake detected" if flake_ok else "No flake.nix found at configured path.")
        )
        self.init_flake_btn.set_visible(not flake_ok)
        self.init_flake_btn.set_sensitive(not busy and nix_ok)

        self._suppress_timer_signal = True
        self.timer_row.set_active(bool(env.get("launchAgentInstalled")))
        self.timer_row.set_sensitive(not busy)
        self._suppress_timer_signal = False

        # Config fields (sync only if not actively focused)
        cfg = self.controller.config
        if not self.flake_path_row.has_focus():
            self.flake_path_row.set_text(str(cfg.get("flakePath") or ""))
        if not self.host_name_row.has_focus():
            self.host_name_row.set_text(str(cfg.get("hostName") or ""))
        if not self.nix_bin_row.has_focus():
            self.nix_bin_row.set_text(str(cfg.get("nixBin") or ""))
        self.unfree_row.set_active(bool(cfg.get("allowUnfree", True)))

        # External sources
        for old in self._ext_rows:
            self.ext_group.remove(old)
        self._ext_rows.clear()
        sources = self.controller.external_sources
        if not sources:
            empty = Adw.ActionRow(
                title="No external sources tracked",
                subtitle="Add a local flake or standalone nix-build profile above.",
            )
            self.ext_group.add(empty)
            self._ext_rows.append(empty)
        else:
            for src in sources:
                name = str(src.get("name") or src.get("id") or "Source")
                path = str(src.get("sourcePath") or "")
                row = Adw.ActionRow(title=name, subtitle=path)
                rm = Gtk.Button()
                rm.set_icon_name("user-trash-symbolic")
                rm.set_tooltip_text(f"Stop tracking {name}")
                rm.add_css_class("nas-icon-btn")
                rm.set_valign(Gtk.Align.CENTER)
                rm.set_sensitive(not busy)
                rm.connect("clicked", lambda _b, s=src: self.controller.confirm_remove_external_source(s))
                row.add_suffix(rm)
                self.ext_group.add(row)
                self._ext_rows.append(row)

        # Logs
        logs = self.controller.logs
        self.logs_expander.set_subtitle(f"{len(logs)} line(s) captured in this session")
        self.copy_logs_btn.set_sensitive(bool(logs))
        self.clear_logs_btn.set_sensitive(bool(logs))
        buf = self.log_view.get_buffer()
        buf.set_text("\n".join(logs) if logs else "No logs recorded yet.")
