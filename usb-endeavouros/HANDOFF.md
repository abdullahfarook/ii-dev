# Hand-off: EndeavourOS on a USB SSD fails to boot / hangs at login

Written 2026-12-02. **Status: unresolved.** One fix was tried and did not work.

## Latest result: 15:19 boot on the HP worked (text mode)

Boot `c6a5e14ef87e475fbb19f00130c0f9da`, with `loglevel=7` and `systemd.unit=multi-user.target`,
UAS quirk still set:

- Ran 12 min (15:19:51-15:32:06), tty login worked, `sudo shutdown`, clean power-off.
- Journal complete. No disconnect, reset, I/O error or ext4 error for the drive.
- Drive was on bus `4-1` (SuperSpeed Plus, 10 Gb/s). Failing boots on 12-02 were mostly on `2-2`
  (5 Gb/s); the 01:46 failure was also on `4-1`. The long good boot on 12-01 used `2-2`.
- Two variables differ from the 14:xx failures (port, and no graphical target), so neither is isolated.
  Intermittency is also possible.

**Next test:** same port, normal graphical boot. Then text boot on the other port.

## Timing clue from the failed GUI boots (14:37, 14:44)

journalctl entries end 3 s after boot, but `/var/log/Xorg.0.log*` was created (0 bytes) about 9-10 s
after boot, and the renamed `system@...journal~` files have mtimes 13-14 s after boot, with no readable
entries past 3 s. Inference: writes stop persisting around the time SDDM/graphics start.
Both these boots used bus `2-2`. No GUI boot has been logged since the good 15:19 text boot.

## Task

The user installed EndeavourOS on an external USB SSD. Find and fix the fault,
test it (QEMU suggested). **Only the USB OS may be changed, never the OS on the
host's internal disk.**

## Setup

| Item | Value |
|---|---|
| Drive | Transcend ESD310S, 1 TB, USB ID `2174:2100` |
| Layout | p1 exFAT 700G (user data), p2 vfat ESP 2G `868B-D7E5`, p3 ext4 252G root `5578549f-fc6b-44e8-aa63-72690c9672b1` (about 66% used) |
| Target laptop | HP EliteBook 840 G6, BIOS R70 01.36.00 |
| Repair host | A different machine running CachyOS; the USB appears there as `/dev/sda` |
| USB OS | Kernels 6.18.65-1-lts (GRUB default) and 7.3.6-arch1-1; systemd 262.2; SDDM; Hyprland 0.57.2 (illogical-impulse dotfiles); Plasma also installed |

## Symptoms, in order

1. Boot stops about 4 s in: `EXT4-fs error ... ext4_wait_block_bitmap: comm ext4lazyinit: Cannot read block bitmap`
   (block groups 127, 255, 383 ...), then `EXT4-fs (sda3): shut down requested (2)`,
   `systemd: Failed to allocate manager object: Input/output error`, `Freezing execution`.
2. On some boots: login works but only a cursor is shown.
3. After the attempted fix: the login screen appears, but submitting the password does nothing.
   Shutdown shows `Failed unmounting /boot/efi`, `Failed unmounting /run/user/953`,
   failure of the dracut-shutdown cleanup service, and a stop job hanging on `User Manager for UID 953` (sddm).
4. The user reports that the original trouble began when the running USB system
   **suddenly stopped working**. They assumed it had moved or disconnected, rebooted,
   and have had errors since.

## Diagnosis

**Most likely: the HP loses I/O to the root drive, during use or a few seconds after boot.**
The underlying cause (connection, port, power, heat, drive, or driver) is **not known**.

Supporting evidence:

- `shut down requested (2)` is what ext4 logs when its block device is marked dead.
  The same line appeared on the repair host directly after `usb 2-1: USB disconnect`
  when the drive was removed there. No disconnect line from the HP has been captured.
- In most boots since 2026-12-02 00:19, the persistent journal ends about 3 s after boot,
  right around the journal flush, although the machine kept running (login screen, shutdown).
- The 00:09 session ran about 6 minutes and its journal then ends abruptly at 00:15:35,
  with no shutdown sequence. This matches the user's "suddenly stopped".
- `wayland-session.log` from the 01:46 login attempt is 0 bytes.
- The symptoms in 3 fit a system running from page cache with an unreachable root.
- The journals hold no coredump or desktop crash that explains 00:09.

