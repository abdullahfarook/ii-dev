#!/usr/bin/env bash
# Helper for the phone notifications widget: talks to NectarLink's local API (patched build, see nectarlink-api/).
# Usage:
#   phone-notifications.sh feed [SINCE]     live feed; with SINCE it waits (up to ~50 s) for news, so the widget updates at once
#   phone-notifications.sh history [QUERY]  dismissed notifications of the last 24 h (optionally filtered)
#   phone-notifications.sh rules            per-app rules and the history switch
#   phone-notifications.sh post PATH [JSON] POST to /v1/notifications/PATH
#   phone-notifications.sh mirror|ring|send-clipboard|send-files   the phone's quick actions (Mirror screen, Find phone, Send clipboard, Send files)
#   phone-notifications.sh chat [SINCE] [LIMIT]  the chat with the phone (notes and files, oldest first); with SINCE (not 0) it waits for news
#   phone-notifications.sh chat-post PATH JSON   POST to /v1/chat/PATH (send, edit, delete)
#   phone-notifications.sh theme            NectarLink's theme (settings, wallpaper colors)
#   phone-notifications.sh devices          paired phones (battery, online)
#   phone-notifications.sh start            start NectarLink in the tray (no window) if it is not running
#   phone-notifications.sh copy TEXT        copy text to the clipboard
#   phone-notifications.sh open             show the NectarLink window on the current workspace (starts the app if needed)
# Prints JSON; when NectarLink or its API is down it prints {"ok":false,"error":"offline"} and exits 0.
set -u
DATA="${NECTARLINK_DATA:-$HOME/.local/share/Nectarlink}"
TOKEN_FILE="$DATA/api-token.json"
BIN_PATCHED="$HOME/.local/share/nectarlink-patched/nectarlink-desktop"
BIN_APPIMAGE="$HOME/Applications/Nectarlink.AppImage"

offline() { echo '{"ok":false,"error":"offline"}'; exit 0; }

api() { # METHOD PATH [BODY] [MAX_TIME]
  [ -r "$TOKEN_FILE" ] || offline
  local port token
  read -r port token < <(jq -r '"\(.port) \(.token)"' "$TOKEN_FILE" 2>/dev/null) || offline
  [ -n "$port" ] && [ -n "$token" ] || offline
  local args=(-s --max-time "${4:-10}" -X "$1" -H "Authorization: Bearer $token" "http://127.0.0.1:$port$2")
  if [ -n "${3:-}" ]; then args+=(-H "Content-Type: application/json" --data-binary "$3"); fi
  local out
  out=$(curl "${args[@]}") || offline
  [ -n "$out" ] || offline
  printf '%s\n' "$out"
}

enc() { jq -rn --arg v "$1" '$v|@uri'; }

