#!/usr/bin/env bash
# Keep the laptop awake until the next reboot: no idle/sleep, and optionally no sleep on lid close.
# Uses two transient user services, so nothing survives a reboot. Usage: keep-awake.sh on|off|status [--no-lid]
set -euo pipefail
IDLE=keep-awake LID=keep-awake-lid
hold() { # unit what why
    systemctl --user is-active --quiet "$1" && return 0
    systemd-run --user --quiet --unit="$1" --description="$3" \
        systemd-inhibit --what="$2" --who="$1" --why="$3" --mode=block sleep infinity
}
case "${1:-status}" in
    on)  hold $IDLE idle:sleep "Keep awake until reboot: no idle or sleep"
         [ "${2:-}" = "--no-lid" ] || hold $LID handle-lid-switch "Keep awake until reboot: ignore lid close"
         echo "Awake until reboot (lid close ignored: $([ "${2:-}" = "--no-lid" ] && echo no || echo yes))" ;;
    off) systemctl --user stop $IDLE $LID 2>/dev/null || true; echo "Back to normal sleep behaviour" ;;
    status) for u in $IDLE $LID; do printf '%-16s %s\n' "$u" "$(systemctl --user is-active "$u" 2>/dev/null || true)"; done ;;
    *) echo "usage: ${0##*/} on [--no-lid] | off | status" >&2; exit 2 ;;
esac
