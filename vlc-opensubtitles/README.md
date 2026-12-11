# vlc-opensubtitles

Fetch subtitles inside VLC from OpenSubtitles.com.

`vlsubcom.lua` is the unmodified v1.4.0 release of
<https://github.com/opensubtitles/vlsub-opensubtitles-com> (GPL-3.0).

- Install: `./install.sh`, then restart VLC.
- Use: play a video, View -> VLSub OpenSubtitles.com, log in once (free account), search, download.
- Note: the extension talks to the API over plain HTTP, so use a password you don't use elsewhere.
- Remove: `rm ~/.local/share/vlc/lua/extensions/vlsubcom.lua`
