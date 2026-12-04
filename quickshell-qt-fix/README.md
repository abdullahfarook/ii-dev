# quickshell-qt-fix

Rebuilds Quickshell after a Qt update (here 6.12.0 -> 6.12.1).
The PKGBUILD pins commit 9b0f339 (0.3.2), the version already in use before the update
(previously built from `~/builds/qs-new`). The older pin in `~/.cache/dots-hyprland` (41651d7)
does not compile against Qt 6.12.1.

Run `./install.sh`, then restart the shells. Previous packages: `~/backups/quickshell/`.
