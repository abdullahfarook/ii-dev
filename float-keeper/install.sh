#!/usr/bin/env bash
# Installs float-keeper: Windows-like floating (remember float geometry, rescue off-screen floating windows).
# Idempotent. Backs up what it changes to ~/backups/float-keeper/<timestamp>/.
set -euo pipefail
REPO="$(cd "$(dirname "$0")" && pwd)"
D="$HOME/.config/hypr/custom"; EX="$D/execs.lua"
B="$HOME/backups/float-keeper/$(date +%Y%m%d-%H%M%S)"; mkdir -p "$B" "$D"
[ -e "$D/float-keeper.sh" ] && cp "$D/float-keeper.sh" "$B/"; [ -e "$EX" ] && cp "$EX" "$B/"
install -Dm755 "$REPO/float-keeper.sh" "$D/float-keeper.sh"
touch "$EX"
grep -q "float-keeper.sh" "$EX" || printf '\n-- float-keeper: remember floating geometry, rescue off-screen floating windows\nhl.on("hyprland.start", function () hl.exec_cmd("%s/float-keeper.sh") end)\n' "$D" >>"$EX"
pkill -f "[f]loat-keeper.sh" || true; sleep 0.2  # restart, so a changed script takes effect
{ nohup "$D/float-keeper.sh" >/dev/null 2>&1 & disown; }
echo "float-keeper installed and running. Backup: $B"