case "${1:-}" in
  feed)
    if [ -n "${2:-}" ]; then api GET "/v1/notifications/feed?since=$2&wait=50" "" 65; else api GET "/v1/notifications/feed" "" 10; fi ;;
  history) api GET "/v1/notifications/history?q=$(enc "${2:-}")" ;;
  rules) api GET "/v1/notifications/rules" ;;
  devices) api GET "/v1/devices" ;;
  mirror) # the phone's screen in a NectarLink window, which then gets the focus
    before=$(hyprctl clients -j | jq -r '[.[]|select(.class=="nectarlink-desktop")|.address]|join(" ")')
    api POST "/v1/notifications/mirror" "{}"
    for _ in $(seq 1 60); do
      addr=$(hyprctl clients -j | jq -r --arg b " $before " '[.[]|select(.class=="nectarlink-desktop")|.address|select(($b|contains(" "+.+" "))|not)][0] // empty')
      [ -n "$addr" ] && { hyprctl dispatch "hl.dsp.focus({ window = \"address:$addr\" })" >/dev/null; break; }
      sleep 0.25
    done ;;
  ring) api POST "/v1/ring" "{}" ;;                              # find my phone
  send-clipboard) # what is copied on this PC goes to the phone
    text=$(wl-paste --no-newline 2>/dev/null) || text=""
    [ -n "$text" ] || { echo '{"ok":false,"error":"empty_clipboard"}'; exit 0; }
    api POST "/v1/send" "$(jq -n --arg t "$text" '{text:$t}')" ;;
  send-files) # choose files, they go to the phone
    files=$(kdialog --title "Send files to phone" --getopenfilename "$HOME" --multiple --separate-output 2>/dev/null) || exit 0
    [ -n "$files" ] || exit 0
    api POST "/v1/send" "$(printf '%s\n' "$files" | jq -R . | jq -sc '{paths: .}')" ;;
  paste-files) # Ctrl+V: files, images or videos in the clipboard go to the phone; exit 3 = nothing like that (plain text: paste normally)
    types=$(wl-paste --list-types 2>/dev/null) || exit 3
    if grep -qx 'text/uri-list' <<<"$types"; then
      paths=$(wl-paste --type text/uri-list 2>/dev/null | tr -d '\r' | grep '^file://' | sed 's|^file://||' | while IFS= read -r u; do printf '%b\n' "${u//%/\\x}"; done)
    elif grep -qx 'x-special/gnome-copied-files' <<<"$types"; then
      paths=$(wl-paste --type x-special/gnome-copied-files 2>/dev/null | tr -d '\r' | grep '^file://' | sed 's|^file://||' | while IFS= read -r u; do printf '%b\n' "${u//%/\\x}"; done)
    else
      mime=$(grep -m1 -E '^(image|video|audio)/' <<<"$types") || exit 3
      ext=${mime#*/}; ext=${ext%%+*}; [ "$ext" = jpeg ] && ext=jpg
      dir="${XDG_CACHE_HOME:-$HOME/.cache}/phone-notifications/paste"; mkdir -p "$dir"
      f="$dir/pasted-$(date +%Y%m%d-%H%M%S).$ext"
      wl-paste --type "$mime" >"$f" 2>/dev/null && [ -s "$f" ] || exit 3
      paths=$f
    fi
    [ -n "$paths" ] || exit 3
    api POST "/v1/send" "$(printf '%s\n' "$paths" | jq -R . | jq -sc '{paths: .}')" ;;
  chat) # long poll like the feed: SINCE is the revision last seen
    lim="${3:-100}"
    if [ -n "${2:-}" ] && [ "${2:-0}" != "0" ]; then api GET "/v1/chat?limit=$lim&since=$2&wait=50" "" 65; else api GET "/v1/chat?limit=$lim" "" 10; fi ;;
  chat-post) body="${3:-}"; [ -n "$body" ] || body="{}"; api POST "/v1/chat/${2#/}" "$body" "" ;;
  theme) api GET "/v1/notifications/theme" ;;
  post) body="${3:-}"; [ -n "$body" ] || body="{}"; api POST "/v1/notifications/${2#/}" "$body" ;;
  page) api POST "/v1/page" "${2:-{\}}" 25 ;;   # upstream's pages API (messages: chats and their messages)
  copy) printf '%s' "${2:-}" | wl-copy ;;
  start)
    pgrep -x nectarlink-desk >/dev/null && exit 0
    pgrep -f 'Nectarlink.*AppImage' >/dev/null && exit 0
    if [ -x "$BIN_PATCHED" ]; then setsid nohup "$BIN_PATCHED" --minimized >/dev/null 2>&1 < /dev/null &
    elif [ -x "$BIN_APPIMAGE" ]; then setsid nohup "$BIN_APPIMAGE" --minimized >/dev/null 2>&1 < /dev/null &
    fi
    # the app maps a window even with --minimized (and steals focus): park it on a hidden special workspace; "open" brings it back
    ( for _ in $(seq 1 60); do
        addr=$(hyprctl clients -j | jq -r '[.[]|select(.class=="nectarlink-desktop")][0].address // empty')
        if [ -n "$addr" ]; then hyprctl dispatch "hl.dsp.window.move({ workspace = \"special:nectarlink\", window = \"address:$addr\", follow = false })" >/dev/null; break; fi
        sleep 0.5
      done ) >/dev/null 2>&1 < /dev/null & ;;
  open) # the window stays on the workspace it first opened on; bring it here (then raise it), or start the app
    # no window yet (not running, or only in the tray): launching without --minimized starts it / makes the running copy show its window
    hyprctl clients -j | jq -e '[.[]|select(.class=="nectarlink-desktop")]|length>0' >/dev/null || "$0" start-window
    for _ in $(seq 1 40); do
      addr=$(hyprctl clients -j | jq -r '[.[]|select(.class=="nectarlink-desktop")][0].address // empty')
      [ -n "$addr" ] && break; sleep 0.25
    done
    [ -n "${addr:-}" ] || exit 1
    ws=$(hyprctl activeworkspace -j | jq -r .id)
    hyprctl dispatch "hl.dsp.window.move({ workspace = \"$ws\", window = \"address:$addr\", follow = false })" >/dev/null
    hyprctl dispatch "hl.dsp.focus({ window = \"address:$addr\" })" >/dev/null ;;
  start-window) # like start, but with the window
    if [ -x "$BIN_PATCHED" ]; then setsid nohup "$BIN_PATCHED" >/dev/null 2>&1 < /dev/null &
    elif [ -x "$BIN_APPIMAGE" ]; then setsid nohup "$BIN_APPIMAGE" >/dev/null 2>&1 < /dev/null & fi ;;
  *) echo "usage: $0 feed|history|rules|chat|chat-post|theme|devices|post|copy|start|open|mirror|ring|send-clipboard|send-files|paste-files" >&2; exit 2 ;;
esac
