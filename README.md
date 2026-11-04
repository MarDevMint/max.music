# max.music

Personal Omarchy shell plugin: a minimal music visualizer for the bar, driven
by real audio (cava), with **beatjump**, a synced **lyric line**, album art and
a **battery saver**. Personal, non-commercial use — see [CREDITS.md](CREDITS.md)
for the plugins it is built from.

![bar](assets/bar.png)

| Waves tab | Lyrics tab |
|---|---|
| ![waves](assets/panel-waves.png) | ![lyrics](assets/panel-lyrics.png) |

## Features
- **7 effects**: wave, bars, dots, sparks, pulse, mirror, plus an original —
  **aurora** (three translucent light curtains for bass/mids/highs, beat
  shockwaves, treble sparkles).
  All fed by 24 cava bands (bass centered, treble at the edges).
- **Source pinning**: Auto, any MPRIS player (mpv, Brave, Spotify desktop…) or
  a browser **web app** (e.g. Spotify PWA). Browsers share one MPRIS player
  across tabs, so a pinned web app is only followed while the browser's track
  matches the web app window title — another tab (YouTube) can't hijack it.
- **Album colors** (toggle): waves take the cover's dominant colour
  (ImageMagick, once per track), contrast-corrected against the bar.
- **Pause when hidden** (toggle, on): fullscreen window or locked screen ->
  cava and the canvas stop completely.
- **Sleep timer**: 15 / 30 / 60 min or *end of song*; the last 20 s fade the
  output volume down, then playback pauses and the volume is restored. A small
  moon shows in the bar while armed.
- **Hide title**: in title-only mode show a music glyph instead (default off).
- **Beatjump**: kick/808 onset detection on the low bands; the waves jump and
  land with a bounce. Soft / Normal / Hard sensitivity.
- **Lyrics**: current synced line next to the waves (LRCLIB); long lines glide
  like a teleprompter, paced to the line's duration. Plus the full
  reader in the *Lyrics* tab (follow, seek by clicking a line, timing nudge,
  text size).
- **Album art** left or right of the waves.
- **Performance mode (battery saver)**: no cava, no lyrics, no artwork — the bar shows only the
  song title. Manual, or automatic when unplugged.
- **Privacy**: cava reads the output *monitor* (what you hear), never the mic.

## Controls
| Bar | Action |
|---|---|
| Left click | Panel (Waves / Lyrics) |
| Right click | Next effect |
| Middle click | Play / pause |
| Scroll | Next / previous track |

IPC (bind these to keys if you like):

```sh
omarchy-shell max.music openPanel waves   # or lyrics
omarchy-shell max.music closePanel
omarchy-shell max.music nextMode
omarchy-shell max.music toggleLyrics | toggleBeat | toggleVisualizer | toggleSaver
omarchy-shell max.music setOption vizWidth 120       # value is JSON
omarchy-shell max.music setOption source '"webapp:brave-open.spotify.com__-Default"'
omarchy-shell max.music sleep 30                 # minutes, 0 = off
omarchy-shell max.music demo 8            # preview effects silently (synthetic 120 BPM)
omarchy-shell max.music status
```

Note: cava listens to the whole output mix; source pinning decides the
track, lyrics, artwork and controls.

## Install
Requires `cava`, `/usr/bin/python3` and ImageMagick (`magick`, for album colors).

```sh
omarchy pkg add cava
git clone git@github.com:MarDevMint/max.music.git ~/.config/omarchy/plugins/max.music
omarchy plugin enable max.music
omarchy bar move max.music --section center
```

Settings persist in `~/.local/state/max-music/state.json` (not `shell.json`:
writing that reloads the plugin).

## CPU (measured, whole shell process, Brave playing)
| State | CPU |
|---|---|
| Visualizer, Eco 30 fps | ~8% |
| Visualizer, Smooth 60 fps | ~12% |
| Visualizer off | ~2% |
| Battery saver | ~1.5% |

cava runs only while a player is playing and the visualizer is visible
(4 s grace on pause), and sleeps after 3 s of silence.

## Files
| File | Role |
|---|---|
| `Service.qml` | cava, beatjump, MPRIS, lyrics, artwork, settings, IPC |
| `BarWidget.qml` | bar layout + popup with tabs |
| `Visualizer.qml` | canvas effects |
| `WavesPanel.qml` | Waves tab |
| `LyricsView.qml` | Lyrics tab (from crmne/omarchy-lyrics) |
| `bin/lrclib`, `bin/artwork`, `Lyrics.js`, `Artwork.*` | helpers (from crmne/omarchy-lyrics) |
