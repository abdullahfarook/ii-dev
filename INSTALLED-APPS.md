# Third-party apps, runtimes and libs

Everything installed **by hand**, after CachyOS and illogical-impulse (ii) were set up. It leaves out the CachyOS installer defaults (KDE, kernels, drivers, fonts, `cachyos-*`) and everything ii pulled in (`illogical-impulse-*` meta packages and their dependencies, Hyprland, Quickshell, matugen, etc.).

Scanned 2026-12-09 from `pacman -Qe/-Qm`, `/var/log/pacman.log`, `~/.local/bin`, `~/.cargo/bin`, `~/.dotnet/tools`, `uv tool list`, `flatpak list`, `docker images`, `~/Applications`, fish history.

Source column: **pacman** = official Arch / CachyOS repo, **AUR** = built with `yay`, **url** = downloaded from the web (not tracked by pacman), **cargo / uv / dotnet** = language tool installers, **docker** = image.

To add a new entry, follow [Adding a new app](#adding-a-new-app) at the bottom (also in `CLAUDE.md`).

## Packages from pacman (official / CachyOS repos)

| Name | What | Install command |
|---|---|---|
| claude-code | Claude Code CLI | `sudo pacman -S claude-code` (cachyos repo; first tried `yay -S claude-code-bin`) |
| claude-desktop | Claude desktop app | `sudo pacman -S claude-desktop` (cachyos repo) |
| openai-codex | OpenAI Codex CLI | `sudo pacman -S openai-codex` |
| github-cli | `gh` | `sudo pacman -S github-cli` |
| gitleaks | secret scanner | `sudo pacman -S gitleaks` |
| osv-scanner | dependency vulnerability scanner | `sudo pacman -S osv-scanner` |
| cage | kiosk compositor (headless widget tests) | `sudo pacman -S cage` |
| wine, wine-mono, wine-gecko, winetricks | run Windows .exe installers and apps (added 2026-12-12) | `pkexec pacman -S wine wine-mono wine-gecko winetricks` |
| innoextract | list/unpack Inno Setup installers without running them (added 2026-12-12) | `pkexec pacman -S innoextract` |
| satty | screenshot editor (snip-edit widget) | `sudo pacman -S satty` |
| docker, docker-compose | containers | `sudo pacman -S docker docker-compose` |
| nvidia-container-toolkit | GPU in containers | `sudo pacman -S nvidia-container-toolkit` |
| podman-desktop | container GUI | `sudo pacman -S podman-desktop` |
| cuda | NVIDIA CUDA toolkit (`/opt/cuda`) | `sudo pacman -S cuda` |
| azure-cli | Azure CLI | `sudo pacman -S azure-cli` |
| dotnet-sdk, dotnet-sdk-9.0, dotnet-runtime-9.0, aspnet-runtime-9.0, dotnet-targeting-pack-9.0 | .NET SDK + runtimes | `sudo pacman -S dotnet-sdk dotnet-sdk-9.0 aspnet-runtime-9.0` |
| npm, pnpm | Node package managers (Node comes with npm) | `sudo pacman -S npm pnpm` |
| steam | Steam | `sudo pacman -S steam` |
| heroic-games-launcher | Epic / GOG launcher | `sudo pacman -S heroic-games-launcher` |
| qbittorrent | torrent client | `sudo pacman -S qbittorrent` |
| rustdesk | remote desktop | `sudo pacman -S rustdesk` |
| kdeconnect | phone link | `sudo pacman -S kdeconnect` |
| chromium, falkon | extra browsers | `sudo pacman -S chromium falkon` |
| vlc, vlc-plugins-all, haruna | video players | `sudo pacman -S vlc vlc-plugins-all haruna` |
| yt-dlp, aria2 | downloaders | `sudo pacman -S yt-dlp aria2` |
| meld | diff / merge GUI | `sudo pacman -S meld` |
| glances, btop | system monitors | `sudo pacman -S glances btop` |
| shelly | pacman / flatpak GUI | `sudo pacman -S shelly shelly-flatpak-backend` |
| nwg-displays | monitor layout GUI | `sudo pacman -S nwg-displays` |
| pyside6 | Qt for Python | `sudo pacman -S pyside6` |
| flatpak | Flatpak runtime | `sudo pacman -S flatpak` |

## Packages from the AUR (`yay`)

| Name | What | Install command |
|---|---|---|
| yay-bin | AUR helper | built by hand with `makepkg` during the ii install (`yay-bin-13.0.1`) |
| visual-studio-code-bin | VS Code (auto-updated by `aur-autoupdate/`) | `yay -S visual-studio-code-bin` |
| rider, rustrover, rustrover-jre | JetBrains IDEs | `yay -S rider rustrover rustrover-jre` |
| postman-bin | Postman | `yay -S postman-bin` |
| goose-desktop-bin | Goose AI agent | `yay -S goose-desktop-bin` |
| teams-for-linux-bin | Microsoft Teams (Teams panel widget) | `yay -S teams-for-linux-bin` |
| freelens-bin | Kubernetes IDE | `yay -S freelens-bin` |
| min-browser-bin | Min browser | `yay -S min-browser-bin` |
| powershell-bin | PowerShell | `yay -S powershell-bin` |
| oci-cli, python-oci, python-circuitbreaker, python-terminaltables3 | Oracle Cloud CLI | `yay -S oci-cli` |
| mssql-tools, msodbcsql, icu69 | SQL Server `sqlcmd` + ODBC driver | `yay -S mssql-tools msodbcsql` |
| dankmail | Mail app (Mail panel widget) | `yay -S dankmail` |
| iloader-bin | iOS sideload tool | `yay -S iloader-bin` |
| usbmuxd-git | iPhone USB daemon | `yay -S usbmuxd-git` |
| div-acer-manager-max | Acer fan / power control (+ `linuwu_sense` dkms) | `yay -S div-acer-manager-max` then `sudo dkms install linuwu_sense/<ver> -k <kernel>` |
| debtap | convert `.deb` to pacman packages | `yay -S debtap` |
| html2markdown | HTML to Markdown | `yay -S html2markdown` |

## Not from a package manager

| Name | What | Where | Install command |
|---|---|---|---|
| rustup + toolchains | Rust (`stable`, `1.100.0`), cargo, clippy, rust-analyzer | `~/.rustup`, `~/.cargo/bin` | `curl --proto '=https' --tlsv1.2 -sSf https://sh.rustup.rs \| sh` |
| cargo tools | `bacon`, `cargo-deny`, `cargo-expand`, `cargo-insta`, `cargo-nextest` | `~/.cargo/bin` | `cargo install bacon cargo-deny cargo-expand cargo-insta cargo-nextest` |
| semgrep | code scanner | `~/.local/share/uv/tools/semgrep`, shims in `~/.local/bin` | `uv tool install semgrep` |
| dotnet global tools | `dotnet-ef`, `dotnet-dump`, `dotnet-stack` | `~/.dotnet/tools` | `dotnet tool install --global dotnet-ef` (same for the others) |
| agy (Antigravity CLI) | Google agent CLI | `~/.local/bin/agy` | `curl -fsSL https://antigravity.google/cli/install.sh \| bash` |
| Rebased | Git client | `~/Applications/Rebased-x86_64.AppImage` | download the AppImage from the vendor site, `chmod +x`, add a `.desktop` file |
| OpenIDEA | IntelliJ-like open IDE | `~/Applications/OpenIDEA.AppImage`, symlink `~/.local/bin/openidea` | download the AppImage, `chmod +x`, `ln -s` |
| Navicat 15 | DB client | `~/Applications/navicat15/` | extract the vendor AppImage, add a `.desktop` file |
| NectarLink | phone link (patched build, see `nectarlink-api/`) | `~/.local/share/nectarlink-app`, `~/Applications/Nectarlink.AppImage` | `nectarlink-api/install.sh` |
| herdr | terminals for coding agents | `~/.local/share/herdr-app`, `~/.local/bin/herdr-*` | vendor download (no record kept) |
| craft-suite, gridcraft-cli, wordcraft-cli | Office-style docs suite | `~/.local/bin`, `~/.local/share/craft-suite` | vendor download (no record kept) |
| CloakBrowser | stealth Chromium (`cloak`, `cloakbrowser` launchers; licence key lives in the script, keep it out of the repo) | `~/.cloakbrowser` | vendor download (no record kept) |
| Wayfinder | Java app | `~/.local/opt/wayfinder`, launcher `~/.local/bin/wayfinder` | vendor download (no record kept) |
| ollama | local LLMs | symlink `~/.local/bin/ollama` to `/mnt/dev/projects/ollama/bin/ollama`; user services `ollama*.service` | built from `~/repos/ollama` |
| localdb, pg0-babelfish | LocalDB on Wine / Babelfish Postgres | `~/.local/bin`, source in `~/repos/localdb-wine`, `~/repos/pg0-babelfish` | built from those repos |
| nvidia-broadcast-linux | NVIDIA Broadcast | `~/repos/nvidia-broadcast-linux` | `cd ~/repos/nvidia-broadcast-linux && ./install.sh` |
| GitButler | Git client | `~/.local/share/com.gitbutler.app` | vendor download (no record kept) |
| Postman MCP server | MCP server for Postman | `~/.local/share/mcp/postman-mcp-server-minimal` | manual |
| Passenger IDE | free .NET / C# IDE (v0.5.6, added 2026-12-16; command is `passenger-ide`) | `~/.local/opt/passenger`, `~/.local/bin/passenger-ide` | download `Passenger-linux-x64.tar.gz` from https://github.com/Zaneris/passenger/releases, unpack, `sh passenger/install.sh` (no root; `--uninstall` removes) |
| voice-assistant venv | wake word + speech to text + voice (openwakeword, faster-whisper, piper-tts; added 2026-12-16) | `~/.local/share/voice-assistant` | `voice-assistant/install.sh` |
| ii (illogical-impulse) | the desktop itself | `~/.config/quickshell/ii` | `curl -fsSL https://ii.clsty.link/get \| bash` |

## Flatpak

| Name | Install command |
|---|---|
| org.kde.kolourpaint (+ runtimes: Freedesktop, KDE 6.10, Mesa, NVIDIA, codecs-extra, Breeze / adw-gtk3 themes) | `flatpak install flathub org.kde.kolourpaint` |

## Docker images

| Image | What | How |
|---|---|---|
| `localdb-wine`, `localdb-wine-build` | patched Wine + LocalDB | built in `~/repos/localdb-wine` |
| `ghashange/sendgrid-mock:1.12.0` | SendGrid mock | `docker pull ghashange/sendgrid-mock:1.12.0` |
| `python:3.12-alpine`, `debian:trixie`, `alpine:edge` | base images | `docker pull <image>` |
| VODKA 0.7.1 (Linux launcher) | GTA VI compatibility layer; extracted to `~/apps/vodka-0.7.1/vodka` | `gh release download v0.7.1 -R skuza-oss/vodka -p vodka-linux-x86_64.tar.gz` then `tar xzf` (check SHA256SUMS.txt); see `vodka-linux/` |
| VODKA runtimes (DLSS 310.9.16, Streamline 2.14.16, FSR 2.4.0) | optional upscaler / frame-gen DLLs in the VODKA folder | `vodka-linux/get-runtimes.sh` (needs `powershell-bin`) |

## Adding a new app

Do this every time you install something that is not a CachyOS or ii default:

1. Install it in the cleanest way, in this order: official repo (`sudo pacman -S`, or `pkexec pacman -S` from an agent), then AUR (`yay -S`), then Flatpak, then a language tool (`uv tool install`, `cargo install`, `dotnet tool install -g`), then a vendor download into `~/Applications` or `~/.local/opt`. Never `sudo pip install` or `npm -g` into `/usr`.
2. Add one row to the matching table above: name, what it is, and the **exact command** that installs it again. For downloads, give the URL or say "no record kept".
3. Never write secrets (licence keys, tokens) into this file.
4. Verify with a quick scan and tell the user if something is missing here:
   - `pacman -Qme` (AUR), `pacman -Qen` (repos), `flatpak list --app`, `ls ~/.local/bin ~/.cargo/bin ~/.dotnet/tools ~/Applications`, `uv tool list`.
5. Ask before committing / pushing (see the rules in `CLAUDE.md`).
