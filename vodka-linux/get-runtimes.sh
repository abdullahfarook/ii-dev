#!/usr/bin/env bash
# Download DLSS, Streamline and FSR beside vodka.exe (pinned SHA-256 hashes).
# Usage: get-runtimes.sh [vodka-dir] [component...]   (default: DLSS Streamline FSR)
# Uses the Windows package's scripts/get-runtimes.ps1 through pwsh. PowerShell on
# Linux cannot check Windows code signatures, so that one step is switched off in
# a temporary copy; every file is still checked against its pinned SHA-256.
set -euo pipefail
dir=${1:-$(ls -d "$HOME"/apps/vodka-*/vodka 2>/dev/null | sort -V | tail -n1)}; shift || true
comps=("${@:-DLSS Streamline FSR}"); read -ra comps <<<"${comps[*]}"
src=
for c in "$dir/scripts/get-runtimes.ps1" "$HOME"/apps/vodka*/vodka/scripts/get-runtimes.ps1; do
  [[ -f $c ]] && { src=$c; break; }
done
[[ -n $src ]] || { echo "get-runtimes.ps1 not found. It ships in vodka-win64.zip (scripts/)." >&2; exit 1; }
command -v pwsh >/dev/null || { echo 'Install powershell (pwsh) first.' >&2; exit 1; }
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
sed 's/if (\$Signer -and /if ($false -and $Signer -and /' "$src" >"$tmp/get-runtimes.ps1"
list=$(printf '"%s",' "${comps[@]}"); list=${list%,}
pwsh -NoProfile -Command "& '$tmp/get-runtimes.ps1' -Destination '$dir' -Components @($list)"
