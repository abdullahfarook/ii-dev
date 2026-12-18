#!/usr/bin/env bash
# Temporary GPU watcher: one CSV line per second. Stops with the session, or: gpu-watch.sh stop
# Usage: gpu-watch.sh [start|stop] [csv-file]
out=${2:-${XDG_RUNTIME_DIR:-/tmp}/gpu-watch.csv}
case ${1:-start} in
  stop) pkill -f 'nvidia-smi --query-gpu=timestamp' && echo stopped ;;
  start)
    echo 'time,power_W,util_%,sm_MHz,temp_C,vram_MiB,pstate' >"$out"
    nohup nvidia-smi --query-gpu=timestamp,power.draw,utilization.gpu,clocks.sm,temperature.gpu,memory.used,pstate \
      --format=csv,noheader,nounits -l 1 >>"$out" 2>&1 &
    disown; echo "writing $out" ;;
esac
