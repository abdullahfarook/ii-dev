# usb-endeavouros

Fix for EndeavourOS installed on a Transcend ESD310S USB drive (2174:2100):
ext4 "Cannot read block bitmap" / "shut down requested (2)" during boot.
Disables UAS for that drive with `usb-storage.quirks=2174:2100:u`.

Run with the USB root mounted at /run/media/abdullah/endeavouros:

    pkexec $PWD/fix-uas.sh <existing backup folder>

Status: DID NOT FIX it. On the EliteBook 840 G6 the setting was applied (UAS ignored)
but login still hangs and the journal still stops ~3s after boot. Cause still open.
Undo: restore default-grub and grub.cfg from the backup folder.
