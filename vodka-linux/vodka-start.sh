#!/usr/bin/env bash
# Start the VODKA Linux launcher with the optional runtimes wired in.
# The launcher has a box only for the FSR folder; DLSS and Streamline paths
# must come from the environment, so start it through this script.
set -euo pipefail

VODKA_DIR=${VODKA_DIR:-$(ls -d "$HOME"/apps/vodka-*/vodka 2>/dev/null | sort -V | tail -n1)}
[[ -x $VODKA_DIR/vodka-launcher ]] || { echo "No vodka-launcher in '$VODKA_DIR'. Set VODKA_DIR." >&2; exit 1; }

# Runtime folders (made by get-runtimes.sh). Only set the ones that exist.
[[ -d $VODKA_DIR/dlss ]]       && export LARP_DLSS_PATH=${LARP_DLSS_PATH:-$VODKA_DIR/dlss}
[[ -d $VODKA_DIR/streamline ]] && export LARP_STREAMLINE_DIR=${LARP_STREAMLINE_DIR:-$VODKA_DIR/streamline}
[[ -d $VODKA_DIR/fsr ]]        && export LARP_FSR_PATH=${LARP_FSR_PATH:-$VODKA_DIR/fsr}

# NVIDIA driver shader cache: raise the cap (default is small) and keep it.
export __GL_SHADER_DISK_CACHE_SIZE=${__GL_SHADER_DISK_CACHE_SIZE:-12000000000}
export __GL_SHADER_DISK_CACHE_SKIP_CLEANUP=${__GL_SHADER_DISK_CACHE_SKIP_CLEANUP:-1}

# Ray tracing stays on: with LARP_RT=off the rays hit an empty scene, which gave white
# surfaces, missing vehicles and odd lighting on this card (VODKA #1946). VODKA_RT=off to test.
export LARP_RT=${LARP_RT:-${VODKA_RT:-hardware}}

# Streaming/card memory budgets for a 6 GB card (worked on the same RTX 4050 laptop,
# VODKA issue #1946). Passed to the game through the patched launcher
# (patch-launcher.sh). Override with VODKA_EXTRA_ARGS, or set it empty to disable.
export VODKA_EXTRA_ARGS=${VODKA_EXTRA_ARGS---stream-budget 1700 --card-budget 4600}

# Sparse buffers ON (measured 2026-12-14, RTX 4050 6 GB): under Wine the layer uses whole
# buffers by default (log: "LARP_WINE_NO_SPARSE: using whole buffers"); ray-tracing memory
# was ~900 MB and fps ~4. With LARP_WINE_NO_SPARSE=0 it fell to ~250 MB and fps rose to
# 13-16. A crash on NVIDIA under Wine was reported for related settings, so if the game
# crashes, start with VODKA_SPARSE=0 to go back.
[[ ${VODKA_SPARSE:-1} == 0 ]] || export LARP_WINE_NO_SPARSE=0

# Opt-in only: fix for "GPU device removed" / Xid 109 hangs (see README).
# Forces one full shader + pipeline rebuild, so it is never set by default.
[[ -n ${VODKA_SHADER_OPT:-} ]] && export LARP_SHADER_OPT=$VODKA_SHADER_OPT

cd "$VODKA_DIR"
exec ./vodka-launcher "$@"
