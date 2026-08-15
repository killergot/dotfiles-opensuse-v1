#!/usr/bin/env sh
set -eu

state_dir=${XDG_STATE_HOME:-"$HOME/.local/state"}
state_file="$state_dir/waybar-theme"
config_dir=${XDG_CONFIG_HOME:-"$HOME/.config"}/waybar
colors_file="$config_dir/colors.css"
niri_config_dir=${XDG_CONFIG_HOME:-"$HOME/.config"}/niri
niri_theme_file="$niri_config_dir/theme.kdl"

current_theme() {
    if [ -f "$state_file" ]; then
        cat "$state_file"
    else
        printf '%s\n' light
    fi
}

write_light_theme() {
    cat > "$colors_file" <<'CSS'
@define-color theme_text #201018;
@define-color theme_window_text #201018;
@define-color theme_bar_bg rgba(248, 172, 205, 0.94);
@define-color theme_bar_border rgba(91, 42, 63, 0.38);
@define-color theme_workspace #201018;
@define-color theme_workspace_active #0f5d4c;
@define-color theme_workspace_active_bg rgba(183, 244, 220, 0.62);
@define-color theme_urgent #8f123f;
@define-color theme_warning #8a6500;
@define-color theme_critical #b00035;
@define-color theme_success #0f5d4c;
@define-color theme_disabled rgba(58, 29, 43, 0.55);
CSS
}

write_dark_theme() {
    cat > "$colors_file" <<'CSS'
@define-color theme_text #ffeaf3;
@define-color theme_window_text #fff3f8;
@define-color theme_bar_bg rgba(42, 24, 35, 0.96);
@define-color theme_bar_border rgba(255, 143, 189, 0.42);
@define-color theme_workspace #ffd3e5;
@define-color theme_workspace_active #b9f7df;
@define-color theme_workspace_active_bg rgba(255, 143, 189, 0.24);
@define-color theme_urgent #ff7aa9;
@define-color theme_warning #ffd166;
@define-color theme_critical #ff5f8f;
@define-color theme_success #9af4d2;
@define-color theme_disabled rgba(255, 234, 243, 0.46);
CSS
}

write_light_niri_theme() {
    cat > "$niri_theme_file" <<'KDL'
layout {
    background-color "#b7f4dc"

    focus-ring {
        active-color "#ff79b0"
        inactive-color "#7fc7ad"
    }
}
KDL
}

write_dark_niri_theme() {
    cat > "$niri_theme_file" <<'KDL'
layout {
    background-color "#16211e"

    focus-ring {
        active-color "#ff8fbd"
        inactive-color "#54796b"
    }
}
KDL
}

set_system_scheme() {
    scheme=$1
    if command -v gsettings >/dev/null 2>&1; then
        gsettings set org.gnome.desktop.interface color-scheme "$scheme" >/dev/null 2>&1 || true
    fi
}

reload_waybar() {
    pkill -SIGUSR2 waybar >/dev/null 2>&1 || true
}

reload_niri() {
    if command -v niri >/dev/null 2>&1; then
        niri msg action reload-config >/dev/null 2>&1 || true
    fi
}

print_status() {
    case "$(current_theme)" in
        dark)
            printf '%s\n' '{"text":"","tooltip":"Dark mode","class":"dark"}'
            ;;
        *)
            printf '%s\n' '{"text":"","tooltip":"Light mode","class":"light"}'
            ;;
    esac
}

toggle_theme() {
    mkdir -p "$state_dir"
    case "$(current_theme)" in
        dark)
            printf '%s\n' light > "$state_file"
            write_light_theme
            write_light_niri_theme
            set_system_scheme default
            ;;
        *)
            printf '%s\n' dark > "$state_file"
            write_dark_theme
            write_dark_niri_theme
            set_system_scheme prefer-dark
            ;;
    esac
    reload_waybar
    reload_niri
    print_status
}

case "${1:-status}" in
    status)
        print_status
        ;;
    toggle)
        toggle_theme
        ;;
    *)
        printf '%s\n' "usage: $0 [status|toggle]" >&2
        exit 2
        ;;
esac
