"""Adwaita-adaptive CSS for Nix App Store GTK4 (Applite-inspired unified design system)."""

APP_CSS = """
/* Congruent tinted capsule buttons */
.nas-install-btn,
.nas-pill-accent {
    background-color: alpha(@accent_bg_color, 0.17);
    color: @accent_color;
    border-radius: 9999px;
    padding: 6px 15px;
    font-size: 13px;
    font-weight: 600;
    border: none;
    box-shadow: none;
    min-height: 28px;
}

.nas-install-btn:hover,
.nas-pill-accent:hover {
    background-color: alpha(@accent_bg_color, 0.25);
}

.nas-install-btn:active,
.nas-pill-accent:active {
    background-color: alpha(@accent_bg_color, 0.32);
}

.nas-install-btn:disabled,
.nas-pill-accent:disabled {
    background-color: alpha(@window_fg_color, 0.08);
    color: alpha(@window_fg_color, 0.42);
}

.nas-pill-neutral {
    background-color: alpha(@window_fg_color, 0.08);
    color: alpha(@window_fg_color, 0.88);
    border-radius: 9999px;
    padding: 6px 15px;
    font-size: 13px;
    font-weight: 600;
    border: none;
    box-shadow: none;
    min-height: 28px;
}

.nas-pill-neutral:hover {
    background-color: alpha(@window_fg_color, 0.13);
}

.nas-pill-neutral:active {
    background-color: alpha(@window_fg_color, 0.18);
}

.nas-pill-neutral:disabled {
    background-color: alpha(@window_fg_color, 0.05);
    color: alpha(@window_fg_color, 0.40);
}

.nas-pill-destructive {
    background-color: alpha(@error_color, 0.17);
    color: @error_color;
    border-radius: 9999px;
    padding: 6px 15px;
    font-size: 13px;
    font-weight: 600;
    border: none;
    box-shadow: none;
    min-height: 28px;
}

.nas-pill-destructive:hover {
    background-color: alpha(@error_color, 0.25);
}

.nas-pill-compact {
    padding: 4px 12px;
    font-size: 12px;
    min-height: 24px;
}

/* Circular subtle icon buttons (overflow `…` and inline trash) */
.nas-icon-btn,
menubutton.nas-icon-btn > button {
    background: transparent;
    border: none;
    box-shadow: none;
    border-radius: 9999px;
    min-width: 28px;
    min-height: 28px;
    padding: 0;
    color: alpha(@window_fg_color, 0.65);
}

.nas-icon-btn:hover,
menubutton.nas-icon-btn > button:hover {
    background-color: alpha(@window_fg_color, 0.09);
    color: @window_fg_color;
}

.nas-icon-btn:active,
menubutton.nas-icon-btn > button:active {
    background-color: alpha(@window_fg_color, 0.15);
}

/* Substantial capsule segmented control */
.nas-segmented {
    background-color: alpha(@window_fg_color, 0.06);
    border: 1px solid alpha(@window_fg_color, 0.09);
    border-radius: 9999px;
    padding: 3px;
}

.nas-segmented-btn {
    background: transparent;
    border: none;
    box-shadow: none;
    border-radius: 9999px;
    padding: 5px 14px;
    font-size: 13px;
    font-weight: 500;
    color: alpha(@window_fg_color, 0.72);
    min-height: 26px;
}

.nas-segmented-btn:hover {
    color: @window_fg_color;
}

.nas-segmented-btn:checked {
    background-color: alpha(@accent_bg_color, 0.19);
    color: @accent_color;
    font-weight: 600;
}

/* Capsule search field */
entry.nas-search-pill,
searchbar entry.nas-search-pill,
.nas-search-pill {
    border-radius: 9999px;
    min-height: 32px;
    padding-left: 10px;
    padding-right: 10px;
}

/* Sidebar spacing & divider */
.nas-sidebar-divider {
    margin-top: 6px;
    margin-bottom: 6px;
    opacity: 0.55;
}

.nas-sidebar-list row {
    border-radius: 10px;
    margin-top: 2px;
    margin-bottom: 2px;
}

.nas-sidebar-label {
    font-size: 14px;
    font-weight: 500;
}

.nas-sidebar-badge {
    background-color: @accent_bg_color;
    color: @accent_fg_color;
    border-radius: 9999px;
    padding: 1px 7px;
    font-size: 11px;
    font-weight: 700;
}

/* Installed & Discover cards */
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

.nas-app-card {
    background-color: alpha(@window_fg_color, 0.035);
    border: 1px solid alpha(@window_fg_color, 0.08);
    border-radius: 12px;
    padding: 12px 14px;
}

.nas-app-card:hover {
    background-color: alpha(@window_fg_color, 0.055);
}

.nas-app-icon-fallback {
    background-color: alpha(@accent_bg_color, 0.14);
    color: @accent_color;
    border-radius: 12px;
}

.nas-cli-icon-fallback {
    background-color: alpha(@window_fg_color, 0.07);
    color: alpha(@window_fg_color, 0.65);
    border-radius: 9px;
}

.nas-menu-item-destructive {
    color: @error_color;
}

.nas-banner {
    background-color: alpha(@card_bg_color, 0.92);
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
