#!/usr/bin/env bash
# Keep the PC awake (no idle lock, no suspend) with a systemd inhibitor.
# Usage: keep-awake on | off | toggle | status      Also ignores the lid switch. Ends at reboot.
set -euo pipefail
PIDFILE=${XDG_RUNTIME_DIR:-/tmp}/keep-awake.pid
running() { [[ -f $PIDFILE ]] && kill -0 "$(cat "$PIDFILE")" 2>/dev/null; }
case "${1:-status}" in
  on)  running || { setsid nohup systemd-inhibit --what=idle:sleep:handle-lid-switch --who=keep-awake --why="keep-awake script" sleep infinity >/dev/null 2>&1 & echo $! > "$PIDFILE"; }
       echo "awake: on" ;;
  off) running && kill "$(cat "$PIDFILE")"; rm -f "$PIDFILE"; echo "awake: off" ;;
  toggle) running && exec "$0" off || exec "$0" on ;;
  status) running && echo "awake: on" || echo "awake: off" ;;
  *) echo "usage: $0 on|off|toggle|status" >&2; exit 2 ;;
esac
