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
