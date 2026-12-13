# keep-awake

`keep-awake.sh on` stops idle, sleep and lid-close suspend until the next reboot (`--no-lid` leaves the lid alone).
`keep-awake.sh off` undoes it, `status` shows both. It runs two transient systemd user services (`keep-awake`, `keep-awake-lid`) that hold `systemd-inhibit` locks; they are not enabled at boot.
Closed lid while running can overheat the laptop: do not pack it while it is on.
