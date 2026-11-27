#!/usr/bin/env bash
# ============================================================================
# aco-focus: focus modes, like Focus on a Mac. A mode decides which
# notifications still appear as banners; the others go quietly into the
# notification centre. Critical notifications (and alarms) always get through.
#
#   aco-focus status [--json]            current mode ("off" when none)
#   aco-focus list [--json]              all modes
#   aco-focus set ID [--for 30m|2h|90s] [--until HH:MM]
#   aco-focus off
#   aco-focus waybar                     JSON for the bar module (signal 9)
#   aco-focus restore                    at login: re-apply or expire the saved mode
#   aco-focus schedules                  (re)write the user timers of scheduled modes
#
# Modes: built-in defaults in ~/.config/swaync/focus.conf, own modes and
# changes in ~/.config/aco/focus.conf (same INI format, same section id
# overrides a built-in one; "hidden = true" hides it):
#   [work]
#   label = Arbeiten
#   icon = computer-symbolic          (GTK icon name, for aco-panel/settings)
#   glyph = 󰃖                        (Nerd Font symbol, for the bar)
#   allow = thunderbird, slack        (app names that still show banners)
#   silent = false                    (true: no banners at all, like "Nicht stören")
#   schedule = 08:00-17:00            (optional, with days = mo,di,mi,do,fr)
# ============================================================================
set -euo pipefail

config_dir=${XDG_CONFIG_HOME:-$HOME/.config}
defaults=$config_dir/swaync/focus.conf
own=$config_dir/aco/focus.conf
state_file=${XDG_STATE_HOME:-$HOME/.local/state}/aco/focus
runtime_dir=${XDG_RUNTIME_DIR:-/tmp}/aco-swaync
rules=$runtime_dir/focus.json
panel=$config_dir/swaync/panel.sh
units=$config_dir/systemd/user
self=$(command -v aco-focus 2>/dev/null || printf '%s' "$config_dir/swaync/focus.sh")
waybar_signal=9

die() { printf 'aco-focus: %s\n' "$*" >&2; exit 1; }
have() { command -v "$1" >/dev/null 2>&1; }

# All modes as TSV: id, label, icon, glyph, allow, silent, schedule, days.
modes() {
    local files=("$defaults")
    [[ -f $own ]] && files+=("$own")
    awk '
        /^[[:space:]]*(#|$)/ { next }
        /^\[/ {
            id = $0; gsub(/[][[:space:]]/, "", id)
            if (!(id in seen)) { seen[id] = 1; ids[++count] = id }
            next
        }
        id != "" && index($0, "=") {
            key = substr($0, 1, index($0, "=") - 1); value = substr($0, index($0, "=") + 1)
            gsub(/^[[:space:]]+|[[:space:]]+$/, "", key); gsub(/^[[:space:]]+|[[:space:]]+$/, "", value)
            data[id, key] = value
            if (key == "hidden") hidden[id] = value
        }
        END {
            for (i = 1; i <= count; i++) {
                id = ids[i]
                if (hidden[id] == "true") continue
                label = data[id, "label"]; if (label == "") label = id
                printf "%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\n", id, label, data[id, "icon"], data[id, "glyph"],
                    data[id, "allow"], data[id, "silent"], data[id, "schedule"], data[id, "days"]
            }
        }' "${files[@]}"
}

mode_line() { modes | awk -F'\t' -v id="$1" '$1 == id { print; found = 1 } END { exit !found }'; }

# Saved state: "mode until" (until = epoch seconds or 0).
read_state() {
    current=off until=0
    [[ -f $state_file ]] && read -r current until <"$state_file" || true
    [[ $until =~ ^[0-9]+$ ]] || until=0
    if [[ $current != off ]] && ((until > 0 && until <= $(date +%s))); then
        current=off until=0
    fi
    if [[ $current != off ]] && ! mode_line "$current" >/dev/null; then
        current=off until=0
    fi
    return 0
}

write_state() {
    mkdir -p "${state_file%/*}"
    printf '%s %s\n' "$1" "$2" >"$state_file"
}

# swaync rules for a mode: allowed apps keep their banners, everything else of
# low or normal urgency is muted into the centre. "silent" uses Do Not Disturb.
write_rules() {
    local allow=$1 pattern="" app
    mkdir -p "$runtime_dir"
    if [[ -z $allow ]]; then
        pattern='^.*$'
    else
        IFS=',' read -ra apps <<<"$allow"
        for app in "${apps[@]}"; do
            app=$(printf '%s' "$app" | xargs)
            [[ -n $app ]] || continue
            # Escape regex metacharacters of the app name.
            app=$(printf '%s' "$app" | sed 's/[][\.*^$+?(){}|\\/]/\\&/g')
            pattern+="${pattern:+|}$app"
        done
        pattern="^(?!(?i:$pattern)$).*$"
    fi
    jq -n --arg pattern "$pattern" '{
        "aco-focus-low": {"app-name": $pattern, "urgency": "Low", "state": "muted"},
        "aco-focus-normal": {"app-name": $pattern, "urgency": "Normal", "state": "muted"}
    }' >"$rules.tmp"
    mv -f "$rules.tmp" "$rules"
}

apply() {
    local mode=$1 line silent allow
    if [[ $mode == off ]]; then
        rm -f "$rules"
        have swaync-client && swaync-client -df -sw >/dev/null 2>&1 || true
    else
        line=$(mode_line "$mode") || die "unknown focus mode '$mode' (see: aco-focus list)"
        allow=$(cut -f5 <<<"$line") silent=$(cut -f6 <<<"$line")
        if [[ $silent == true ]]; then
            rm -f "$rules"
            have swaync-client && swaync-client -dn -sw >/dev/null 2>&1 || true
        else
            write_rules "$allow"
            have swaync-client && swaync-client -df -sw >/dev/null 2>&1 || true
        fi
    fi
    # Re-render the panel config with (or without) the focus rules and reload swaync.
    if [[ -x $panel ]] && pgrep -x swaync >/dev/null 2>&1; then
        "$panel" render "$(cat "$runtime_dir/panel" 2>/dev/null || echo notifications)" >/dev/null 2>&1 || true
        swaync-client -R -sw >/dev/null 2>&1 || true
    fi
    pkill -RTMIN+$waybar_signal -x waybar 2>/dev/null || true
}

# Seconds from now until the next HH:MM.
seconds_until() {
    local target now
    [[ $1 =~ ^([01]?[0-9]|2[0-3]):[0-5][0-9]$ ]] || die "time must be HH:MM, got '$1'"
    now=$(date +%s)
    target=$(date -d "today $1" +%s)
    ((target <= now)) && target=$(date -d "tomorrow $1" +%s)
    printf '%d' $((target - now))
}

# "90s", "30m", "2h" -> seconds.
duration() {
    [[ $1 =~ ^([0-9]+)([smh])$ ]] || die "duration must look like 90s, 30m or 2h, got '$1'"
    case ${BASH_REMATCH[2]} in
        s) printf '%d' "${BASH_REMATCH[1]}" ;;
        m) printf '%d' $((BASH_REMATCH[1] * 60)) ;;
        h) printf '%d' $((BASH_REMATCH[1] * 3600)) ;;
    esac
}

