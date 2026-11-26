#!/usr/bin/env bash
# ============================================================================
# Two panels from one swaync, as on a Mac:
#   panel.sh control         compact control centre below the bar (toggles,
#                            sliders, media, actions); again = close
#   panel.sh notifications   notification centre at the right edge; again = close
#   panel.sh render [panel]  write the runtime config swaync reads
#   panel.sh setup           make swaync start with the runtime config
#
# swaync has a single panel. Its config is therefore rendered to
# $XDG_RUNTIME_DIR/aco-swaync/config.json: config.json alone for the
# notification centre, config.json merged with control.json for the control
# centre. Switching panels re-renders and reloads swaync (history is kept).
# `setup` (run by Hyprland at login) adds a systemd drop-in so that swaync,
# whenever D-Bus starts it, reads the runtime file instead of config.json.
# ============================================================================
set -euo pipefail

config_dir=${XDG_CONFIG_HOME:-$HOME/.config}/swaync
runtime_dir=${XDG_RUNTIME_DIR:-/tmp}/aco-swaync
runtime_config=$runtime_dir/config.json
state_file=$runtime_dir/panel
dropin=${XDG_CONFIG_HOME:-$HOME/.config}/systemd/user/swaync.service.d/aco-panels.conf

render() {
    local panel=${1:-notifications} tmp
    mkdir -p "$runtime_dir"
    tmp=$(mktemp "$runtime_config.XXXXXX")
    case $panel in
        control) jq -s '.[0] * .[1]' "$config_dir/config.json" "$config_dir/control.json" >"$tmp" ;;
        notifications) cp "$config_dir/config.json" "$tmp" ;;
        *) rm -f "$tmp"; echo "panel.sh: unknown panel '$panel'" >&2; exit 2 ;;
    esac
    mv -f "$tmp" "$runtime_config"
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
        "ExecStart=/usr/bin/swaync -c %t/aco-swaync/config.json")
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
    current=$(cat "$state_file" 2>/dev/null || true)
    if [[ $current == "$panel" ]]; then
        swaync-client -t -sw >/dev/null
        return
    fi
    render "$panel"
    swaync-client -R -sw >/dev/null
    swaync-client -op -sw >/dev/null
}

case ${1:-} in
    control | notifications) show "$1" ;;
    render) render "${2:-notifications}" ;;
    setup) setup ;;
    *) echo "usage: panel.sh control|notifications|render [panel]|setup" >&2; exit 2 ;;
esac
