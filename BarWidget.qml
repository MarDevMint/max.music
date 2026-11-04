import QtQuick
import Quickshell
import qs.Ui
import qs.Commons

// max.music bar widget.
//   left click   : open the panel (Waves / Lyrics tabs)
//   right click  : next effect
//   middle click : play / pause
//   scroll       : next / previous track
//
// Battery saver (manual or automatic when unplugged): no cava, no lyrics, no
// artwork — the bar shows only the song title.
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
  readonly property bool saver: !!(svc && svc.saver)
  readonly property bool demo: !!(svc && svc.demoUntil > 0)
  readonly property bool showViz: (!!(svc && svc.visualizerEnabled) && !saver) || demo
  // Title-only placeholder: battery saver, or the visualizer switched off.
  readonly property bool titleOnly: saver || !showViz
  readonly property string lyricLine: svc && svc.inlineLyrics && !vertical ? svc.currentLine : ""
  readonly property bool hideTitle: !!(svc && svc.hideTitle)
  readonly property string artPos: svc && !saver ? svc.albumArt : "off"
  readonly property bool artReady: artPos !== "off" && cover.status === Image.Ready

  readonly property color fg: bar ? bar.barForeground : Color.foreground
  readonly property color barBg: bar && bar.barBackground !== undefined ? bar.barBackground : (bar && bar.background !== undefined ? bar.background : Color.background)
  readonly property color baseColor: svc && svc.colorMode === "text" ? fg : Color.accent
  readonly property color waveColor: svc && svc.albumColor && svc.artColorValid
    ? readable(svc.artColor, barBg) : baseColor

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
  property string tab: "waves"
  function close() { popupOpen = false }

  onPopupOpenChanged: syncPanel()
  onTabChanged: syncPanel()
  onSvcChanged: syncPanel()
  function syncPanel() {
    if (!svc) return
    svc.panelOpen = popupOpen
    svc.lyricsTabOpen = popupOpen && tab === "lyrics"
  }
  Component.onDestruction: if (svc) { svc.panelOpen = false; svc.lyricsTabOpen = false }

  Connections {
    target: root.svc
    function onPanelRequested(t) {
      if (t === "") { root.popupOpen = false; return }
      root.tab = t
      root.popupOpen = true
    }
  }

  visible: hasMedia || demo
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

    // Placeholder glyph when the title is hidden.
    Text {
      visible: root.titleOnly && root.hideTitle
      anchors.verticalCenter: parent.verticalCenter
      text: "\u{F075A}"
      textFormat: Text.PlainText
      color: root.isPlaying ? Color.accent : Qt.rgba(root.fg.r, root.fg.g, root.fg.b, 0.55)
      font.family: root.bar ? root.bar.fontFamily : Style.font.family
      font.pixelSize: Style.font.body
    }

    // Placeholder: just the song title (never the artist).
    Text {
      visible: root.titleOnly && !root.hideTitle
      anchors.verticalCenter: parent.verticalCenter
      width: Math.min(implicitWidth, root.svc ? root.svc.lyricsWidth : 260)
      text: root.svc ? root.svc.title : ""
      textFormat: Text.PlainText
      elide: Text.ElideRight
      color: root.isPlaying ? root.fg : Qt.rgba(root.fg.r, root.fg.g, root.fg.b, 0.55)
      font.family: root.bar ? root.bar.fontFamily : Style.font.family
      font.pixelSize: Style.font.bodySmall
    }

    // Current lyric line; slides open/closed and cross-fades between lines.
    Item {
      id: lyricsClip
      visible: width > 0
      anchors.verticalCenter: parent.verticalCenter
      height: root.barSize
      clip: true
      readonly property int maxW: root.svc ? root.svc.lyricsWidth : 260
      width: root.lyricLine !== "" && !root.titleOnly ? Math.min(maxW, lyricText.implicitWidth) : 0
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
    onWheel: function(wheel) {
      if (!root.svc) return
      if (wheel.angleDelta.y < 0) root.svc.next()
      else root.svc.previous()
    }
  }

  // ------------------------------------------------------------- popup --
  PopupCard {
    id: popup
    anchorItem: root
    bar: root.bar
    owner: root
    open: root.popupOpen
    onOpenChanged: if (!open) root.popupOpen = false

    readonly property real maxBody: popup.availableCardHeight > 0
      ? popup.availableCardHeight * 0.85 - popup.verticalContentInset - tabs.height - Style.space(10)
      : 0
    readonly property Item page: root.tab === "lyrics" ? lyricsPage : wavesPage

    contentWidth: popup.fittedContentWidth(
      root.tab === "lyrics"
        ? (lyricsPage.expanded && popup.screenW > 0 ? popup.screenW * 0.30 : Style.space(420))
        : wavesPage.implicitWidth)
    contentHeight: popup.fittedContentHeight(tabs.height + Style.space(10) + page.implicitHeight)

    Item {
      anchors.fill: parent

      ButtonGroup {
        id: tabs
        anchors.top: parent.top
        anchors.left: parent.left
        foreground: root.fg
        accent: Color.accent
        options: [
          { value: "waves", label: "Waves", icon: "\u{F147D}" },
          { value: "lyrics", label: "Lyrics", icon: "\u{F0370}" }
        ]
        value: root.tab
        onChanged: function(v) { root.tab = v }
      }

      WavesPanel {
        id: wavesPage
        visible: root.tab === "waves"
        anchors.top: tabs.bottom
        anchors.topMargin: Style.space(10)
        anchors.left: parent.left
        anchors.right: parent.right
        height: implicitHeight
        bar: root.bar
        service: root.svc
        maxPanelHeight: popup.maxBody
      }

      LyricsView {
        id: lyricsPage
        visible: root.tab === "lyrics"
        anchors.top: tabs.bottom
        anchors.topMargin: Style.space(10)
        anchors.left: parent.left
        anchors.right: parent.right
        height: implicitHeight
        bar: root.bar
        service: root.svc
        active: root.popupOpen && root.tab === "lyrics"
        maxPanelHeight: popup.maxBody
      }
    }
  }
}
