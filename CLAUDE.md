@README.md

## Installing apps, runtimes or libs

Anything the user installs that is not a CachyOS or illogical-impulse default must be recorded in `INSTALLED-APPS.md` (this repo, root): add one table row with the name, what it is, and the exact install command (pacman, yay, flatpak, uv, cargo, dotnet, AppImage URL, etc.). Prefer pacman, then AUR (`yay`), then Flatpak, then language tool installers, then vendor downloads. Use `pkexec` for root steps. Never put secrets in the file. Details: `INSTALLED-APPS.md`, section "Adding a new app".
