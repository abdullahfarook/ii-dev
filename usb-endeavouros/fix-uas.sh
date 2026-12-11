#!/bin/sh
set -eu
R=$(findmnt -rno TARGET -S UUID=5578549f-fc6b-44e8-aa63-72690c9672b1)
[ "$R" = /run/media/abdullah/endeavouros ]
B=$1; Q=usb-storage.quirks=2174:2100:u
cp -a "$R/etc/default/grub" "$B/default-grub"
cp -a "$R/boot/grub/grub.cfg" "$B/grub.cfg"
grep -q "$Q" "$R/etc/default/grub" || sed -i "s/^\(GRUB_CMDLINE_LINUX_DEFAULT='[^']*\)'/\1 $Q'/" "$R/etc/default/grub"
grep -q "$Q" "$R/boot/grub/grub.cfg" || sed -i "/^[[:space:]]*linux[[:space:]].*root=UUID=5578549f/s/\$/ $Q/" "$R/boot/grub/grub.cfg"
sync
diff "$B/default-grub" "$R/etc/default/grub" || true
diff "$B/grub.cfg" "$R/boot/grub/grub.cfg" || true
grub-script-check "$R/boot/grub/grub.cfg" && echo "grub.cfg syntax ok"
cp "$R/boot/grub/grub.cfg" "$B/grub.cfg.new"; cp "$R/etc/default/grub" "$B/default-grub.new"
chown abdullah: "$B"/*
