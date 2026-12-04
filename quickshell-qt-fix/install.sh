#!/usr/bin/env bash
# Builds and installs the pinned Quickshell against the current Qt.
set -euo pipefail
here=$(dirname "$(readlink -f "$0")")
work=$(mktemp -d)
cp "$here/PKGBUILD" "$here/quickshell-check.hook" "$work/"
cd "$work"
makepkg -f
pkexec pacman -U --noconfirm "$work"/*.pkg.tar.zst
