#!/usr/bin/env bash
# Quick toggles of the control centre (buttons-grid in config.json).
#
#   toggle.sh <name> state   print "true" or "false" (swaync "update-command")
#   toggle.sh <name> set     switch to $SWAYNC_TOGGLE_STATE (swaync "command")
#
# Names: wifi, bluetooth, dnd, mic, dark, transparency. A missing tool reads as "off" and
# switching it does nothing, so the grid never shows an error.
set -euo pipefail

have() { command -v "$1" >/dev/null 2>&1; }

name=${1:?usage: toggle.sh <wifi|bluetooth|dnd|mic|dark|transparency> <state|set>}
action=${2:?usage: toggle.sh <name> <state|set>}
want=${SWAYNC_TOGGLE_STATE:-false}

state() {
    case $name in
        wifi) have nmcli && [[ $(nmcli radio wifi 2>/dev/null) == enabled ]] ;;
        bluetooth) have bluetoothctl && bluetoothctl show 2>/dev/null | grep -q 'Powered: yes' ;;
        dnd) have swaync-client && [[ $(swaync-client -D) == true ]] ;;
        # "on" means the microphone is live, i.e. not muted.
        mic) have wpctl && ! wpctl get-volume @DEFAULT_AUDIO_SOURCE@ 2>/dev/null | grep -q MUTED ;;
        dark) have aco-theme && [[ $(aco-theme get mode) == dark ]] ;;
        transparency) have aco-theme && [[ $(aco-theme get transparency) == on ]] ;;
        *) echo "toggle.sh: unknown toggle '$name'" >&2; exit 2 ;;
    esac
}

set_state() {
    local on=$1
    case $name in
        wifi) have nmcli && nmcli radio wifi "$([[ $on == true ]] && echo on || echo off)" ;;
        bluetooth) have bluetoothctl && bluetoothctl power "$([[ $on == true ]] && echo on || echo off)" >/dev/null ;;
        dnd) have swaync-client && swaync-client "$([[ $on == true ]] && echo --dnd-on || echo --dnd-off)" >/dev/null ;;
        mic) have wpctl && wpctl set-mute @DEFAULT_AUDIO_SOURCE@ "$([[ $on == true ]] && echo 0 || echo 1)" ;;
        dark) have aco-theme && aco-theme --quiet mode "$([[ $on == true ]] && echo dark || echo light)" ;;
        transparency) have aco-theme && aco-theme --quiet transparency "$([[ $on == true ]] && echo on || echo off)" ;;
        *) echo "toggle.sh: unknown toggle '$name'" >&2; exit 2 ;;
    esac
}

case $action in
    state) if state; then echo true; else echo false; fi ;;
    set) set_state "$want" || true ;;
    *) echo "toggle.sh: unknown action '$action'" >&2; exit 2 ;;
esac