Not explained: why it fails so consistently at about the same point after boot.

## Checks run on the repair host (all read-only)

| Check | Result |
|---|---|
| `e2fsck -fn` on root | All 5 passes, no errors reported (does not verify file contents) |
| Direct read of the 10 bitmap blocks named in the boot error | All readable |
| `smartctl -H -A` | PASSED, based on attributes only; bridge rejects several commands and reports bad SMART checksums |
| SMART attributes | Reallocated events 0, reported uncorrectable 0, power-on hours 391, power cycles 855, **power-off retracts 587**, max temperature 60 C |
| Full surface read test, write test | **Not done** |

## Change made to the USB OS (did NOT fix it)

Added `usb-storage.quirks=2174:2100:u` (disables UAS) to `GRUB_CMDLINE_LINUX_DEFAULT`
in `/etc/default/grub` and to every `linux` line in `/boot/grub/grub.cfg`.

Logs of three later HP boots (14:15, 14:37, 14:44) confirm it applied
(`UAS is ignored for this device, using usb-storage instead`), and the failure persisted.
So UAS alone is not the cause. The setting is still in place.

- Script: `fix-uas.sh` in this folder.
- Originals: `~/backups/usb-endeavouros/<timestamp>/` (`default-grub`, `grub.cfg`); copy back to undo.

## QEMU testing

- Booted the physical drive with `snapshot=on` and no network: reached the SDDM login screen.
- Login and desktop were **not** tested (password unknown).
- A run that injected SDDM autologin and a log-dumping unit through SMBIOS credentials, using
  display modules downloaded into a temp folder, was blocked by the agent's permission
  classifier. Do not work around that; ask the user.
- The host's QEMU is minimal (no `qemu-img`, no GL display).
- QEMU emulates the drive, so it cannot reproduce a physical USB fault.

## Other leads (lower priority)

- Desktop config files changed on 2026-12-01 about 15:16-15:50 (`hypr/hyprland/keybinds.lua`,
  `rules.lua`, `quickshell/ii/services/SystemInfo.qml`, wallpaper restore script), apparently by
  an add-on installer (`~/backups/*/tracker.json` in the USB user's home). Relevant only if
  cursor-only persists with a stable drive.
- Pacman: large upgrade on 11-25 (kernel, systemd, mesa, Hyprland, Plasma); `kodi` installed 11-30.
  The system ran about 7 h on 12-01 after these.
- The drive was seen on different HP USB ports (bus paths `2-2` and `4-1`) in failing boots.
  A good 12-01 boot at 03:52 used `2-2`.

## Next steps

1. **Capture the HP's kernel messages.** At GRUB press `e`; set `loglevel=7`; append
   `systemd.unit=multi-user.target`; `Ctrl+X`. Photograph lines with `usb`, `reset`,
   `disconnect`, `sda`, `I/O error`. Done once (15:19, see above): no fault occurred.
2. **Separate drive from laptop.** Boot the same USB on another computer. Try other HP ports,
   another cable or adapter, no other USB devices, charger connected.
3. If it disconnects: check connector, heat and power. Possible experiments (untested):
   `usbcore.autosuspend=-1`, a USB 2.0 port or hub to lower speed and rule out link problems.
4. If no disconnect appears: look for the I/O error or hung task that replaces it.
5. With the drive on the repair host: full read test (`badblocks -sv`, read-only mode) and
   `pacman -Qkk` against the USB root to find damaged system files.
6. Advise the user to back up important data from the drive first.

## Reading the USB logs

```sh
udisksctl mount -b /dev/disk/by-uuid/5578549f-fc6b-44e8-aa63-72690c9672b1
J="journalctl -D /run/media/$USER/endeavouros/var/log/journal --no-pager"
$J --list-boots
$J _BOOT_ID=<id> _TRANSPORT=kernel    # -k and negative -b offsets misbehaved with -D
```

Unmount and `udisksctl power-off` before unplugging. The drive is currently unplugged
from the repair host.

## Working rules from the user

- Use `pkexec` for root, not `sudo`.
- Back up before changing anything; keep final versions in `~/repos/ii-dev`.
- Do not commit or push without confirmation (nothing is committed).
- Explain things in chat in very simple words.
