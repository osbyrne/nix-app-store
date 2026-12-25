"""Native Adwaita modal dialogs for installs, external sources, and confirmations."""

from __future__ import annotations

from typing import Any, Callable, Optional

import gi

gi.require_version("Gtk", "4.0")
gi.require_version("Adw", "1")
from gi.repository import Adw, Gtk  # noqa: E402


def present_confirm_dialog(
    parent: Gtk.Window,
    heading: str,
    body: str,
    confirm_label: str,
    destructive: bool,
    on_confirm: Callable[[], None],
) -> None:
    """Show a native confirmation alert dialog."""
    if hasattr(Adw, "AlertDialog"):
        dlg = Adw.AlertDialog.new(heading, body)
        dlg.add_response("cancel", "Cancel")
        dlg.add_response("confirm", confirm_label)
        dlg.set_default_response("cancel" if destructive else "confirm")
        dlg.set_close_response("cancel")
        dlg.set_response_appearance(
            "confirm",
            Adw.ResponseAppearance.DESTRUCTIVE
            if destructive
            else Adw.ResponseAppearance.SUGGESTED,
        )

        def _on_response(_d: Any, response: str) -> None:
            if response == "confirm":
                on_confirm()

        dlg.connect("response", _on_response)
        dlg.present(parent)
        return

    dlg = Adw.MessageDialog.new(parent, heading, body)
    dlg.add_response("cancel", "Cancel")
    dlg.add_response("confirm", confirm_label)
    dlg.set_response_appearance(
        "confirm",
        Adw.ResponseAppearance.DESTRUCTIVE
        if destructive
        else Adw.ResponseAppearance.SUGGESTED,
    )

    def _on_msg_response(_d: Any, response: str) -> None:
        if response == "confirm":
            on_confirm()

    dlg.connect("response", _on_msg_response)
    dlg.present()


def present_install_confirmation(
    parent: Gtk.Window,
    request: dict[str, Any],
    on_confirm: Callable[[dict[str, Any]], None],
) -> None:
    """Confirm declarative installation before running Nix."""
    name = str(request.get("displayName") or "App")
    target = str(request.get("targetSummary") or "")
    kind = str(request.get("kind") or "nixpkgs")
    desc = str(request.get("description") or "")

    lines = [f"Source: {target}"]
    if desc:
        lines.append(desc)
    if kind == "githubRelease":
        lines.append(
            "Nix App Store will verify the published SHA-256 checksum from GitHub Releases "
            "before building the declarative package."
        )
    elif kind == "flake":
        lines.append(
            "Third-party flake: prefers prebuilt default-bin when published; "
            "adds the flake input to apps.json and flake.nix."
        )
    else:
        lines.append("Adds this nixpkgs package declaratively to apps.json and updates your profile.")

    present_confirm_dialog(
        parent=parent,
        heading=f"Install {name}?",
        body="\n\n".join(lines),
        confirm_label="Install",
        destructive=False,
        on_confirm=lambda: on_confirm(request),
    )


def present_custom_install_dialog(
    parent: Gtk.Window,
    on_submit: Callable[[dict[str, Any]], None],
) -> None:
    """Dialog to install from GitHub Releases or a custom Nix flake."""
    win = Adw.Window(transient_for=parent, modal=True, title="Install from GitHub / Flake")
    win.set_default_size(480, -1)

    toolbar = Adw.ToolbarView()
    header = Adw.HeaderBar()
    header.set_show_end_title_buttons(False)
    header.set_show_start_title_buttons(False)

    cancel_btn = Gtk.Button(label="Cancel")
    cancel_btn.connect("clicked", lambda _b: win.close())
    header.pack_start(cancel_btn)

    install_btn = Gtk.Button(label="Continue")
    install_btn.add_css_class("suggested-action")
    header.pack_end(install_btn)
    toolbar.add_top_bar(header)

    box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=14)
    box.set_margin_top(16)
    box.set_margin_bottom(20)
    box.set_margin_start(18)
    box.set_margin_end(18)

    mode_row = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=8)
    mode_row.add_css_class("linked")
    mode_row.set_halign(Gtk.Align.CENTER)
    gh_btn = Gtk.ToggleButton(label="GitHub Release")
    gh_btn.set_active(True)
    flake_btn = Gtk.ToggleButton(label="Nix Flake")
    flake_btn.set_group(gh_btn)
    mode_row.append(gh_btn)
    mode_row.append(flake_btn)
    box.append(mode_row)

    group = Adw.PreferencesGroup()

    source_row = Adw.EntryRow(title="GitHub repo (owner/repo or URL)")
    name_row = Adw.EntryRow(title="Display Name (optional)")
    output_row = Adw.EntryRow(title="Flake Output Attribute")
    output_row.set_text("default")
    output_row.set_visible(False)

    group.add(source_row)
    group.add(name_row)
    group.add(output_row)
    box.append(group)

    hint = Gtk.Label(
        label="Fetches the latest Linux release (.AppImage, .tar.gz, .tar.xz, or .zip) "
        "and verifies its published SHA-256 checksum."
    )
    hint.set_wrap(True)
    hint.set_xalign(0)
    hint.add_css_class("dim-label")
    hint.add_css_class("caption")
    box.append(hint)

    def _on_mode_change(_btn: Gtk.ToggleButton) -> None:
        is_gh = gh_btn.get_active()
        output_row.set_visible(not is_gh)
        if is_gh:
            source_row.set_title("GitHub repo (owner/repo or URL)")
            hint.set_label(
                "Fetches the latest Linux release (.AppImage, .tar.gz, .tar.xz, or .zip) "
                "and verifies its published SHA-256 checksum."
            )
        else:
            source_row.set_title("Flake URL (e.g. github:owner/repo)")
            hint.set_label(
                "Prefers packages.<system>.default-bin when output is default, "
                "falling back to default."
            )

    gh_btn.connect("toggled", _on_mode_change)

    def _do_submit(_w: Any) -> None:
        raw = source_row.get_text().strip()
        if not raw:
            return
        display_name = name_row.get_text().strip()
        if gh_btn.get_active():
            repo = raw.replace("https://github.com/", "").replace("http://github.com/", "").strip("/")
            inferred = repo.split("/")[-1] if "/" in repo else repo
            req = {
                "displayName": display_name or inferred or "GitHub App",
                "kind": "githubRelease",
                "githubRepo": raw,
                "targetSummary": f"github:{repo} (Latest Release)",
            }
        else:
            flake_url = raw
            out_attr = output_row.get_text().strip() or "default"
            if "#" in raw:
                parts = raw.split("#", 1)
                flake_url = parts[0].strip()
                if parts[1].strip():
                    out_attr = parts[1].strip()
            inferred = (
                out_attr
                if out_attr != "default"
                else flake_url.rstrip("/").split("/")[-1].split(":")[-1]
            )
            req = {
                "displayName": display_name or inferred or "Flake App",
                "kind": "flake",
                "flakeUrl": flake_url,
                "outputAttr": out_attr,
                "targetSummary": f"{flake_url}#{out_attr}",
                "isThirdParty": True,
            }
        win.close()
        on_submit(req)

    install_btn.connect("clicked", _do_submit)
    source_row.connect("entry-activated", _do_submit)
    name_row.connect("entry-activated", _do_submit)

    toolbar.set_content(box)
    win.set_content(toolbar)
    win.present()


