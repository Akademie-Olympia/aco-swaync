#!/usr/bin/env bash
# ============================================================================
# Two panels from one swaync, as on a Mac:
#   panel.sh control         compact control centre below the bar (toggles,
#                            sliders, media, actions); again = close
#   panel.sh notifications   notification centre at the right edge; again = close
#   panel.sh render [panel]  write the runtime config swaync reads
#   panel.sh setup           make swaync start with the runtime config
#
# swaync has a single panel. Its config and stylesheet are therefore rendered to
# $XDG_RUNTIME_DIR/aco-swaync/: config.json alone for the notification centre,
# config.json merged with control.json for the control centre. Switching panels
# re-renders and reloads swaync (history is kept).
# swaync always appends the notification list to its panel; in the control
# centre the runtime stylesheet hides it, and the panel height is fitted to the
# widgets this machine shows (brightness only with a backlight, media only
# while a player runs), so the list stays out of view.
# `setup` (run by Hyprland at login) adds a systemd drop-in so that swaync,
# whenever D-Bus starts it, reads the runtime files instead of config.json.
# ============================================================================
set -euo pipefail

config_dir=${XDG_CONFIG_HOME:-$HOME/.config}/swaync
runtime_dir=${XDG_RUNTIME_DIR:-/tmp}/aco-swaync
runtime_config=$runtime_dir/config.json
runtime_style=$runtime_dir/style.css
# Height of the optional rows of the control centre, in px (see style.css).
backlight_row=54
media_row=206
state_file=$runtime_dir/panel
dropin=${XDG_CONFIG_HOME:-$HOME/.config}/systemd/user/swaync.service.d/aco-panels.conf

# First backlight device; swaync would otherwise only look for intel_backlight.
backlight_device() {
    local dev
    for dev in /sys/class/backlight/*; do
        [[ -e $dev ]] && { echo "${dev##*/}"; return; }
    done
    return 0
}

# A media player is running (playerctld itself is only a helper).
media_running() {
    busctl --user list --no-legend 2>/dev/null |
        awk '$1 ~ /^org\.mpris\.MediaPlayer2\./ && $1 !~ /playerctld/ && $2 != "-" { found = 1 } END { exit !found }'
}

render() {
    local panel=${1:-notifications} tmp
    mkdir -p "$runtime_dir"
    tmp=$(mktemp "$runtime_config.XXXXXX")
    case $panel in
        control)
            local device extra=0
            device=$(backlight_device)
            [[ -n $device ]] && extra=$((extra + backlight_row))
            media_running && extra=$((extra + media_row))
            jq -s --argjson extra "$extra" --arg device "$device" '
                (.[0] * .[1])
                | .["control-center-height"] += $extra
                | if $device == "" then .widgets -= ["backlight"]
                  else .["widget-config"].backlight.device = $device end' \
                "$config_dir/config.json" "$config_dir/control.json" >"$tmp" ;;
        notifications) cp "$config_dir/config.json" "$tmp" ;;
        *) rm -f "$tmp"; echo "panel.sh: unknown panel '$panel'" >&2; exit 2 ;;
    esac
    # Focus mode rules (aco-focus) join the notification-visibility rules.
    if [[ -f $runtime_dir/focus.json ]]; then
        jq -s '.[0] * {"notification-visibility": ((.[0]["notification-visibility"] // {}) + .[1])}' \
            "$tmp" "$runtime_dir/focus.json" >"$tmp.focus" && mv -f "$tmp.focus" "$tmp"
    fi
    mv -f "$tmp" "$runtime_config"
    {
        printf '@import url("file://%s/style.css");\n' "$config_dir"
        [[ $panel == control ]] && printf '%s\n' \
            '/* Control centre: the notifications live in the notification centre. */' \
            '.control-center .control-center-list, .control-center .control-center-list-placeholder { opacity: 0; }'
    } >"$runtime_style"
    printf '%s\n' "$panel" >"$state_file"
}

setup() {
    local wanted
    wanted=$(printf '%s\n' \
        "# Written by ~/.config/swaync/panel.sh setup (aco-swaync): start swaync with" \
        "# the runtime config, so the control and notification panels can switch." \
        "[Service]" \
        "ExecStartPre=%h/.config/swaync/panel.sh render" \
        "ExecStart=" \
        "ExecStart=/usr/bin/swaync -c %t/aco-swaync/config.json -s %t/aco-swaync/style.css")
    # The focus mode survives a restart: its rules live in the runtime folder.
    "$config_dir/focus.sh" restore >/dev/null 2>&1 || true
    render notifications
    [[ -f $dropin && $(<"$dropin") == "$wanted" ]] && return 0
    mkdir -p "${dropin%/*}"
    printf '%s\n' "$wanted" >"$dropin"
    systemctl --user daemon-reload || true
    # A swaync that D-Bus started before the drop-in existed reads config.json.
    systemctl --user try-restart swaync.service 2>/dev/null || true
}

# Open the requested panel; the same one again toggles it closed.
show() {
    local panel=$1 current
    # One menu at a time: close an open bar menu (aco-panel), if one runs.
    # (over D-Bus: no new program starts; nothing happens when none runs)
    busctl --user call org.aco.Panel /org/aco/Panel org.freedesktop.Application \
        ActivateAction 'sava{sv}' close 0 0 >/dev/null 2>&1 || true
    current=$(cat "$state_file" 2>/dev/null || true)
    if [[ $current == "$panel" ]]; then
        swaync-client -t -sw >/dev/null
        return
    fi
    render "$panel"
    swaync-client -R -sw >/dev/null
    swaync-client -rs -sw >/dev/null
    swaync-client -op -sw >/dev/null
}

case ${1:-} in
    control | notifications) show "$1" ;;
    render) render "${2:-notifications}" ;;
    setup) setup ;;
    *) echo "usage: panel.sh control|notifications|render [panel]|setup" >&2; exit 2 ;;
esac
