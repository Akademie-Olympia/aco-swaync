# swaync configuration

Notifications and a control centre for the ACO Hyprland desktop, using
[SwayNotificationCenter](https://github.com/ErikReider/SwayNotificationCenter).

- **Banners** at the top right below the bar; critical ones stay until dismissed.
- **Control centre** (bell in the bar, `Super + U`): notification history, *Nicht stören*, volume, brightness and media.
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

Dependencies: swaync, libnotify (`notify-send`), aco-theme. Details: [PACKAGING.md](PACKAGING.md). [MIT licence](LICENSE).