# A transient user timer ends a timed mode, even if nothing else runs.
schedule_end() {
    local seconds=$1 until=$2
    have systemctl || return 0
    systemctl --user stop aco-focus-end.timer >/dev/null 2>&1 || true
    ((seconds > 0)) || return 0
    systemd-run --user --quiet --unit=aco-focus-end --on-active="${seconds}s" \
        --timer-property=AccuracySec=5s "$self" expire "$until" >/dev/null 2>&1 || true
}

cmd_set() {
    local mode=${1:-} seconds=0 until=0
    [[ -n $mode ]] || die "usage: aco-focus set ID [--for DURATION] [--until HH:MM]"
    shift
    mode_line "$mode" >/dev/null || die "unknown focus mode '$mode' (see: aco-focus list)"
    while (($#)); do
        case $1 in
            --for) seconds=$(duration "${2:-}"); shift 2 ;;
            --for=*) seconds=$(duration "${1#--for=}"); shift ;;
            --until) seconds=$(seconds_until "${2:-}"); shift 2 ;;
            --until=*) seconds=$(seconds_until "${1#--until=}"); shift ;;
            *) die "unknown option '$1'" ;;
        esac
    done
    ((seconds > 0)) && until=$(($(date +%s) + seconds))
    write_state "$mode" "$until"
    apply "$mode"
    schedule_end "$seconds" "$until"
}

cmd_off() {
    write_state off 0
    apply off
    schedule_end 0 0
}

status_json() {
    read_state
    if [[ $current == off ]]; then
        jq -n '{mode: "off", label: "Aus", icon: "", glyph: "", until: null}'
        return
    fi
    local line
    line=$(mode_line "$current")
    jq -n --arg mode "$current" --arg label "$(cut -f2 <<<"$line")" --arg icon "$(cut -f3 <<<"$line")" \
        --arg glyph "$(cut -f4 <<<"$line")" \
        --arg until "$( ((until > 0)) && date -d "@$until" +%H:%M || true)" \
        '{mode: $mode, label: $label, icon: $icon, glyph: $glyph, until: (if $until == "" then null else $until end)}'
}

