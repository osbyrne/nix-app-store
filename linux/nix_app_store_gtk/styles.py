"""Minimal Adwaita-adaptive CSS for Nix App Store GTK4."""

APP_CSS = """
.nas-install-btn {
    background-color: alpha(@accent_bg_color, 0.16);
    color: @accent_color;
    border-radius: 9999px;
    padding: 6px 14px;
    font-weight: 600;
    border: none;
    box-shadow: none;
    min-height: 28px;
}

.nas-install-btn:hover {
    background-color: alpha(@accent_bg_color, 0.24);
}

.nas-install-btn:active {
    background-color: alpha(@accent_bg_color, 0.30);
}

.nas-install-btn:disabled {
    background-color: alpha(@window_fg_color, 0.08);
    color: alpha(@window_fg_color, 0.45);
}

.nas-installed-pill {
    background-color: alpha(@success_color, 0.16);
    color: @success_color;
    border-radius: 9999px;
    padding: 6px 12px;
    font-weight: 600;
}

.nas-app-row {
    background: transparent;
    border: none;
    box-shadow: none;
    padding: 6px 2px;
}

.nas-app-icon-fallback {
    background-color: alpha(@accent_bg_color, 0.14);
    color: @accent_color;
    border-radius: 12px;
}

.nas-sidebar-badge {
    background-color: @accent_bg_color;
    color: @accent_fg_color;
    border-radius: 9999px;
    padding: 1px 7px;
    font-size: 11px;
    font-weight: 700;
}

.nas-banner {
    background-color: alpha(@card_bg_color, 0.9);
    border-bottom: 1px solid @borders;
    padding: 8px 18px;
}

.nas-warning-card {
    background-color: alpha(@warning_color, 0.12);
    border: 1px solid alpha(@warning_color, 0.35);
    border-radius: 10px;
    padding: 12px 14px;
}

.nas-log-view {
    font-family: monospace;
    font-size: 11.5px;
}

.nas-dot-ok {
    color: @success_color;
}

.nas-dot-warn {
    color: @warning_color;
}

.nas-dot-err {
    color: @error_color;
}
"""
