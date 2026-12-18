# VODKA on Linux (RTX 4050 Laptop 6 GB, CachyOS, Proton)

Working notes for running [VODKA](https://github.com/skuza-oss/vodka) v0.7.1 with its Linux desktop launcher on this machine.
Facts here were measured on this laptop unless marked *(community)*, which means a report from the VODKA issues or a Reddit post written for v0.5.5 on an RTX 4090.

## Quick start

```bash
./install.sh            # puts vodka-start, vodka-get-runtimes, gpu-watch in ~/.local/bin + a desktop entry
vodka-get-runtimes      # DLSS, Streamline, FSR beside vodka.exe (pinned SHA-256)
vodka-start             # starts the launcher with the runtime paths set
```

| File | Purpose |
|---|---|
| `vodka-start.sh` | Starts `vodka-launcher` with ray tracing **off** (`LARP_RT=off`; `VODKA_RT=hardware` turns it back on),  `LARP_DLSS_PATH`, `LARP_STREAMLINE_DIR`, `LARP_FSR_PATH` and the NVIDIA shader-cache settings. The launcher itself only has a box for the FSR folder. |
| `get-runtimes.sh` | Runs the Windows package's `get-runtimes.ps1` through `pwsh`. PowerShell on Linux cannot check Windows code signatures, so only that step is turned off in a temporary copy; the pinned SHA-256 check stays. |
| `gpu-watch.sh` | Temporary GPU logger (one CSV line a second). Not an autostart; ends with the session or `gpu-watch stop`. |
| `install.sh` | Installs the above; backs up replaced files to `~/backups/vodka-linux/<timestamp>/`. |

## Install layout used here

- VODKA: `~/apps/vodka-0.7.1/vodka/` (extract each release in a new folder; keep the old one until the new one works).
- Saves `~/.local/share/vodka/data`, Proton prefix `~/.local/share/vodka/proton`, cache `~/.cache/vodka` — shared by all versions, so updates keep them.
- Runner: umu + GE-Proton 11-18. Game: GTA VI on the Windows NTFS disk.
- Copy `d3dcompiler_47.dll` and `bindings.ini` from the old folder into the new one.

## The game is on the Windows disk

The file manager failed to mount `nvme0n1p3` (NTFS). The usual cause is Windows Fast Startup / hibernation leaving the disk "in use". Mount it read-only:

```bash
pkexec bash -c 'mkdir -p /run/media/abdullah/Windows && mount -t ntfs3 -o ro /dev/nvme0n1p3 /run/media/abdullah/Windows'
```

Set **Game folder** to `/run/media/abdullah/Windows/Games/Grand Theft Auto VI/game/`. Read-only is fine: saves go to the Linux disk. The mount ends at reboot. A permanent fix is to turn off Fast Startup in Windows and shut down fully.

## Shader cache: what to expect after an update

- 0.7.1 rebuilds the translated shaders once (about 1 GB, +about 6 GB of pipeline files on first run here). Old 0.7.0 files stay in `~/.cache/vodka` unused.
- **Full** shader preparation re-checks all ~91,000 pipelines on every run and starts the counter at 0 again. It is fast when they are already cached. Use **Balanced** or **Fast** day to day and just press **Play**. Run Prepare again only after a VODKA, Proton or driver update.
- Do not delete `~/.cache/vodka` to "fix" slowness. A new Proton/vkd3d build or a changed `LARP_SHADER_OPT` forces a full rebuild by design *(community)*.
- Old cache sets are never cleaned up; one user reached 59 GB *(community)*. After a long time you can delete `pipelines/` and `shaders/` once and let them rebuild.
- NVIDIA driver cache: `vodka-start` raises `__GL_SHADER_DISK_CACHE_SIZE` to 12 GB and sets `__GL_SHADER_DISK_CACHE_SKIP_CLEANUP=1` *(community)*.

## Settings for a 6 GB laptop card

Measured: with DLSS + 2x frame generation the game ran at 3.6 fps (about 180 ms of each frame on the GPU, `pso_wait_ms=0`, so not shader compiling).

1. Console **Series S** (less VRAM than Series X).
2. Frame generation **Off** first. Turn it on only after the base frame rate is steady.
3. Upscaler: DLSS needs the runtimes above. If DLSS does not start, use FSR. In the game's own settings (F10) set the upscaler *mode* explicitly; the default mode renders at half resolution per side *(community)*.
4. Render scale **Performance**, FPS limit **30**.
5. In game (F10): lower texture detail one or two levels, crowd/traffic about 40%, shadows low *(community, 6 GB laptop reports #1445, #1236)*.
6. 6 GB cards: VRAM grows 1.5–2 GB over budget after about 15–30 minutes and fps falls; restarting the game resets it *(community, #1445)*. Plan to restart the game every 30–45 minutes.
7. F9 shows the live frame rate, GPU, VRAM and pipelines.

## Measured: 4 fps with Upscaler Off (vodka.log, 2026-12-14)

- Settings: 1912x1046 window, Upscaler **Off**, Frame generation Off, Shaders Fast.
- Frame time steady at about 247-280 ms (3.6-4 fps); 4,500-6,000 draws per frame; `pso_wait_ms=0` and `making=0` (not shader compiling); CPU about 21%; GPU 100% at about 38 W.
- Memory is fine: `card_mb=4801` of `budget_mb=5691`, `min_headroom_mb=888`, `over_target_samples=0`. Not paging.
- Cause (likely): the launcher turns **Off** into `LARP_UPSCALER=off`, and the F10 menu then shows `Render scale: title (1/1)`, so the game renders full 1080p. `Inherit` (the game's own upscaler) renders 1280x720 at a 1080p window; DLSS Performance renders about 960x544. Environment values win over `settings.ini`, so the old `upscaler = dlss` / `frame_generation = 2x` lines in that file were not in effect.
- Hardware ray tracing is on (the log shows a RayTracing pool of about 930 MB), which costs a lot on a 4050.
- Next: set Upscaler **Inherit** or **DLSS** (start through `vodka-start` so the DLSS runtime is found), Render scale Performance, and compare with F9.

## Optional: GPU hang fix (`LARP_SHADER_OPT=16379`) *(community)*

If the game freezes and exits with `host GPU device removed … 0x887A0005` and `journalctl -k | grep -i xid` shows `Xid 109`, start with `VODKA_SHADER_OPT=16379 vodka-start`. It skips one shader-optimiser pass, does not change the picture, and forces one full shader and pipeline rebuild. It was reported for v0.4.0–0.5.5; it is **not** set by default, and has not been needed here.

## Not applicable to the 0.7.1 launcher

The Reddit setup was written for v0.5.5 with a Steam shortcut. The 0.7.1 Linux scripts already do these themselves: Proton via umu, `VKD3D_CONFIG=pipeline_library_app_cache`, the native `d3dcompiler_47.dll` override, and folder paths. Also not needed: the Agility SDK (README says skip on Linux), `winetricks d3dcompiler_47` (the launcher installs the verified DLL beside `vodka.exe`), Gamescope/HDR (a 4K HDR setup).

## Troubleshooting

- **Is it stuck?** CPU high and cache files growing: `du -sh ~/.cache/vodka`.
- **Where does it write?** `~/.cache/vodka` (cache), `~/.local/share/vodka` (saves, prefix). Nothing goes into the game folder.
- **GPU load/power while playing:** `gpu-watch start`, play, then read the CSV. Power far below the card's limit with the GPU at ~100% and `gpu_wait_ms` high is the paging pattern *(community)*.
- **Log:** Log tab → Save log (last 1,500 lines). `PROTON_LOG=1` writes huge logs; turn off afterwards.
- **GPU crash check:** `journalctl -k | grep -i xid`.

## Not done / open

- MFG-Unlocker (third-party), XeSS and SDL3 are not installed. The RTX 4050 should do 2x frame generation through Streamline without the unlocker.
- Nothing here has measured gameplay with DLSS yet. Next test: DLSS + frame generation Off, record `gpu-watch` and F9.
- Upstream issue #1949 asks for launch options/environment in the Linux launcher; until then, `vodka-start` is the way to set them.

## Current preset (applied 2026-12-14)

`vodka-start` sets `LARP_RT=off`, the DLSS/Streamline/FSR paths and the NVIDIA cache settings. `~/.config/vodka/launcher.json`: Shaders **Fast**, Upscaler **Inherit** (the game's own upscaler, 1280x720 at a 1080p window; no new render-target set), Frame generation **Off**, FPS limit 30, Series S, Windowed. Ray tracing off means the layer drops the ray-query programs, so those pipelines are not needed. Switching the upscaler to DLSS makes the game rebuild its renderer resources, so change one thing at a time.

## Measured: ray tracing on vs off (RTX 4050 6 GB, DLSS Performance 960x544 -> 1080p)

- RT **on**, defaults: about 4 fps (GPU 100%, ray-tracing memory about 900 MB, 4,100 draws/frame).
- RT **off** (`LARP_RT=off`): about 20 fps, but white surfaces and wrong lighting. The changelog (0.4.5) says the title needs hardware RT for its lighting, so RT off is not a fix.
- Middle preset tried next (`settings.ini`): `bvh_quality`, `rt_directional_shadows`, `rt_local_shadows`, `global_illumination_quality`, `reflection_quality`, `mirror_quality` = low; `rt_lod_light_shadows`, `rt_dynamic_shadows` = off; `draw_scale` = 80%.

## Result: sparse buffers (`LARP_WINE_NO_SPARSE=0`) fixed most of the ray-tracing cost

Same scene, RT on, DLSS Performance (960x544 -> 1080p), frame generation off:

| | whole buffers (Wine default) | sparse (`LARP_WINE_NO_SPARSE=0`) |
|---|---|---|
| fps (F9) | about 4 | **13-16** |
| ray-tracing memory | 899 MB | **243-265 MB** (same as a Windows RTX 4050 in issue #1946) |
| picture | - | no white surfaces, lighting correct |

`vodka-start` now sets it by default. Use `VODKA_SPARSE=0 vodka-start` to go back if the game crashes. Still open: VRAM used 5.4-5.5 GB against a 4.8 GB target; base fps about 15 is half of the 30 the Windows user gets before frame generation.
