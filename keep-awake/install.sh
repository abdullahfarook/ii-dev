#!/usr/bin/env bash
set -euo pipefail
install -Dm755 "$(dirname "$0")/keep-awake.sh" ~/.local/bin/keep-awake && echo "installed ~/.local/bin/keep-awake"
