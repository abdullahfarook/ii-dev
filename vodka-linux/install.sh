#!/usr/bin/env bash
# Install the start wrapper as ~/.local/bin/vodka-start and a desktop entry.
# Backs up what it replaces to ~/backups/vodka-linux/<timestamp>/.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
b=$HOME/backups/vodka-linux/$(date +%Y%m%d-%H%M%S); mkdir -p "$b" "$HOME/.local/bin" "$HOME/.local/share/applications"
for f in "$HOME/.local/bin/vodka-start" "$HOME/.local/share/applications/vodka-linux.desktop"; do
  [[ -e $f ]] && cp -a "$f" "$b/"
done
install -m755 "$here/vodka-start.sh" "$HOME/.local/bin/vodka-start"
install -m755 "$here/get-runtimes.sh" "$HOME/.local/bin/vodka-get-runtimes"
install -m755 "$here/gpu-watch.sh"    "$HOME/.local/bin/gpu-watch"
cat >"$HOME/.local/share/applications/vodka-linux.desktop" <<D
[Desktop Entry]
Type=Application
Name=VODKA (Linux)
Exec=$HOME/.local/bin/vodka-start
Icon=applications-games
Categories=Game;
D
echo "Installed. Start with: vodka-start"