def present_external_source_dialog(
    parent: Gtk.Window,
    on_submit: Callable[[dict[str, Any]], None],
) -> None:
    """Dialog to register an externally managed flake or nix-build profile."""
    win = Adw.Window(transient_for=parent, modal=True, title="Add External Source")
    win.set_default_size(500, -1)

    toolbar = Adw.ToolbarView()
    header = Adw.HeaderBar()
    header.set_show_end_title_buttons(False)
    header.set_show_start_title_buttons(False)

    cancel_btn = Gtk.Button(label="Cancel")
    cancel_btn.connect("clicked", lambda _b: win.close())
    header.pack_start(cancel_btn)

    add_btn = Gtk.Button(label="Add Source")
    add_btn.add_css_class("suggested-action")
    header.pack_end(add_btn)
    toolbar.add_top_bar(header)

    box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=14)
    box.set_margin_top(16)
    box.set_margin_bottom(20)
    box.set_margin_start(18)
    box.set_margin_end(18)

    mode_row = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=8)
    mode_row.add_css_class("linked")
    mode_row.set_halign(Gtk.Align.CENTER)
    nix_build_btn = Gtk.ToggleButton(label="Nix Build Profile")
    nix_build_btn.set_active(True)
    flake_btn = Gtk.ToggleButton(label="Flake Output")
    flake_btn.set_group(nix_build_btn)
    mode_row.append(nix_build_btn)
    mode_row.append(flake_btn)
    box.append(mode_row)

    group = Adw.PreferencesGroup()
    name_row = Adw.EntryRow(title="Name")
    path_row = Adw.EntryRow(title="Source Path (default.nix or flake dir)")
    attr_row = Adw.EntryRow(title="Package Attr (e.g. paths)")
    profile_row = Adw.EntryRow(title="Active Profile / Out-Link (optional)")
    cmd_row = Adw.EntryRow(title="Update Command (optional)")
    for row in (name_row, path_row, attr_row, profile_row, cmd_row):
        group.add(row)
    box.append(group)

    def _on_toggle(_b: Gtk.ToggleButton) -> None:
        if nix_build_btn.get_active():
            attr_row.set_title("Package Attr (e.g. paths)")
        else:
            attr_row.set_title("Flake Output Attr (default)")

    nix_build_btn.connect("toggled", _on_toggle)

    def _do_add(_w: Any) -> None:
        name = name_row.get_text().strip()
        src_path = path_row.get_text().strip()
        if not name or not src_path:
            return
        is_flake = flake_btn.get_active()
        attr_val = attr_row.get_text().strip()
        payload: dict[str, Any] = {
            "name": name,
            "kind": "flake" if is_flake else "nixBuild",
            "sourcePath": src_path,
            "profilePath": profile_row.get_text().strip(),
            "updateCommand": cmd_row.get_text().strip(),
        }
        if is_flake:
            payload["outputAttr"] = attr_val or "default"
        else:
            payload["packageAttr"] = attr_val
        win.close()
        on_submit(payload)

    add_btn.connect("clicked", _do_add)
    toolbar.set_content(box)
    win.set_content(toolbar)
    win.present()
