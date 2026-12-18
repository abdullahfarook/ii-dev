#!/usr/bin/env bash
# Let the Linux launcher pass extra runtime options (e.g. --stream-budget) from $VODKA_EXTRA_ARGS.
# The launcher builds a fixed option list and has no box for these (upstream issue #1949).
# Idempotent; run again after extracting a new VODKA release. Backs up launcher.py first.
set -euo pipefail
dir=${1:-$(ls -d "$HOME"/apps/vodka-*/vodka 2>/dev/null | sort -V | tail -n1)}
f=$dir/linux/launcher.py
grep -q VODKA_EXTRA_ARGS "$f" && { echo "already patched: $f"; exit 0; }
cp -a "$f" "$f.orig"
python3 - "$f" <<'PY'
import sys
p=sys.argv[1]; s=open(p).read()
old='    options = [game, "--", "--console", values["console"].lower().replace(" ", "-")]\n'
new=old+'    options += os.environ.get("VODKA_EXTRA_ARGS", "").split()\n'
assert s.count(old)==1, "launcher.py changed upstream; patch by hand"
open(p,"w").write(s.replace(old,new))
PY
python3 -B -c "import ast,sys;ast.parse(open('$f').read())" && echo "patched: $f (backup $f.orig)"
