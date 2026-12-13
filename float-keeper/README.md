# float-keeper

Windows-like floating for Hyprland. One background script, `float-keeper.sh`, listening to Hyprland events (`socat` on socket2).

- **Remembers geometry.** Every 2 s and after every event it saves the position and size of each floating window that is really visible (at least 50 % on its monitor). Files in `$XDG_RUNTIME_DIR/float-keeper/`.
- **Restores on float.** When a window becomes floating again (`changefloatingmode`), it is put back to the saved place and size.
- **Rescues lost windows.** After a workspace switch, float toggle, window move, monitor plug or unplug (0.6 s after the last event, so the slide animation is done), a floating window on a visible workspace that is less than 10 % on its monitor goes back to its saved place, or is centered. Always clamped inside the monitor's usable area (bar excluded).
- **Uses real monitor rectangles.** Do not assume a monitor starts at 0,0. On this laptop `eDP-1` is at `0x1080` (an HDMI screen is configured above it).
- Skips tiled windows, special workspaces, hidden windows and windows with an empty class (nameless XWayland popups, panel widgets).

Install: `./install.sh` (backs up to `~/backups/float-keeper/`, adds one line to `~/.config/hypr/custom/execs.lua`, starts the script). Stop: `pkill -f float-keeper.sh`. Needs `jq` and `socat`.

Tested: jq window filter and clamp maths with synthetic windows (inside, above the screen, far off, other workspace, tiled). Not yet tested live against real float/tile toggles.
