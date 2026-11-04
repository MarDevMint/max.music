# Credits

`max.music` is a **personal, non-commercial** mix of three Omarchy shell
plugins plus a few tools. Every borrowed piece stays under its original MIT
license; full texts are in [`licenses/`](licenses/).

## Upstream plugins

### Omarchy Music Flow — Clifford Baidoo
- Repo: https://github.com/Clifford-Baidoo/Omarchy-music-flow (`custom.media`)
- License: MIT — [`licenses/music-flow.LICENSE`](licenses/music-flow.LICENSE)
- Used for: the visual effects in `Visualizer.qml` (dual harmonic wave,
  equalizer bars, dots, particles, pulse glow).
- Changed: every effect is driven by real cava frequency bands (bass in the
  middle, treble at the edges) + beatjump, instead of one peak level.
  Music Flow's `pw-record` fallback was **not** ported: it could end up
  capturing the default microphone.

### omarchy-cava-widget — Dave Brown
- Repo: https://github.com/twodogsdave/omarchy-cava-widget (`my.cava`)
- License: MIT — [`licenses/omarchy-cava-widget.LICENSE`](licenses/omarchy-cava-widget.LICENSE)
- Used for: running a single shared cava process with a raw/ascii config and
  parsing its frames (`Service.qml`, cava section).
- Changed: cava only runs while something plays and the visualizer is visible;
  lower noise reduction to keep kick transients for beatjump.

### Lyrics Synced with Music (omarchy-lyrics) — Carmine Paolino
- Repo: https://github.com/crmne/omarchy-lyrics (`crmne.lyrics`)
- License: MIT — [`licenses/omarchy-lyrics.LICENSE`](licenses/omarchy-lyrics.LICENSE)
- Used for:
  - `bin/lrclib` — LRCLIB fetch helper (unchanged)
  - `bin/artwork`, `Artwork.qml`, `Artwork.js` — safe album-art fetching (unchanged)
  - `Lyrics.js` — copy of `Model.js` (unchanged)
  - `LyricsView.qml` — the lyrics reader, now the "Lyrics" tab (prefs file
    path changed; timing offset persisted by the service)
  - the lyrics lookup flow in `Service.qml` (same API so the reader works as-is)

## Tools and data
- [cava](https://github.com/karlstav/cava) — Karl Stavestrand (MIT)
- [LRCLIB](https://lrclib.net) — free synced-lyrics database
- [Omarchy](https://omarchy.org) / [Quickshell](https://quickshell.org)

## Original to max.music
Beatjump onset detection, the Waves settings panel, tabs, title-only battery
saver (manual / automatic on battery), album art beside the waves, mirror
effect, fps cap, persistent state, IPC.
