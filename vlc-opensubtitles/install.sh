#!/usr/bin/env bash
# Install the VLSub OpenSubtitles.com extension for VLC (user-level, no root).
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
dest="$HOME/.local/share/vlc/lua/extensions"
if [[ -f "$dest/vlsubcom.lua" ]]; then
  bk="$HOME/backups/vlc-opensubtitles/$(date +%Y%m%d-%H%M%S)"
  mkdir -p "$bk" && cp "$dest/vlsubcom.lua" "$bk/"
fi
install -Dm644 "$here/vlsubcom.lua" "$dest/vlsubcom.lua"
echo "Installed. Restart VLC, then: View -> VLSub OpenSubtitles.com"
