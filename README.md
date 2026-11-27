# swaync configuration

Notifications and a control centre for the ACO Hyprland desktop, using
[SwayNotificationCenter](https://github.com/ErikReider/SwayNotificationCenter).

Two panels, as on a Mac:

- **Control centre** (switch icon in the bar, `Super + A`): a compact panel below the bar with toggles for WLAN,
  Bluetooth, *Nicht stören*, microphone, dark mode and transparency, sliders for volume and brightness (laptops),
  media controls while a player runs, and a row of round buttons (screenshot, settings, lock, power off). It shows
  no notifications; they live in the notification centre.
- **Notification centre** (clock or bell in the bar, `Super + U`): the full-height side panel with every
  notification, *Nicht stören* and media.
- **Banners** at the top right below the bar, rounded and translucent; critical ones stay until dismissed. Volume
  and brightness feedback from the laptop keys appears as a short banner with a bar and is not kept in the history.

swaync itself has one panel, so `panel.sh` renders its config to `$XDG_RUNTIME_DIR/aco-swaync/config.json`:
`config.json` alone for the notification centre, merged with `control.json` for the control centre, plus a stylesheet
that hides swaync's always-present notification list in the control centre and a panel height fitted to the rows
this machine shows. Switching reloads swaync and keeps the history. `panel.sh setup` (run by Hyprland at login) installs the systemd drop-in
`~/.config/systemd/user/swaync.service.d/aco-panels.conf`, so swaync always starts with that file; it still starts
on demand through D-Bus and no service is enabled. The toggles run `toggle.sh <name> state|set`; a missing tool
simply reads as "off".

Package: `aco-arch-dotfiles-swaync`. Entry points: `~/.config/swaync/config.json` (behaviour, banners, notification centre), `control.json`
(control centre) and `style.css` (appearance of both).

### Theme and customisation

`style.css` imports the upstream stylesheet and then the variables rendered by
[aco-theme](https://github.com/Akademie-Olympia/aco-theme) to `~/.config/aco/theme/swaync/theme.css`
(colours, rounding, shadow, font; light/dark follows `aco-theme mode`). Every rule written below the imports wins, so
anything can be restyled, not only colours. `swaync-client --reload-css` applies CSS changes, `swaync-client -R` reloads
`config.json`. Test with `notify-send "Titel" "Text"`.

Your own changes in the activated user copy survive synchronisation; new differing defaults appear as `.pacnew`.

Dependencies: swaync, libnotify (`notify-send`), aco-theme. The toggles use NetworkManager, bluez-utils and
wireplumber when present. Details: [PACKAGING.md](PACKAGING.md). [MIT licence](LICENSE).

## Focus modes (`aco-focus`)

Like Focus on a Mac: a mode decides which notifications still appear as banners; the rest go quietly into the
notification centre. Critical notifications and alarms always get through.

| Mode | Behaviour |
| --- | --- |
| Nicht stören (`dnd`) | no banners at all |
| Arbeiten (`work`) | only the listed apps (mail, chat, clock) show banners |
| Schlafen (`sleep`) | no banners; can be scheduled, e.g. 22:30–07:00 |
| Lesen (`read`) | only the clock |

```bash
aco-focus set work --for 2h        # or --until 18:00; without either it stays on
aco-focus off
aco-focus status --json            # used by the bar menu (aco-panel), settings and the bar symbol
aco-focus list --json
aco-focus schedules                # (re)write user timers for modes with "schedule = HH:MM-HH:MM"
```

Built-in modes: `focus.conf`; own modes and changes: `~/.config/aco/focus.conf` (same INI format; a section with the
same id overrides a built-in one, `hidden = true` hides it). How it works: a mode with `silent = true` uses swaync's
*Nicht stören*; otherwise `aco-focus` writes `notification-visibility` rules (low and normal urgency of all apps not in
`allow` are muted) to `$XDG_RUNTIME_DIR/aco-swaync/focus.json`, which `panel.sh render` merges into the runtime
config before reloading swaync. A timed mode ends through a transient systemd user timer; the mode is saved in
`~/.local/state/aco/focus` and restored at login (`panel.sh setup`). The bar symbol refreshes on signal 9.

