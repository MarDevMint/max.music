import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Mpris
import Quickshell.Services.UPower
import Quickshell.Wayland
import Quickshell.Hyprland
import Quickshell.Services.Pipewire
import "Lyrics.js" as Lyrics

// max.music service — one per shell, shared by every bar surface.
//
//  * cava        : audio bands from the default output's MONITOR (what you
//                  hear), never a microphone. Started only while something
//                  plays and the visualizer is on; stopped in battery saver.
//  * beatjump    : onset detection on the low bands -> beat(strength).
//  * MPRIS       : active player, transport.
//  * lyrics      : LRCLIB lookups through bin/lrclib, only when the bar line
//                  or the lyrics tab actually needs them.
//  * artwork     : album art through bin/artwork, only when shown.
//  * settings    : persisted in ~/.local/state/max-music/state.json (NOT
//                  shell.json: writing that reloads the plugin).
//
// Credits (MIT): cava handling adapted from twodogsdave/omarchy-cava-widget;
// lyrics/artwork helpers, Lyrics.js and the lyrics flow from
// crmne/omarchy-lyrics; effects from Clifford-Baidoo/Omarchy-music-flow.
// See CREDITS.md.
Item {
  id: root

  property var shell: null
  property var manifest: null

  // ============================================================ settings ==

  readonly property var modes: ["wave", "bars", "dots", "particles", "pulse", "mirror", "aurora"]
  readonly property var sensitivities: ["soft", "normal", "hard"]

  property string mode: "wave"
  property bool visualizerEnabled: true    // on/off trigger for the waves
  property bool beatEnabled: true
  property string beatSensitivity: "normal"
  property bool lyricsEnabled: true        // current line inline in the bar
  property string albumArt: "off"          // off | left | right
  property int vizWidth: 84
  property int lyricsWidth: 260
  property int fpsCap: 30                  // 30 (eco) | 60 (smooth)
  property string colorMode: "accent"      // accent | text
  property bool batterySaver: false        // manual
  property bool saverOnBattery: false      // automatic when unplugged
  property bool hideTitle: false           // title-only placeholder becomes a glyph
  property string source: "auto"           // auto | player:<identity> | webapp:<appId>
  property bool albumColor: false          // tint waves with the cover's colour
  property bool pauseWhenHidden: true      // stop drawing under fullscreen / lock
  property real sleepAt: 0                 // epoch ms; 0 = off
  property bool sleepEndOfTrack: false     // pause when the current track ends
  property real offset: 0                  // lyrics timing (s), LyricsView edits it

  readonly property bool onBattery: {
    if (typeof UPower.onBattery === "boolean") return UPower.onBattery
    var d = UPower.displayDevice
    return !!d && d.state === UPowerDeviceState.Discharging
  }
  // Effective saver: manual, or automatic on battery.
  readonly property bool saver: batterySaver || (saverOnBattery && onBattery)

  readonly property string stateDir: (Quickshell.env("XDG_STATE_HOME") || (Quickshell.env("HOME") + "/.local/state")) + "/max-music"
  property bool stateLoaded: false

  function clampInt(v, lo, hi, fallback) {
    var n = Math.round(Number(v))
    return isFinite(n) ? Math.max(lo, Math.min(hi, n)) : fallback
  }

  function loadState(raw) {
    try {
      var st = JSON.parse(String(raw || "{}"))
      if (modes.indexOf(st.mode) !== -1) mode = st.mode
      else if (st.mode) mode = "aurora"   // removed effects fall back
      if (typeof st.visualizer === "boolean") visualizerEnabled = st.visualizer
      if (typeof st.beat === "boolean") beatEnabled = st.beat
      if (sensitivities.indexOf(st.beatSensitivity) !== -1) beatSensitivity = st.beatSensitivity
      if (typeof st.lyrics === "boolean") lyricsEnabled = st.lyrics
      if (["off", "left", "right"].indexOf(st.albumArt) !== -1) albumArt = st.albumArt
      if (st.vizWidth !== undefined) vizWidth = clampInt(st.vizWidth, 40, 240, 84)
      if (st.lyricsWidth !== undefined) lyricsWidth = clampInt(st.lyricsWidth, 120, 600, 260)
      if (st.fpsCap === 30 || st.fpsCap === 60) fpsCap = st.fpsCap
      if (st.colorMode === "accent" || st.colorMode === "text") colorMode = st.colorMode
      if (typeof st.batterySaver === "boolean") batterySaver = st.batterySaver
      if (typeof st.saverOnBattery === "boolean") saverOnBattery = st.saverOnBattery
      if (typeof st.hideTitle === "boolean") hideTitle = st.hideTitle
      if (typeof st.source === "string" && st.source.length) source = st.source
      if (typeof st.albumColor === "boolean") albumColor = st.albumColor
      if (typeof st.pauseWhenHidden === "boolean") pauseWhenHidden = st.pauseWhenHidden
      if (Number(st.sleepAt) > Date.now()) sleepAt = Number(st.sleepAt)
      if (st.offset !== undefined && isFinite(Number(st.offset))) offset = Number(st.offset)
    } catch (e) {}
    stateLoaded = true
  }

  function saveState() {
    if (!stateLoaded) return
    saveDebounce.restart()
  }

  // Sliders fire many changes per second; write once they settle.
  Timer {
    id: saveDebounce
    interval: 400
    onTriggered: stateFile.setText(JSON.stringify({
      mode: root.mode, visualizer: root.visualizerEnabled,
      beat: root.beatEnabled, beatSensitivity: root.beatSensitivity,
      lyrics: root.lyricsEnabled, albumArt: root.albumArt,
      vizWidth: root.vizWidth, lyricsWidth: root.lyricsWidth,
      fpsCap: root.fpsCap, colorMode: root.colorMode,
      batterySaver: root.batterySaver, saverOnBattery: root.saverOnBattery,
      hideTitle: root.hideTitle, source: root.source,
      albumColor: root.albumColor, pauseWhenHidden: root.pauseWhenHidden,
      sleepAt: root.sleepAt,
      offset: root.offset
    }, null, 2) + "\n")
  }

  // One setter for the panel: set("vizWidth", 120) etc.
  function set(key, value) {
    if (root[key] === value) return
    root[key] = value
    saveState()
  }

  function toggleLyrics() { set("lyricsEnabled", !lyricsEnabled) }
  function toggleBeat() { set("beatEnabled", !beatEnabled) }
  function toggleVisualizer() { set("visualizerEnabled", !visualizerEnabled) }
  function toggleSaver() { set("batterySaver", !batterySaver) }
  function cycleMode() { set("mode", modes[(modes.indexOf(mode) + 1) % modes.length]) }

  onOffsetChanged: saveState()

  Process {
    running: true
    command: ["mkdir", "-p", root.stateDir]
  }

  FileView {
    id: stateFile
    path: root.stateDir + "/state.json"
    watchChanges: false
    atomicWrites: true
    printErrors: false
    onLoaded: root.loadState(text())
    onLoadFailed: root.stateLoaded = true
  }

  // =============================================================== MPRIS ==
  //
  // Source selection (persisted):
  //   auto              -> the playing player, else the first paused one
  //   player:<identity> -> only that app (e.g. "player:mpv"); stays on it
  //   webapp:<appId>    -> a browser web app window (e.g. Spotify PWA). The
  //                        browser shares ONE MPRIS player across all its tabs
  //                        and web apps, so we only accept that player while its
  //                        track matches the web app's window title. If another
  //                        tab (YouTube...) takes over MPRIS, we fall back to the
  //                        window title instead of following the other tab.

  readonly property var players: Mpris.players ? Mpris.players.values : []
  readonly property var toplevels: ToplevelManager.toplevels ? ToplevelManager.toplevels.values : []

  function isProxy(p) {
    return String(p.dbusName || "").toLowerCase().indexOf("playerctld") !== -1
      || String(p.desktopEntry || "").toLowerCase() === "playerctld"
  }

  function identityKey(p) {
    return String(p.identity || p.desktopEntry || p.dbusName || "").toLowerCase()
  }

  // brave-open.spotify.com__-Default -> { browser: "brave", domain: "open.spotify.com" }
  readonly property var webAppPattern: /^(brave|chrome|google-chrome|chromium|microsoft-edge|vivaldi|helium|opera)-([a-z0-9.-]+\.[a-z]{2,})__/i

  function parseWebApp(appId) {
    var m = webAppPattern.exec(String(appId || ""))
    return m ? { browser: m[1].toLowerCase(), domain: m[2].toLowerCase() } : null
  }

  function prettyDomain(domain) {
    var known = { "open.spotify.com": "Spotify", "music.youtube.com": "YouTube Music",
      "www.youtube.com": "YouTube", "youtube.com": "YouTube", "soundcloud.com": "SoundCloud",
      "listen.tidal.com": "TIDAL", "www.deezer.com": "Deezer", "music.apple.com": "Apple Music" }
    if (known[domain]) return known[domain]
    var parts = domain.replace(/^(www|open|music|listen|app)\./, "").split(".")
    var name = parts[0] || domain
    return name.charAt(0).toUpperCase() + name.slice(1)
  }

  // "Song • Artist" (Spotify & most music PWAs put the track there while playing).
  function parseWindowTrack(title) {
    var t = String(title || "")
    var i = t.indexOf(" \u2022 ")
    if (i <= 0) return null
    return { title: t.slice(0, i).trim(), artist: t.slice(i + 3).trim() }
  }

  function norm(s) { return String(s || "").toLowerCase().replace(/[\s\-\u2013\u2014:'"\u2019.,!?()\[\]&\/]+/g, "") }

  // Everything the user can pick from, for the panel.
  readonly property var availableSources: {
    var list = [{ value: "auto", label: "Auto" }]
    var seen = {}
    for (var i = 0; i < players.length; i++) {
      var p = players[i]
      if (!p || isProxy(p)) continue
      var key = identityKey(p)
      if (!key || seen["player:" + key]) continue
      seen["player:" + key] = true
      list.push({ value: "player:" + key, label: String(p.identity || key) })
    }
    for (var j = 0; j < toplevels.length; j++) {
      var w = parseWebApp(toplevels[j].appId)
      if (!w || seen["webapp:" + toplevels[j].appId]) continue
      seen["webapp:" + toplevels[j].appId] = true
      list.push({ value: "webapp:" + toplevels[j].appId, label: prettyDomain(w.domain) + " (web)" })
    }
    // Keep a pinned source listed even while its app is closed.
    if (source !== "auto" && !seen[source])
      list.push({ value: source, label: sourceLabel(source) + " (closed)" })
    return list
  }

  function sourceLabel(src) {
    if (src.indexOf("player:") === 0) return src.slice(7)
    if (src.indexOf("webapp:") === 0) {
      var w = parseWebApp(src.slice(7))
      return w ? prettyDomain(w.domain) : src.slice(7)
    }
    return "Auto"
  }

  // Web app currently pinned (window + parsed track), or null.
  readonly property var webApp: {
    if (source.indexOf("webapp:") !== 0) return null
    var appId = source.slice(7)
    for (var i = 0; i < toplevels.length; i++) {
      var tl = toplevels[i]
      if (String(tl.appId) === appId) {
        var info = parseWebApp(appId)
        return { appId: appId, browser: info ? info.browser : "", track: parseWindowTrack(tl.title) }
      }
    }
    return null
  }

  function choosePlayer() {
    var fallback = null
    var pinned = source.indexOf("player:") === 0 ? source.slice(7) : ""
    var app = webApp
    if (source.indexOf("webapp:") === 0) {
      // Only the browser's player, and only while it is playing the web app's track.
      if (!app || !app.track) return null
      for (var w = 0; w < players.length; w++) {
        var bp = players[w]
        if (!bp || isProxy(bp) || !bp.trackTitle) continue
        if (identityKey(bp).indexOf(app.browser.replace("google-", "")) === -1) continue
        var a = norm(bp.trackTitle), b = norm(app.track.title)
        if (a && b && (a === b || a.indexOf(b) !== -1 || b.indexOf(a) !== -1)) return bp
      }
      return null
    }
    for (var i = 0; i < players.length; i++) {
      var p = players[i]
      if (!p || isProxy(p) || !p.trackTitle) continue
      if (pinned && identityKey(p) !== pinned) continue
      if (p.playbackState === MprisPlaybackState.Stopped) continue
      if (p.isPlaying) return p
      if (!fallback) fallback = p
    }
    return fallback
  }

  readonly property var activePlayer: choosePlayer()
  readonly property var player: activePlayer
  // Web app pinned but its browser player is busy with another tab: show the
  // track from the window title (no transport/position in that case).
  readonly property var windowTrack: !activePlayer && webApp ? webApp.track : null
  readonly property string title: activePlayer ? String(activePlayer.trackTitle || "") : (windowTrack ? windowTrack.title : "")
  readonly property string artist: activePlayer ? String(activePlayer.trackArtist || "") : (windowTrack ? windowTrack.artist : "")
  readonly property string album: activePlayer ? String(activePlayer.trackAlbum || "") : ""
  readonly property string artUrl: activePlayer ? String(activePlayer.trackArtUrl || "") : ""
  readonly property bool hasMedia: title !== ""
  readonly property bool isPlaying: activePlayer ? !!activePlayer.isPlaying : windowTrack !== null
  readonly property string sourceStatus: {
    if (activePlayer) return String(activePlayer.identity || "") + (activePlayer.isPlaying ? " · playing" : " · paused")
    if (windowTrack) return "from window title (browser busy with another tab)"
    return source === "auto" ? "nothing playing" : sourceLabel(source) + " · idle"
  }

  function togglePlaying() { if (activePlayer && activePlayer.canTogglePlaying) activePlayer.togglePlaying() }
  function next() { if (activePlayer && activePlayer.canGoNext) activePlayer.next() }
  function previous() { if (activePlayer && activePlayer.canGoPrevious) activePlayer.previous() }

  // ================================================================ cava ==

  readonly property string runtimeDir: {
    var dir = Quickshell.env("XDG_RUNTIME_DIR")
    if (dir && dir.length) return dir + "/max-music"
    return "/tmp/max-music-" + (Quickshell.env("USER") || "user")
  }
  readonly property string configPath: runtimeDir + "/cava.conf"

  readonly property int bands: 24
  readonly property int cavaFps: fpsCap >= 60 ? 50 : 30
  property var levels: []
  property bool audible: false
  property bool cavaAvailable: false
  property bool expectStop: false
  readonly property real silenceThreshold: 0.03

  // CPU: cava only exists while it can be seen and something is playing.
  // A grace period keeps pause/skip from bouncing the process.
  readonly property bool cavaWanted: visualizerEnabled && !saver && isPlaying && !hiddenPause
  property bool cavaActive: false
  onCavaWantedChanged: {
    if (cavaWanted) { cavaStopGrace.stop(); if (!cavaActive) { cavaActive = true; startCava() } }
    else cavaStopGrace.restart()
  }
  onCavaFpsChanged: if (cavaActive) startCava()

  Timer {
    id: cavaStopGrace
    interval: 4000
    onTriggered: if (!root.cavaWanted) root.stopCava()
  }

  function cavaConfig() {
    return "[general]\n"
      + "framerate = " + cavaFps + "\n"
      + "bars = " + bands + "\n"
      + "autosens = 1\n"
      + "sensitivity = 100\n"
      + "lower_cutoff_freq = 50\n"
      + "higher_cutoff_freq = 12000\n"
      + "sleep_timer = 3\n"
      + "\n[output]\n"
      + "method = raw\n"
      + "raw_target = /dev/stdout\n"
      + "data_format = ascii\n"
      + "ascii_max_range = 1000\n"
      + "bar_delimiter = 59\n"
      + "frame_delimiter = 10\n"
      + "channels = mono\n"
      + "\n[smoothing]\n"
      + "monstercat = 0\n"
      + "waves = 0\n"
      // 25 keeps kick transients for beatjump; 70 smeared them away.
      + "noise_reduction = 25\n"
  }

  function parseFrame(line) {
    var parts = String(line).split(";")
    var next = []
    var loud = false
    for (var i = 0; i < parts.length; i++) {
      if (parts[i] === "") continue
      var n = Number(parts[i])
      var level = isFinite(n) ? Math.max(0, Math.min(1, n / 1000)) : 0
      next.push(level)
      if (level >= silenceThreshold) loud = true
    }
    if (!next.length) return
    levels = next
    detectBeat(next)
    if (loud) {
      audible = true
      silenceTimer.restart()
    }
  }

  function startCava() {
    expectStop = cavaProc.running
    if (cavaProc.running) cavaProc.running = false
    writeConfig.command = [
      "/usr/bin/python3", "-c",
      "import pathlib, sys; p = pathlib.Path(sys.argv[1]); p.parent.mkdir(parents=True, exist_ok=True); p.write_text(sys.argv[2])",
      configPath, cavaConfig()
    ]
    writeConfig.running = true
  }

  function stopCava() {
    cavaActive = false
    backoff.stop()
    expectStop = cavaProc.running
    cavaProc.running = false
    levels = []
    audible = false
  }

  Timer {
    id: silenceTimer
    interval: 600
    onTriggered: {
      root.audible = false
      root.levels = []
    }
  }

  Timer {
    id: backoff
    interval: 1000
    onTriggered: if (root.cavaActive && !cavaProc.running) root.startCava()
  }

  Process {
    id: writeConfig
    onExited: function(code) {
      if (!root.cavaActive) return
      if (code !== 0) { backoff.restart(); return }
      cavaProc.running = true
    }
  }

  Process {
    id: cavaProc
    command: ["cava", "-p", root.configPath]
    stdout: SplitParser { onRead: function(line) { root.parseFrame(line) } }
    onRunningChanged: if (running) {
      root.cavaAvailable = true
      backoff.interval = 1000
    }
    onExited: {
      root.audible = false
      if (root.expectStop || !root.cavaActive) { root.expectStop = false; return }
      root.cavaAvailable = false
      backoff.interval = Math.min(8000, Math.max(1000, backoff.interval * 2))
      backoff.restart()
    }
  }

  Component.onCompleted: if (cavaWanted) { cavaActive = true; startCava() }
  Component.onDestruction: {
    // Flush a pending debounced save so a reload never loses the last change.
    if (saveDebounce.running) { saveDebounce.stop(); saveDebounce.triggered() }
    cavaActive = false
    expectStop = true
    cavaProc.running = false
  }

  // ============================================================ beatjump ==
  // A beat fires when the low bands (kick / 808) jump clearly above their own
  // running average AND rise fast vs. the last 3 frames, with a refractory gap
  // so one hit = one jump. Calibrated on recorded cava output: a ~133 BPM
  // track gave a steady 425-500 ms grid at "normal".

  signal beat(real strength)
  property int beatCount: 0
  property real bassAvg: 0
  property var bassHist: []
  property real lastBeatMs: 0
  readonly property int beatBands: 4
  readonly property real beatRatio: beatSensitivity === "soft" ? 1.45 : (beatSensitivity === "hard" ? 1.18 : 1.3)
  readonly property real beatMinRise: beatSensitivity === "soft" ? 0.05 : (beatSensitivity === "hard" ? 0.025 : 0.035)
  readonly property real beatMinBass: 0.05
  readonly property int beatGapMs: 170

  function detectBeat(frame) {
    var nb = Math.min(beatBands, frame.length)
    var b = 0
    for (var i = 0; i < nb; i++) b += frame[i]
    b = nb ? b / nb : 0
    var floor = bassHist.length ? Math.min.apply(Math, bassHist) : b
    var now = Date.now()
    var isBeat = beatEnabled
      && b > beatMinBass
      && b > bassAvg * beatRatio
      && b - floor > beatMinRise
      && now - lastBeatMs > beatGapMs
    bassAvg = bassAvg * 0.95 + b * 0.05
    var h = bassHist.slice(-2)
    h.push(b)
    bassHist = h
    if (isBeat) {
      lastBeatMs = now
      beatCount++
      beat(Math.max(0.45, Math.min(1, (b / Math.max(0.02, bassAvg) - 1) * 0.9)))
    }
  }

  // ============================================================== lyrics ==
  // API mirrors crmne.lyrics' service so LyricsView.qml works unchanged.

  // Panel tabs register what they need while open.
  property bool panelOpen: false
  property bool lyricsTabOpen: false
  readonly property bool inlineLyrics: lyricsEnabled && !saver
  readonly property bool lyricsWanted: inlineLyrics || lyricsTabOpen

  readonly property string helperPath: {
    var url = String(Qt.resolvedUrl("bin/lrclib"))
    return url.indexOf("file://") === 0 ? url.substring(7) : url
  }
  readonly property string python: "/usr/bin/python3"
  readonly property int maxOutputBytes: 2 * 1024 * 1024

  readonly property bool positionAvailable: !!(activePlayer && activePlayer.positionSupported)
  readonly property real trackLength: activePlayer && activePlayer.lengthSupported ? Number(activePlayer.length || 0) : 0
  readonly property real position: activePlayer ? Number(activePlayer.position || 0) : 0

  // Quickshell does not push position updates. Poll only while a line is
  // actually on screen: fast for the bar line, slower for the open reader.
  Timer {
    running: root.isPlaying && root.positionAvailable
      && ((root.inlineLyrics && root.hasSynced) || root.lyricsTabOpen)
    interval: root.inlineLyrics && root.hasSynced ? 200 : 400
    repeat: true
    onTriggered: if (root.activePlayer) root.activePlayer.positionChanged()
  }

  property string lookupState: "idle" // idle | searching | ready | empty | error
  property var record: null
  property string errorText: ""
  property string fetchedKey: ""
  property int serial: 0
  property int getSerial: -1
  property int searchSerial: -1
  property bool bypassCache: false

  readonly property string trackKey: hasMedia ? artist + "\u0001" + title : ""
  readonly property var syncedLines: record && record.synced ? Lyrics.parseSynced(record.synced) : []
  readonly property var plainLines: record && record.plain ? Lyrics.plainLines(record.plain) : []
  readonly property bool hasSynced: syncedLines.length > 0
  readonly property bool hasLyrics: hasSynced || plainLines.length > 0
  readonly property bool instrumental: !!(record && record.instrumental)
  readonly property int activeIndex: hasSynced ? Lyrics.activeLine(syncedLines, position + offset) : -1
  // Seconds until the next lyric line (for the bar's reading scroll).
  readonly property real currentLineDuration: {
    if (activeIndex < 0 || activeIndex >= syncedLines.length) return 0
    var next = activeIndex + 1 < syncedLines.length ? syncedLines[activeIndex + 1].time : trackLength
    return Math.max(0, Number(next) - Number(syncedLines[activeIndex].time))
  }
  readonly property string currentLine: {
    if (activeIndex < 0 || activeIndex >= syncedLines.length) return ""
    return Lyrics.safeDisplayText(syncedLines[activeIndex].text)
  }

  onTrackKeyChanged: {
    // "End of track" mid-fade and the player already moved on: sleep now.
    if (sleepEndOfTrack && fadeFrom >= 0) goToSleep()
    serial++
    record = null
    errorText = ""
    fetchedKey = ""
    debounce.stop()
    lookupState = hasMedia ? "searching" : "idle"
    if (hasMedia && lyricsWanted) debounce.restart()
  }

  onLyricsWantedChanged: {
    if (lyricsWanted && hasMedia && fetchedKey !== trackKey) debounce.restart()
  }

  Timer {
    id: debounce
    interval: 700
    onTriggered: root.startLookup()
  }

  function request(kind) {
    return Lyrics.helperRequest(kind, {
      artist: artist, title: title, album: album, duration: trackLength
    }, {
      python: python, helperPath: helperPath,
      maxOutputBytes: maxOutputBytes, bypassCache: bypassCache
    })
  }

  function startLookup() {
    if (!hasMedia) { lookupState = "idle"; return }
    serial++
    fetchedKey = trackKey
    errorText = ""
    lookupState = "searching"
    getSerial = serial
    getProc.running = false
    var r = request("get")
    getProc.command = r.command
    getProc.environment = r.environment
    Qt.callLater(function() { getProc.running = true })
  }

  function refresh() {
    if (!hasMedia) return
    bypassCache = true
    startLookup()
  }

  function runSearch() {
    searchSerial = serial
    searchProc.running = false
    var r = request("search")
    searchProc.command = r.command
    searchProc.environment = r.environment
    Qt.callLater(function() { searchProc.running = true })
  }

  function fail(message) {
    bypassCache = false
    errorText = String(message || "Something went wrong")
    lookupState = "error"
  }

  function adopt(candidate) {
    bypassCache = false
    record = candidate
    lookupState = candidate && (candidate.synced || candidate.plain) ? "ready" : "empty"
  }

  function handleGet(raw) {
    if (getSerial !== serial) return
    var payload = Lyrics.parseHelperOutput(raw, maxOutputBytes)
    if (!payload) { fail("Could not run the lyrics fetcher. Is " + python + " present?"); return }
    if (!payload.ok) { fail(payload.error); return }
    if (payload.result) adopt(payload.result)
    else runSearch()
  }

  function handleSearch(raw) {
    if (searchSerial !== serial) return
    var payload = Lyrics.parseHelperOutput(raw, maxOutputBytes)
    if (!payload) { fail("Could not run the lyrics fetcher. Is " + python + " present?"); return }
    if (!payload.ok) { fail(payload.error); return }
    var best = Lyrics.pickCandidate(payload.results, artist, title, trackLength)
    if (best) adopt(best)
    else { bypassCache = false; record = null; lookupState = "empty" }
  }

  function seekTo(seconds) {
    if (!activePlayer || !activePlayer.canSeek) return false
    activePlayer.position = Math.max(0, Number(seconds) - offset)
    return true
  }

  Process {
    id: getProc
    stdout: StdioCollector { waitForEnd: true; onStreamFinished: root.handleGet(text) }
  }

  Process {
    id: searchProc
    stdout: StdioCollector { waitForEnd: true; onStreamFinished: root.handleSearch(text) }
  }

  // ============================================================= artwork ==
  // Fetched only while visible: open panel, or album art shown in the bar.
  Artwork {
    id: artwork
    url: root.artUrl
    active: root.panelOpen || ((root.albumArt !== "off" || root.albumColor) && !root.saver)
  }
  readonly property string artSource: artwork.source

  // ================================================================= IPC ==
  // omarchy-shell max.music <fn>


  // ======================================================= hidden pause ==
  // Nothing to look at -> nothing to compute: a fullscreen window on the
  // focused workspace (games, video, the screensaver) or a locked session
  // stops cava and the canvas. hasFullscreen is pushed by Hyprland; the lock
  // is polled (5 s) only while the waves would otherwise be running.
  readonly property bool fullscreenActive: !!(Hyprland.focusedWorkspace && Hyprland.focusedWorkspace.hasFullscreen)
  property bool screenLocked: false
  readonly property bool hiddenPause: pauseWhenHidden && (fullscreenActive || screenLocked)

  Timer {
    interval: 5000
    repeat: true
    triggeredOnStart: true
    running: root.pauseWhenHidden && root.visualizerEnabled && !root.saver && root.isPlaying
    onTriggered: if (!lockProbe.running) lockProbe.running = true
    onRunningChanged: if (!running) root.screenLocked = false
  }
  Process {
    id: lockProbe
    command: ["omarchy-shell", "lock", "isLocked"]
    stdout: StdioCollector { onStreamFinished: root.screenLocked = text.trim() === "true" }
  }

  // ======================================================== album colour ==
  // Dominant colour of the cover (ImageMagick, once per track, only while the
  // toggle is on). Scored by pixel count x saturation, skipping near-white /
  // near-black. The widget fixes contrast against the bar background.
  property color artColor: "transparent"
  property bool artColorValid: false
  readonly property string artPath: {
    var src = String(artSource || "")
    return src.indexOf("file://") === 0 ? decodeURIComponent(src.substring(7)) : (src.indexOf("/") === 0 ? src : "")
  }
  onArtPathChanged: refreshArtColor()
  onAlbumColorChanged: refreshArtColor()

  function refreshArtColor() {
    colorProc.running = false
    if (!albumColor || !artPath) { artColorValid = false; return }
    colorProc.command = ["magick", artPath, "-resize", "48x48", "-colors", "8", "-format", "%c", "histogram:info:-"]
    Qt.callLater(function() { colorProc.running = true })
  }

  function pickArtColor(out) {
    var best = null, bestScore = -1
    var lines = String(out || "").split("\n")
    for (var i = 0; i < lines.length; i++) {
      var m = /^\s*(\d+):.*#([0-9A-Fa-f]{6})/.exec(lines[i])
      if (!m) continue
      var n = Number(m[1]), hex = m[2]
      var r = parseInt(hex.substr(0, 2), 16) / 255, g = parseInt(hex.substr(2, 2), 16) / 255, b = parseInt(hex.substr(4, 2), 16) / 255
      var mx = Math.max(r, g, b), mn = Math.min(r, g, b), l = (mx + mn) / 2
      var sat = mx === mn ? 0 : (mx - mn) / (1 - Math.abs(2 * l - 1))
      if (l < 0.08 || l > 0.93) continue
      var score = n * (0.15 + sat * sat)
      if (score > bestScore) { bestScore = score; best = Qt.rgba(r, g, b, 1) }
    }
    if (best) { artColor = best; artColorValid = true } else artColorValid = false
  }

  Process {
    id: colorProc
    stdout: StdioCollector { onStreamFinished: root.pickArtColor(text) }
  }

  // ========================================================= sleep timer ==
  // Pause after N minutes (or at the end of the current track). The last 20 s
  // fade the default output down, then playback pauses and the volume is put
  // back exactly where it was.
  readonly property var sink: Pipewire.defaultAudioSink
  PwObjectTracker { objects: root.sink ? [root.sink] : [] }
  property real fadeFrom: -1
  property real now: Date.now()
  readonly property real sleepRemaining: sleepAt > 0 ? Math.max(0, sleepAt - now) : 0
  readonly property bool sleepActive: sleepAt > 0 || sleepEndOfTrack
  readonly property real fadeMs: 20000

  property string sleepChoice: "off"   // which button the panel shows as active

  function setSleep(minutes) {
    cancelFade()
    sleepChoice = minutes > 0 ? String(minutes) : "off"
    sleepEndOfTrack = false
    sleepAt = minutes > 0 ? Date.now() + minutes * 60000 : 0
    now = Date.now()
    saveState()
  }
  function setSleepEndOfTrack() {
    cancelFade()
    sleepChoice = "end"
    sleepAt = 0
    sleepEndOfTrack = true
    saveState()
  }
  function cancelFade() {
    if (fadeFrom >= 0 && sink && sink.audio) sink.audio.volume = fadeFrom
    fadeFrom = -1
  }

  function goToSleep() {
    for (var i = 0; i < players.length; i++) {
      var p = players[i]
      if (p && !isProxy(p) && p.isPlaying && p.canPause) p.pause()
    }
    // Restore the volume once the pause has landed.
    restoreVolume.restart()
    sleepAt = 0
    sleepEndOfTrack = false
    sleepChoice = "off"
    saveState()
  }

  Timer {
    // 1 s normally, 100 ms while fading.
    interval: root.fadeFrom >= 0 ? 100 : 1000
    repeat: true
    running: root.sleepActive
    onTriggered: {
      root.now = Date.now()
      var left = root.sleepAt > 0 ? root.sleepAt - root.now : -1
      if (root.sleepEndOfTrack && root.activePlayer && root.trackLength > 0) {
        root.activePlayer.positionChanged()
        left = (root.trackLength - root.position) * 1000
      }
      if (left < 0 && !root.sleepEndOfTrack) return
      if (left <= root.fadeMs && root.isPlaying && root.sink && root.sink.audio) {
        if (root.fadeFrom < 0) root.fadeFrom = root.sink.audio.volume
        root.sink.audio.volume = root.fadeFrom * Math.max(0, left / root.fadeMs)
      }
      if (left <= 250) root.goToSleep()
    }
  }
  Timer {
    id: restoreVolume
    interval: 600
    onTriggered: root.cancelFade()
  }

  signal panelRequested(string tab)   // "" = close

  // Demo: synthetic spectrum + 120 BPM kicks, to preview effects silently.
  property real demoUntil: 0
  property real demoT: 0
  Timer {
    id: demoTimer
    interval: 33
    repeat: true
    running: root.demoUntil > 0
    onTriggered: {
      if (Date.now() > root.demoUntil) { root.demoUntil = 0; root.levels = []; root.audible = false; return }
      root.demoT += 0.033
      var beatPhase = (root.demoT % 0.5) / 0.5
      var kick = Math.exp(-beatPhase * 9)
      var out = []
      for (var i = 0; i < root.bands; i++) {
        var f = i / root.bands
        var v = (i < 4 ? 0.25 + 0.7 * kick : 0)
          + 0.35 * (1 - f) * (0.6 + 0.4 * Math.sin(root.demoT * 2.3 + i * 0.7))
          + 0.25 * f * Math.max(0, Math.sin(root.demoT * 7 + i * 1.9))
        out.push(Math.max(0, Math.min(1, v)))
      }
      root.parseFrame(out.map(function(v) { return Math.round(v * 1000) }).join(";") + ";")
    }
  }

  IpcHandler {
    target: "max.music"

    function openPanel(tab: string): string { root.panelRequested(tab === "lyrics" ? "lyrics" : "waves"); return "ok" }
    function closePanel(): string { root.panelRequested(""); return "ok" }
    function sleep(minutes: int): string { root.setSleep(minutes); return minutes > 0 ? "sleeping in " + minutes + " min" : "off" }
    function demo(seconds: int): string { root.demoT = 0; root.demoUntil = Date.now() + Math.max(1, Math.min(60, seconds)) * 1000; return "ok" }

    // omarchy-shell max.music setOption albumArt '"left"'   (value is JSON)
    function setOption(key: string, json: string): string {
      var allowed = ["mode", "visualizerEnabled", "beatEnabled", "beatSensitivity", "lyricsEnabled",
                     "albumArt", "vizWidth", "lyricsWidth", "fpsCap", "colorMode",
                     "batterySaver", "saverOnBattery", "offset", "hideTitle", "source", "albumColor", "pauseWhenHidden"]
      if (allowed.indexOf(key) === -1) return "unknown option"
      try { root.set(key, JSON.parse(json)) } catch (e) { return "bad json" }
      return "ok"
    }

    function toggleLyrics(): string { root.toggleLyrics(); return root.lyricsEnabled ? "on" : "off" }
    function toggleBeat(): string { root.toggleBeat(); return root.beatEnabled ? "on" : "off" }
    function toggleVisualizer(): string { root.toggleVisualizer(); return root.visualizerEnabled ? "on" : "off" }
    function toggleSaver(): string { root.toggleSaver(); return root.batterySaver ? "on" : "off" }
    function nextMode(): string { root.cycleMode(); return root.mode }

    function status(): string {
      return JSON.stringify({
        player: root.activePlayer ? String(root.activePlayer.identity || "") : "",
        source: root.source, sourceStatus: root.sourceStatus,
        hidden: root.hiddenPause, fullscreen: root.fullscreenActive, locked: root.screenLocked,
        albumColor: root.albumColor, artColor: root.artColorValid ? String(root.artColor) : "",
        sleepIn: Math.round(root.sleepRemaining / 1000), sleepEndOfTrack: root.sleepEndOfTrack,
        sources: root.availableSources.map(function(o) { return o.value }),
        playing: root.isPlaying, audible: root.audible,
        cava: cavaProc.running, saver: root.saver, onBattery: root.onBattery,
        mode: root.mode, visualizer: root.visualizerEnabled,
        beat: root.beatEnabled, sensitivity: root.beatSensitivity, beats: root.beatCount,
        lyricsEnabled: root.lyricsEnabled, lyrics: root.lookupState, synced: root.hasSynced,
        line: root.currentLine, title: root.title, artist: root.artist,
        position: Math.round(root.position * 10) / 10
      })
    }
  }
}
