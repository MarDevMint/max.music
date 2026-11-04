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
- **6 effects**: wave, bars, dots, sparks, pulse, mirror — all fed by 24 cava
  bands (bass centered, treble at the edges).
- **Beatjump**: kick/808 onset detection on the low bands; the waves jump and
  land with a bounce. Soft / Normal / Hard sensitivity.
- **Lyrics**: current synced line next to the waves (LRCLIB), plus the full
  reader in the *Lyrics* tab (follow, seek by clicking a line, timing nudge,
  text size).
- **Album art** left or right of the waves.
- **Battery saver**: no cava, no lyrics, no artwork — the bar shows only the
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
omarchy-shell max.music status
```

## Install
Requires `cava` and `/usr/bin/python3`.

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