list_json() {
    modes | jq -R -s '
        split("\n") | map(select(length > 0) | split("\t") | {
            id: .[0], label: .[1], icon: .[2], glyph: .[3],
            allow: (.[4] | split(",") | map(gsub("^\\s+|\\s+$"; "")) | map(select(length > 0))),
            silent: (.[5] == "true"),
            schedule: (if .[6] == "" then null else .[6] end),
            days: (if .[7] == "" then null else .[7] end)
        })'
}

waybar_json() {
    read_state
    if [[ $current == off ]]; then
        jq -cn '{text: "", class: "off", tooltip: "Kein Fokus"}'
        return
    fi
    local line label glyph tip
    line=$(mode_line "$current")
    label=$(cut -f2 <<<"$line") glyph=$(cut -f4 <<<"$line")
    tip="Fokus: $label"
    ((until > 0)) && tip+=" bis $(date -d "@$until" +%H:%M)"
    jq -cn --arg text "${glyph:-󰂛}" --arg tip "$tip" --arg class "$current" '{text: $text, class: $class, tooltip: $tip}'
}

# Scheduled modes: one user timer per mode, switching it on at the start time
# until the end time on the listed days.
cmd_schedules() {
    have systemctl || return 0
    mkdir -p "$units"
    local unit
    for unit in "$units"/aco-focus-schedule-*.timer; do
        [[ -e $unit ]] || continue
        systemctl --user disable --now "${unit##*/}" >/dev/null 2>&1 || true
        rm -f "$unit" "${unit%.timer}.service"
    done
    local id label icon glyph allow silent schedule days start end calendar
    while IFS=$'\t' read -r id label _ _ _ _ schedule days; do
        [[ -n $schedule ]] || continue
        [[ $schedule =~ ^([0-9]{2}:[0-9]{2})-([0-9]{2}:[0-9]{2})$ ]] || { printf 'aco-focus: bad schedule for %s\n' "$id" >&2; continue; }
        start=${BASH_REMATCH[1]} end=${BASH_REMATCH[2]}
        calendar=$(days_calendar "$days")
        printf '[Unit]\nDescription=Focus mode %s (scheduled)\n\n[Service]\nType=oneshot\nExecStart=%s set %s --until %s\n' \
            "$label" "$self" "$id" "$end" >"$units/aco-focus-schedule-$id.service"
        printf '[Unit]\nDescription=Focus mode %s from %s to %s\n\n[Timer]\nOnCalendar=%s %s\nPersistent=false\n\n[Install]\nWantedBy=timers.target\n' \
            "$label" "$start" "$end" "$calendar" "$start" >"$units/aco-focus-schedule-$id.timer"
        systemctl --user daemon-reload
        systemctl --user enable --now "aco-focus-schedule-$id.timer" >/dev/null 2>&1 || true
    done < <(modes)
    systemctl --user daemon-reload >/dev/null 2>&1 || true
}

# "mo,di,fr" (German or English two-letter days) -> systemd "Mon,Tue,Fri"; empty = every day.
days_calendar() {
    local out="" day
    [[ -n $1 ]] || { printf '*-*-*'; return; }
    IFS=',' read -ra list <<<"$1"
    for day in "${list[@]}"; do
        day=$(printf '%s' "$day" | xargs | tr '[:upper:]' '[:lower:]')
        case $day in
            mo|mon) day=Mon ;; di|tu|tue) day=Tue ;; mi|we|wed) day=Wed ;; do|th|thu) day=Thu ;;
            fr|fri) day=Fri ;; sa|sat) day=Sat ;; so|su|sun) day=Sun ;;
            *) continue ;;
        esac
        out+="${out:+,}$day"
    done
    printf '%s *-*-*' "${out:-Mon..Sun}"
}

[[ -f $defaults ]] || die "missing $defaults"
have jq || die "jq is required"
command=${1:-status}
shift || true
case $command in
    status)
        if [[ ${1:-} == --json ]]; then status_json; else read_state; printf '%s\n' "$current"; fi ;;
    list)
        if [[ ${1:-} == --json ]]; then list_json; else modes | cut -f1,2 | tr '\t' ' '; fi ;;
    set) cmd_set "$@" ;;
    off) cmd_off ;;
    waybar) waybar_json ;;
    restore)
        read_state
        if [[ $current == off ]]; then cmd_off; else
            apply "$current"
            ((until > 0)) && schedule_end $((until - $(date +%s))) "$until"
        fi ;;
    # Internal: the end timer switches off only the mode it was started for.
    expire)
        read_state
        [[ $(cat "$state_file" 2>/dev/null | cut -d' ' -f2) == "${1:-}" ]] && cmd_off || true ;;
    schedules) cmd_schedules ;;
    -h|--help|help) sed -n '2,/^# =====/p' "${BASH_SOURCE[0]}" | sed '1d;$d;s/^# \{0,1\}//' ;;
    *) die "unknown command '$command' (see: aco-focus help)" ;;
esac
