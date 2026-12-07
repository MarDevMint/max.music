import QtQuick
import Quickshell
import qs.Ui
import qs.Commons

// max.music bar widget.
//   left click       : open the panel (lyrics; gear for settings)
//   right click      : next effect
//   middle click     : play / pause
//   swipe left/right : back / forward 10 s (two fingers; invertible in settings)
//   scroll up/down   : previous / next track
BarWidget {
  id: root
  moduleName: "max.music"

  // serviceFor() is not announced when it becomes available; poll until found.
  property var svc: null
  Timer {
    interval: 250
    repeat: true
    running: root.svc === null
    triggeredOnStart: true
    onTriggered: if (root.bar && root.bar.shell) root.svc = root.bar.shell.serviceFor("max.music") || null
  }

  readonly property bool hasMedia: !!(svc && svc.hasMedia)
  readonly property bool isPlaying: !!(svc && svc.isPlaying)
  readonly property bool demo: !!(svc && svc.demoUntil > 0)
  readonly property bool showViz: (!!(svc && svc.visualizerEnabled) && isPlaying) || demo
  readonly property string lyricLine: svc && svc.inlineLyrics && !vertical ? svc.currentLine : ""
  readonly property string artPos: svc ? svc.albumArt : "off"
  readonly property bool artReady: artPos !== "off" && cover.status === Image.Ready

  readonly property color fg: bar ? bar.barForeground : Color.foreground
  readonly property color barBg: bar && bar.barBackground !== undefined ? bar.barBackground : (bar && bar.background !== undefined ? bar.background : Color.background)
  readonly property color waveColor: svc && svc.albumColor && svc.artColorValid
    ? readable(svc.artColor, barBg) : Color.accent

  // WCAG-ish contrast fix: walk the cover colour's lightness away from the
  // bar background until it reads (>= 3:1), keeping its hue and saturation.
  function lum(c) {
    function ch(v) { return v <= 0.03928 ? v / 12.92 : Math.pow((v + 0.055) / 1.055, 2.4) }
    return 0.2126 * ch(c.r) + 0.7152 * ch(c.g) + 0.0722 * ch(c.b)
  }
  function contrast(a, b) {
    var la = lum(a), lb = lum(b)
    return (Math.max(la, lb) + 0.05) / (Math.min(la, lb) + 0.05)
  }
  function readable(c, bg) {
    var h = c.hslHue < 0 ? 0 : c.hslHue, sat = c.hslSaturation, l = c.hslLightness
    var darker = lum(bg) > 0.35
    var out = Qt.hsla(h, sat, l, 1)
    for (var i = 0; i < 16 && contrast(out, bg) < 3; i++) {
      l = Math.max(0, Math.min(1, l + (darker ? -0.05 : 0.05)))
      out = Qt.hsla(h, sat, l, 1)
    }
    return out
  }

  property bool popupOpen: false
  property bool settingsOpen: false
  function close() { popupOpen = false }

  onPopupOpenChanged: { if (!popupOpen) settingsOpen = false; syncPanel() }
  onSvcChanged: syncPanel()
  function syncPanel() {
    if (!svc) return
    svc.panelOpen = popupOpen
    svc.lyricsTabOpen = popupOpen
    // The position poll only runs while playing; read it once for a paused track.
    if (popupOpen && svc.activePlayer) svc.activePlayer.positionChanged()
  }
  Component.onDestruction: if (svc) { svc.panelOpen = false; svc.lyricsTabOpen = false }

  Connections {
    target: root.svc
    function onPanelRequested(t) {
      if (t === "") { root.popupOpen = false; return }
      root.popupOpen = true
      root.settingsOpen = t === "settings"
    }
  }

  // One jump per swipe: add up the travel, fire once past the threshold, then
  // wait for the fingers to rest. A mouse wheel notch (120) fires at once.
  readonly property int swipeThreshold: 60
  property real swipeX: 0
  property real swipeY: 0
  property bool swipeSpent: false
  property string jumpText: ""
  Timer {
    id: swipeIdle
    interval: 220
    onTriggered: { root.swipeX = 0; root.swipeY = 0; root.swipeSpent = false }
  }
  Timer { id: jumpHide; interval: 700; onTriggered: root.jumpText = "" }

  function handleWheel(wheel) {
    if (!svc) return
    swipeIdle.restart()
    if (swipeSpent) return
    // `inverted` = natural scrolling; undo it so the sign follows the fingers.
    swipeX += wheel.inverted ? wheel.angleDelta.x : -wheel.angleDelta.x
    swipeY += wheel.angleDelta.y
    var ax = Math.abs(swipeX), ay = Math.abs(swipeY)
    if (Math.max(ax, ay) < swipeThreshold) return
    swipeSpent = true
    if (ax > ay) {
      var back = svc.swipeInvert ? swipeX > 0 : swipeX < 0
      if (svc.seekBy(back ? -10 : 10)) { jumpText = back ? "\u{F0D2A} 10s" : "10s \u{F0D71}"; jumpHide.restart() }
    } else if (swipeY < 0) svc.next()
    else svc.previous()
  }

  visible: (hasMedia && (isPlaying || popupOpen)) || demo
  implicitWidth: visible ? content.implicitWidth + Style.space(12) : 0
  implicitHeight: barSize

  // Hidden Image that resolves the cover once for both art slots.
  Image {
    id: cover
    visible: false
    source: root.artPos !== "off" && root.svc ? root.svc.artSource : ""
    asynchronous: true
    sourceSize.width: 64
    sourceSize.height: 64
  }

  component Art: Rectangle {
    width: root.artReady ? Math.round(root.barSize * 0.78) : 0
    height: width
    radius: Math.max(2, width * 0.22)
    visible: width > 0
    clip: true
    color: "transparent"
    anchors.verticalCenter: parent ? parent.verticalCenter : undefined
    Image {
      anchors.fill: parent
      source: cover.source
      fillMode: Image.PreserveAspectCrop
      asynchronous: true
      sourceSize.width: 64
      sourceSize.height: 64
    }
  }

  Row {
    id: content
    anchors.centerIn: parent
    spacing: Style.space(7)
    opacity: root.jumpText !== "" ? 0.15 : 1
    Behavior on opacity { NumberAnimation { duration: Style.duration(120) } }

    Art { visible: root.artPos === "left" && root.artReady }

    Visualizer {
      id: viz
      visible: root.showViz
      width: visible && root.svc ? root.svc.vizWidth : 0
      height: root.barSize
      anchors.verticalCenter: parent.verticalCenter
      service: root.svc
      mode: root.svc ? root.svc.mode : "wave"
      main: root.waveColor
      fg: root.fg
      fpsCap: root.svc ? root.svc.fpsCap : 30
      live: !!(root.svc && (root.svc.audible || root.svc.isPlaying)) && !(root.svc && root.svc.hiddenPause)
      paused: !!(root.svc && root.svc.hiddenPause)
    }

    Art { visible: root.artPos === "right" && root.artReady }

    // Nothing else to show (paused, or lyrics-only between lines): a quiet
    // music glyph keeps the widget clickable.
    Text {
      visible: !root.showViz && root.lyricLine === ""
      anchors.verticalCenter: parent.verticalCenter
      text: "\u{F075A}"
      textFormat: Text.PlainText
      color: root.isPlaying ? Color.accent : Qt.rgba(root.fg.r, root.fg.g, root.fg.b, 0.55)
      font.family: root.bar ? root.bar.fontFamily : Style.font.family
      font.pixelSize: Style.font.body
    }

    // Current lyric line; slides open/closed and cross-fades between lines.
    Item {
      id: lyricsClip
      visible: width > 0
      anchors.verticalCenter: parent.verticalCenter
      height: root.barSize
      clip: true
      readonly property int maxW: root.svc ? root.svc.lyricsWidth : 260
      width: root.lyricLine !== "" ? Math.min(maxW, lyricText.implicitWidth) : 0
      Behavior on width { NumberAnimation { duration: 260; easing.type: Easing.OutCubic } }

      // Long lines read like a teleprompter: hold, glide left at a pace that
      // fits the line's own duration, then rest on the ending. The box keeps
      // its size; only the text moves inside it.
      Text {
        id: lyricText
        property string shown: ""
        readonly property real overflow: Math.max(0, implicitWidth - lyricsClip.maxW)
        anchors.verticalCenter: parent.verticalCenter
        x: 0
        text: shown
        textFormat: Text.PlainText
        color: root.fg
        font.family: root.bar ? root.bar.fontFamily : Style.font.family
        font.pixelSize: Style.font.bodySmall
        font.italic: true

        SequentialAnimation {
          id: swap
          NumberAnimation { target: lyricText; property: "opacity"; to: 0; duration: 120 }
          ScriptAction { script: { readScroll.stop(); lyricText.x = 0; lyricText.shown = root.lyricLine } }
          ParallelAnimation {
            NumberAnimation { target: lyricText; property: "opacity"; to: 1; duration: 200 }
            NumberAnimation { target: lyricText; property: "anchors.verticalCenterOffset"; from: 4; to: 0; duration: 220; easing.type: Easing.OutCubic }
          }
          ScriptAction { script: lyricText.startReading() }
        }

        function startReading() {
          readScroll.stop()
          x = 0
          if (overflow <= 1) return
          // Time budget: the line's duration minus a lead-in and a rest at the
          // end; never faster than ~90 px/s nor slower than ~25 px/s.
          var dur = root.svc ? root.svc.currentLineDuration : 0
          var budget = dur > 0 ? (dur - 1.4) * 1000 : overflow * 22
          var ms = Math.max(overflow * 11, Math.min(overflow * 40, budget))
          glide.duration = Math.round(ms)
          glide.to = -overflow
          readScroll.start()
        }

        SequentialAnimation {
          id: readScroll
          PauseAnimation { duration: 600 }
          NumberAnimation { id: glide; target: lyricText; property: "x"; easing.type: Easing.InOutSine }
        }
      }

      // Soft fades on the clipped edges so the moving text dissolves instead
      // of being cut (only while it overflows).
      Rectangle {
        anchors.left: parent.left
        anchors.verticalCenter: parent.verticalCenter
        width: Style.space(14); height: lyricText.height
        visible: lyricText.x < -1
        gradient: Gradient {
          orientation: Gradient.Horizontal
          GradientStop { position: 0; color: root.barBg }
          GradientStop { position: 1; color: Qt.rgba(root.barBg.r, root.barBg.g, root.barBg.b, 0) }
        }
      }
      Rectangle {
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        width: Style.space(14); height: lyricText.height
        visible: lyricText.overflow > 1 && lyricText.x > -lyricText.overflow + 1
        gradient: Gradient {
          orientation: Gradient.Horizontal
          GradientStop { position: 0; color: Qt.rgba(root.barBg.r, root.barBg.g, root.barBg.b, 0) }
          GradientStop { position: 1; color: root.barBg }
        }
      }

      Connections {
        target: root
        function onLyricLineChanged() { swap.restart() }
      }
    }

    // Sleep timer armed: a small moon.
    Text {
      visible: !!(root.svc && root.svc.sleepActive)
      anchors.verticalCenter: parent.verticalCenter
      text: "\u{F0594}"
      textFormat: Text.PlainText
      color: Qt.rgba(root.fg.r, root.fg.g, root.fg.b, 0.6)
      font.family: root.bar ? root.bar.fontFamily : Style.font.family
      font.pixelSize: Style.font.bodySmall
    }
  }

  // Swipe feedback, over the dimmed waves.
  Text {
    anchors.centerIn: parent
    visible: root.jumpText !== ""
    text: root.jumpText
    textFormat: Text.PlainText
    color: Color.accent
    font.family: root.bar ? root.bar.fontFamily : Style.font.family
    font.pixelSize: Style.font.bodySmall
    font.bold: true
  }

  MouseArea {
    anchors.fill: parent
    acceptedButtons: Qt.LeftButton | Qt.MiddleButton | Qt.RightButton
    cursorShape: Qt.PointingHandCursor
    onClicked: function(mouse) {
      if (!root.svc) return
      if (mouse.button === Qt.LeftButton) root.popupOpen = !root.popupOpen
      else if (mouse.button === Qt.RightButton) root.svc.cycleMode()
      else root.svc.togglePlaying()
    }
    onWheel: function(wheel) { root.handleWheel(wheel) }
  }

  // ------------------------------------------------------------- popup --
  PopupCard {
    id: popup
    anchorItem: root
    bar: root.bar
    owner: root
    open: root.popupOpen
    onOpenChanged: if (!open) root.popupOpen = false

    readonly property real wantedBody: Style.space(420)
    readonly property real bodyHeight: availableCardHeight > 0
      ? Math.min(wantedBody, availableCardHeight * 0.9 - verticalContentInset - controls.height - Style.space(8))
      : wantedBody

    contentWidth: popup.fittedContentWidth(Style.space(400))
    contentHeight: popup.fittedContentHeight(bodyHeight + Style.space(8) + controls.height)

    Item {
      anchors.fill: parent

      LyricsView {
        id: lyricsPage
        visible: !root.settingsOpen
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        height: popup.bodyHeight
        bar: root.bar
        service: root.svc
        active: root.popupOpen && !root.settingsOpen
      }

      SettingsPanel {
        visible: root.settingsOpen
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        height: popup.bodyHeight
        bar: root.bar
        service: root.svc
        reader: lyricsPage
      }

      PlayerControls {
        id: controls
        anchors.bottom: parent.bottom
        anchors.left: parent.left
        anchors.right: parent.right
        bar: root.bar
        service: root.svc
        settingsOpen: root.settingsOpen
        onSettingsToggled: root.settingsOpen = !root.settingsOpen
      }
    }
  }
}
