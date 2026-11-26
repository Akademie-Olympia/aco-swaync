# swaync configuration

Notifications and a control centre for the ACO Hyprland desktop, using
[SwayNotificationCenter](https://github.com/ErikReider/SwayNotificationCenter).

- **Banners** at the top right below the bar; critical ones stay until dismissed.
- **Control centre** (bell or clock in the bar, `Super + U`): quick toggles for WLAN, Bluetooth, *Nicht stören*,
  microphone, dark mode and transparency, buttons for lock, settings and power off, sliders for volume and
  brightness, media controls and the notification history. The toggles run `toggle.sh <name> state|set`; a missing
  tool simply reads as "off".
- Volume and brightness feedback from the laptop keys appears as a short banner with a bar and is not kept in the
  history.
- Starts on demand through D-Bus when the first notification arrives; no autostart or extra service is enabled.

Package: `aco-arch-dotfiles-swaync`. Entry points: `~/.config/swaync/config.json` (behaviour, position, sizes, widgets)
and `~/.config/swaync/style.css` (appearance).

### Theme and customisation

`style.css` imports the upstream stylesheet and then the variables rendered by
[aco-theme](https://github.com/Akademie-Olympia/aco-theme) to `~/.config/aco/theme/swaync/theme.css`
(colours, rounding, shadow, font; light/dark follows `aco-theme mode`). Every rule written below the imports wins, so
anything can be restyled, not only colours. `swaync-client --reload-css` applies CSS changes, `swaync-client -R` reloads
`config.json`. Test with `notify-send "Titel" "Text"`.

Your own changes in the activated user copy survive synchronisation; new differing defaults appear as `.pacnew`.

Dependencies: swaync, libnotify (`notify-send`), aco-theme. The toggles use NetworkManager, bluez-utils and
wireplumber when present. Details: [PACKAGING.md](PACKAGING.md). [MIT licence](LICENSE).
