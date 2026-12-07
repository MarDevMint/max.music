import QtQuick
import QtQuick.Controls
import Quickshell
import Quickshell.Io
import qs.Commons
import qs.Ui
import "Lyrics.js" as Model

// Lyrics reader, the main view of the max.music popup. Ported unchanged in spirit from
// crmne/omarchy-lyrics (MIT, Carmine Paolino) — see CREDITS.md.
//
// Contents of the bar popup. Everything network-facing lives in Service.qml;
// this file only renders what the service has already loaded.
//
// Title on top, the lyrics fill the rest. Timing and text size are in settings.
Item {
  id: root

  property QtObject bar: null
  property QtObject service: null
  property bool active: false

  readonly property string lookupState: service ? service.lookupState : "idle"
  readonly property bool ready: lookupState === "ready"
  readonly property bool hasSynced: !!(service && service.hasSynced)
  readonly property var lines: {
    if (!service || !ready) return []
    return hasSynced ? service.syncedLines : service.plainLines
  }
  readonly property int activeIndex: hasSynced && service ? service.activeIndex : -1
  readonly property real position: service ? service.position : 0
  readonly property real trackLength: service ? service.trackLength : 0

  // A local file the service has vetted (see Artwork.qml), never the
  // player's URL itself: only art on disk or over https is considered, and
  // remote art is downloaded with a size limit before Qt sees it.
  readonly property string coverSource: root.service ? String(root.service.artSource || "") : ""

  readonly property color foreground: bar ? bar.barForeground : Color.popups.text
  readonly property color accent: Color.accent
  readonly property color subtle: Qt.rgba(foreground.r, foreground.g, foreground.b, 0.45)

  // Reading preferences outlive the popup, and there is no shell API to write
  // back into a widget's shell.json entry, so they get their own state file.
  // Auto by default: the size follows the shell's own font scale and the room
  // the panel has. Touching the size buttons pins it until Auto is pressed.
  property bool fontSizeAuto: true
  property int manualFontSize: 15
  property bool preferencesLoaded: false
  // Keeping the sung line in view, until the reader scrolls somewhere else.
  property bool following: true

  readonly property int minFontSize: 11
  readonly property int maxFontSize: 30

  // Anchored on the shell's body size, so a bigger `font` base in shell.json
  // carries through here rather than being second-guessed. Growth with the
  // panel is damped: twice the width does not want twice the type, only enough
  // of a step to read it from further away.
  readonly property int autoFontSize: {
    var base = Style.font.body * 1.25
    var compact = Style.space(420)
    var growth = width > 0 && compact > 0 ? Math.max(1, width / compact) : 1
    var wanted = base * (1 + 0.7 * (growth - 1))
    return Math.round(Math.max(minFontSize, Math.min(maxFontSize, wanted)))
  }
  readonly property int fontSize: fontSizeAuto ? autoFontSize : manualFontSize
  readonly property int gap: Style.space(8)
  function applyPreferences(raw) {
    try {
      var stored = JSON.parse(String(raw || "{}"))
      if (stored.fontSize) manualFontSize = Math.max(minFontSize, Math.min(maxFontSize, Number(stored.fontSize)))
      // Files written before Auto existed only ever hold the default size, so
      // they should not be read as somebody having pinned it.
      if (stored.fontSizeAuto !== undefined) fontSizeAuto = stored.fontSizeAuto === true
    } catch (error) {
      // A corrupt state file just means defaults.
    }
    preferencesLoaded = true
  }

  function savePreferences() {
    if (!preferencesLoaded) return
    preferencesFile.setText(JSON.stringify({
      fontSize: manualFontSize,
      fontSizeAuto: fontSizeAuto
    }, null, 2) + "\n")
  }

  function setFontSize(size) {
    var next = Math.max(minFontSize, Math.min(maxFontSize, Math.round(size)))
    // Stepping the size is what pins it; the button reads from whatever is on
    // screen now, so the first press nudges the automatic size rather than
    // jumping back to some size chosen ages ago.
    manualFontSize = next
    fontSizeAuto = false
    savePreferences()
  }

  function useAutoFontSize() {
    if (fontSizeAuto) return
    fontSizeAuto = true
    savePreferences()
  }

  function nudgeOffset(delta) {
    if (!service) return
    service.offset = Math.round((service.offset + delta) * 10) / 10
    savePreferences()
  }

  function scrollToActive() {
    if (!following || !ready || !lines.length) return
    if (hasSynced) {
      if (activeIndex >= 0 && activeIndex < lines.length) {
        lyricsList.positionViewAtIndex(activeIndex, ListView.Center)
      } else {
        // Before the first line there is nothing to highlight, and the song is
        // in its intro. Without this the view stays wherever it was left, so
        // replaying a finished track sat at the end of the words.
        lyricsList.positionViewAtBeginning()
      }
      return
    }
    // Plain lyrics carry no timestamps, so how far through the track we are is
    // the only guide to which part of the words is being sung.
    var span = Math.max(0, lyricsList.contentHeight - lyricsList.height)
    lyricsList.contentY = span * Model.progressFraction(position, trackLength)
  }

  FileView {
    id: preferencesFile
    path: Quickshell.env("HOME") + "/.local/state/max-music/lyrics-view.json"
    printErrors: false
    onLoaded: root.applyPreferences(text())
    onLoadFailed: root.preferencesLoaded = true
  }

  onActiveIndexChanged: scrollToActive()

  // Changing the type size or the panel size reflows every line, so wherever
  // the sung line had been is no longer where it is. Qt.callLater both waits
  // for the new layout and collapses the two into a single scroll.
  onFontSizeChanged: Qt.callLater(scrollToActive)
  onActiveChanged: {
    if (!active) return
    // Coming back to an open panel should land on the line being sung.
    following = true
    Qt.callLater(scrollToActive)
  }

  Connections {
    target: root.service
    function onRecordChanged() {
      root.following = true
      lyricsList.contentY = 0
      Qt.callLater(root.scrollToActive)
    }

    // Synced lyrics move on the active line; plain ones have only the clock.
    function onPositionChanged() {
      if (!root.hasSynced) root.scrollToActive()
    }
  }

  // --- header, pinned to the top -------------------------------------------

  Column {
    id: chrome
    anchors.top: parent.top
    anchors.left: parent.left
    anchors.right: parent.right
    spacing: root.gap

    Item {
      width: parent.width
      height: Math.max(albumArt.height, heading.implicitHeight)

      // Whatever cover the player is offering. Hidden rather than left as an
      // empty square when a track has none, or while it is still loading.
      Rectangle {
        id: albumArt
        anchors.left: parent.left
        anchors.verticalCenter: parent.verticalCenter
        width: visible ? Style.space(42) : 0
        height: Style.space(42)
        radius: Style.space(6)
        clip: true
        visible: cover.status === Image.Ready
        color: Qt.rgba(root.foreground.r, root.foreground.g, root.foreground.b, 0.08)

        Image {
          id: cover
          anchors.fill: parent
          source: root.coverSource
          fillMode: Image.PreserveAspectCrop
          asynchronous: true
          sourceSize.width: 128
          sourceSize.height: 128
        }
      }

      Column {
        id: heading
        anchors.left: albumArt.visible ? albumArt.right : parent.left
        anchors.leftMargin: albumArt.visible ? Style.space(10) : 0
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        spacing: Style.space(2)

        Text {
          textFormat: Text.PlainText
          width: parent.width
          text: root.service && root.service.title ? root.service.title : "Nothing playing"
          color: root.foreground
          font.family: Style.font.family
          font.pixelSize: Style.font.body
          font.bold: true
          elide: Text.ElideRight
        }

        Text {
          textFormat: Text.PlainText
          width: parent.width
          text: root.service ? root.service.artist : ""
          color: root.subtle
          font.family: Style.font.family
          font.pixelSize: Style.font.caption
          elide: Text.ElideRight
          visible: text !== ""
        }
      }

    }

    PanelSeparator {
      width: parent.width
      foreground: root.foreground
    }
  }

  // --- the lyrics, filling everything below the header --------------------

  ListView {
    id: lyricsList
    anchors.top: chrome.bottom
    anchors.bottom: parent.bottom
    anchors.left: parent.left
    anchors.right: parent.right
    anchors.topMargin: root.gap
    anchors.bottomMargin: root.gap
    visible: root.ready
    clip: true
    model: root.lines
    boundsBehavior: Flickable.StopAtBounds
    cacheBuffer: Math.max(0, Math.round(height))

    // Scrolling by hand means the reader wants to look elsewhere; following
    // resumes on the button, or when the track changes.
    onMovementStarted: root.following = false

    // Long lyrics run past the panel; a bar makes that visible.
    // Gated on real overflow: AsNeeded compares height to contentHeight, and
    // when they match the ratio rounds to just under 1, leaving a full-length
    // handle that cannot move.
    ScrollBar.vertical: ScrollBar {
      id: lyricsVBar
      policy: lyricsList.contentHeight > lyricsList.height + 1
        ? ScrollBar.AsNeeded : ScrollBar.AlwaysOff
      contentItem: Rectangle {
        implicitWidth: Style.space(4)
        radius: width / 2
        color: Qt.rgba(root.foreground.r, root.foreground.g, root.foreground.b,
                       lyricsVBar.pressed ? 0.55 : 0.28)
      }
    }

    delegate: Item {
      id: lineItem
      required property var modelData
      required property int index

      readonly property bool synced: root.hasSynced
      // Synced entries are {time, text}; plain lyrics are bare strings.
      readonly property string lineText: synced ? String(modelData.text || "") : String(modelData || "")
      readonly property bool current: synced && index === root.activeIndex

      width: ListView.view.width
      height: Math.max(root.fontSize * 0.9, lineLabel.implicitHeight) + Style.space(6)

      Text {
        textFormat: Text.PlainText
        id: lineLabel
        width: parent.width - Style.space(4)
        anchors.left: parent.left
        anchors.verticalCenter: parent.verticalCenter
        text: lineItem.lineText
        color: lineItem.current ? root.accent : root.subtle
        font.family: Style.font.family
        font.pixelSize: root.fontSize
        font.bold: lineItem.current
        wrapMode: Text.WordWrap

        Behavior on color {
          ColorAnimation { duration: 220 }
        }
      }

      MouseArea {
        anchors.fill: parent
        enabled: lineItem.synced && !!(root.service && root.service.activePlayer)
        cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
        // Timestamps are only worth having if they can take you there.
        onClicked: if (root.service) root.service.seekTo(lineItem.modelData.time)
      }
    }
  }

  // Only offered after the reader scrolled away from the sung line.
  Button {
    anchors.horizontalCenter: lyricsList.horizontalCenter
    anchors.bottom: lyricsList.bottom
    visible: root.ready && !root.following
    text: "Follow the song"
    bordered: true
    foreground: root.foreground
    accent: root.accent
    fontSize: Style.font.caption
    onClicked: { root.following = true; root.scrollToActive() }
  }

  // --- everything that is not loaded lyrics --------------------------------

  Item {
    anchors.fill: lyricsList
    visible: !root.ready

    Text {
      textFormat: Text.PlainText
      anchors.centerIn: parent
      width: parent.width
      horizontalAlignment: Text.AlignHCenter
      color: root.subtle
      font.family: Style.font.family
      font.pixelSize: Style.font.body
      wrapMode: Text.WordWrap
      text: {
        switch (root.lookupState) {
        case "idle": return "Play something and its lyrics show up here."
        case "searching": return "Looking for lyrics…"
        case "empty": return root.service && root.service.instrumental
          ? "This one is instrumental."
          : "No lyrics found for this one."
        case "error": return root.service ? root.service.errorText : "Something went wrong."
        }
        return ""
      }
    }
  }

  Button {
    anchors.horizontalCenter: lyricsList.horizontalCenter
    anchors.bottom: lyricsList.bottom
    visible: !!(root.service && root.service.hasMedia) && (root.lookupState === "empty" || root.lookupState === "error")
    text: "Try again"
    bordered: true
    foreground: root.foreground
    accent: root.accent
    fontSize: Style.font.caption
    onClicked: root.service.refresh()
  }
}
