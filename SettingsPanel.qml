import QtQuick
import Quickshell
import qs.Commons
import qs.Ui

// Settings view of the max.music popup (gear, bottom right). One column.
// All values live in the service (persisted to its own state file).
Item {
  id: root

  property QtObject bar: null
  property QtObject service: null
  property Item reader: null   // LyricsView: text size and timing

  readonly property color foreground: bar ? bar.barForeground : Color.popups.text
  readonly property color accent: Color.accent
  readonly property color subtle: Qt.rgba(foreground.r, foreground.g, foreground.b, 0.55)
  readonly property int gap: Style.space(9)
  readonly property var svc: service

  function set(key, value) { if (svc) svc.set(key, value) }

  // Which bar section the widget currently sits in.
  readonly property string currentSection: {
    var cfg = bar && bar.shell ? bar.shell.barConfig : null
    var layout = cfg ? (cfg.layout || (cfg.bar && cfg.bar.layout)) : null
    if (!layout) return ""
    var sections = ["left", "center", "right"]
    for (var s = 0; s < sections.length; s++) {
      var list = layout[sections[s]] || []
      for (var i = 0; i < list.length; i++) {
        var id = list[i] && typeof list[i] === "object" ? String(list[i].id || "") : String(list[i] || "")
        if (id === "max.music") return sections[s]
      }
    }
    return ""
  }
  property string pendingSection: ""

  function moveTo(section) {
    if (!bar || section === currentSection) return
    pendingSection = section
    bar.run("omarchy bar move max.music --section " + section)
  }

  component Label: Text {
    textFormat: Text.PlainText
    color: root.subtle
    font.family: Style.font.family
    font.pixelSize: Style.font.caption
    font.bold: true
  }

  component RowLabel: Text {
    textFormat: Text.PlainText
    color: root.foreground
    font.family: Style.font.family
    font.pixelSize: Style.font.bodySmall
    anchors.verticalCenter: parent ? parent.verticalCenter : undefined
  }

  // Compact on/off row: title + hint on the left, switch on the right.
  component ToggleRow: Item {
    id: tr
    property string label: ""
    property string hint: ""
    property bool checked: false
    signal toggled()
    width: parent ? parent.width : 0
    height: Math.max(sw.implicitHeight, texts.implicitHeight) + Style.space(4)

    Column {
      id: texts
      anchors.left: parent.left
      anchors.right: sw.left
      anchors.rightMargin: Style.space(10)
      anchors.verticalCenter: parent.verticalCenter
      spacing: 1
      Text {
        textFormat: Text.PlainText
        width: parent.width
        text: tr.label
        color: root.foreground
        font.family: Style.font.family
        font.pixelSize: Style.font.body
        font.bold: true
        elide: Text.ElideRight
      }
      Text {
        textFormat: Text.PlainText
        width: parent.width
        visible: text !== ""
        text: tr.hint
        color: root.subtle
        font.family: Style.font.family
        font.pixelSize: Style.font.caption
        wrapMode: Text.WordWrap
      }
    }

    ToggleSwitch {
      id: sw
      anchors.right: parent.right
      anchors.verticalCenter: parent.verticalCenter
      cursorRing: false
      foreground: root.foreground
      accent: root.accent
      checked: tr.checked
      onToggled: tr.toggled()
    }
  }

  Flickable {
    anchors.fill: parent
    contentHeight: body.implicitHeight
    clip: true
    boundsBehavior: Flickable.StopAtBounds
    interactive: contentHeight > height

    Column {
      id: body
      width: parent.width
      spacing: root.gap

      Label { text: "BAR SHOWS" }
      ButtonGroup {
        foreground: root.foreground
        accent: root.accent
        fontSize: Style.font.bodySmall
        options: [ { value: "waves", label: "Waves" }, { value: "lyrics", label: "Lyrics" }, { value: "both", label: "Both" } ]
        value: root.svc ? root.svc.barView : "both"
        onChanged: function(v) { root.set("barView", v) }
      }

      PanelSeparator { width: parent.width; foreground: root.foreground }
      ToggleRow {
        label: "Invert swipe"
        hint: root.svc && root.svc.swipeInvert
          ? "Right goes back 10 s, left goes forward."
          : "Left goes back 10 s, right goes forward."
        checked: !!(root.svc && root.svc.swipeInvert)
        onToggled: root.set("swipeInvert", !root.svc.swipeInvert)
      }

      PanelSeparator { width: parent.width; foreground: root.foreground }
      Label { text: "LYRICS" }
      Row {
        spacing: Style.space(6)
        RowLabel { text: "Text size"; width: Style.space(90) }
        PanelActionButton {
          iconText: "\u{F09F3}"; foreground: root.foreground
          onClicked: if (root.reader) root.reader.setFontSize(root.reader.fontSize - 1)
        }
        PanelActionButton {
          iconText: "\u{F09F4}"; foreground: root.foreground
          onClicked: if (root.reader) root.reader.setFontSize(root.reader.fontSize + 1)
        }
        PanelActionButton {
          iconText: "\u{F0068}"; tooltipText: "Automatic size"
          foreground: root.reader && root.reader.fontSizeAuto ? root.accent : root.foreground
          onClicked: if (root.reader) root.reader.useAutoFontSize()
        }
      }
      Row {
        spacing: Style.space(6)
        RowLabel { text: "Timing"; width: Style.space(90) }
        PanelActionButton {
          iconText: "\u{F0374}"; tooltipText: "Lyrics run early"; foreground: root.foreground
          onClicked: if (root.reader) root.reader.nudgeOffset(-0.5)
        }
        PanelActionButton {
          iconText: "\u{F0415}"; tooltipText: "Lyrics run late"; foreground: root.foreground
          onClicked: if (root.reader) root.reader.nudgeOffset(0.5)
        }
        RowLabel {
          color: root.subtle
          text: {
            var v = root.svc ? root.svc.offset : 0
            return v ? (v > 0 ? "+" : "") + v.toFixed(1) + "s" : "in time"
          }
        }
      }
      Row {
        visible: !!(root.svc && root.svc.inlineLyrics)
        width: parent.width
        spacing: Style.space(6)
        RowLabel { text: "Line width"; width: Style.space(90) }
        PanelSlider {
          bar: root.bar
          width: parent.width - Style.space(90) - Style.space(46) - Style.space(12)
          anchors.verticalCenter: parent.verticalCenter
          minimum: 120; maximum: 600; step: 20; integer: true
          value: root.svc ? root.svc.lyricsWidth : 260
          onMoved: function(v) { root.set("lyricsWidth", Math.round(v)) }
        }
        RowLabel { text: (root.svc ? root.svc.lyricsWidth : 260) + "px"; color: root.subtle; width: Style.space(46) }
      }

      PanelSeparator { width: parent.width; foreground: root.foreground }
      Label { text: "VISUALIZER" }
      Flow {
        width: parent.width
        spacing: Style.space(6)
        Repeater {
          model: [ { value: "wave", label: "Wave" }, { value: "bars", label: "Bars" }, { value: "dots", label: "Dots" },
            { value: "particles", label: "Sparks" }, { value: "pulse", label: "Pulse" }, { value: "mirror", label: "Mirror" },
            { value: "aurora", label: "Aurora" } ]
          Button {
            required property var modelData
            text: modelData.label
            selected: !!root.svc && root.svc.mode === modelData.value
            bordered: true
            foreground: root.foreground
            accent: root.accent
            fontSize: Style.font.bodySmall
            onClicked: root.set("mode", modelData.value)
          }
        }
      }
      Row {
        width: parent.width
        spacing: Style.space(6)
        RowLabel { text: "Width"; width: Style.space(90) }
        PanelSlider {
          bar: root.bar
          width: parent.width - Style.space(90) - Style.space(46) - Style.space(12)
          anchors.verticalCenter: parent.verticalCenter
          minimum: 40; maximum: 240; step: 4; integer: true
          value: root.svc ? root.svc.vizWidth : 84
          onMoved: function(v) { root.set("vizWidth", Math.round(v)) }
        }
        RowLabel { text: (root.svc ? root.svc.vizWidth : 84) + "px"; color: root.subtle; width: Style.space(46) }
      }
      ToggleRow {
        label: "Album colors"
        checked: !!(root.svc && root.svc.albumColor)
        onToggled: root.set("albumColor", !root.svc.albumColor)
      }
      ToggleRow {
        label: "Beatjump"
        checked: !!(root.svc && root.svc.beatEnabled)
        onToggled: if (root.svc) root.svc.toggleBeat()
      }
      ButtonGroup {
        visible: !!(root.svc && root.svc.beatEnabled)
        foreground: root.foreground
        accent: root.accent
        fontSize: Style.font.bodySmall
        options: [ { value: "soft", label: "Soft" }, { value: "normal", label: "Normal" }, { value: "hard", label: "Hard" } ]
        value: root.svc ? root.svc.beatSensitivity : "normal"
        onChanged: function(v) { root.set("beatSensitivity", v) }
      }
      Row {
        spacing: Style.space(8)
        RowLabel { text: "Frame rate"; width: Style.space(90) }
      ButtonGroup {
        foreground: root.foreground
        accent: root.accent
        fontSize: Style.font.bodySmall
        options: [ { value: "30", label: "30 fps" }, { value: "60", label: "60 fps" } ]
        value: String(root.svc ? root.svc.fpsCap : 30)
        onChanged: function(v) { root.set("fpsCap", Number(v)) }
      }
      }

      PanelSeparator { width: parent.width; foreground: root.foreground }
      Label { text: "ALBUM ART IN THE BAR" }
      ButtonGroup {
        foreground: root.foreground
        accent: root.accent
        fontSize: Style.font.bodySmall
        options: [ { value: "off", label: "Off" }, { value: "left", label: "Left" }, { value: "right", label: "Right" } ]
        value: root.svc ? root.svc.albumArt : "off"
        onChanged: function(v) { root.set("albumArt", v) }
      }
      Label { text: "BAR POSITION" }
      ButtonGroup {
        foreground: root.foreground
        accent: root.accent
        fontSize: Style.font.bodySmall
        options: [ { value: "left", label: "Left" }, { value: "center", label: "Center" }, { value: "right", label: "Right" } ]
        value: root.pendingSection || root.currentSection
        onChanged: function(v) { root.moveTo(v) }
      }
        Label { text: "SOURCE" }
        Flow {
          width: parent.width
          spacing: Style.space(6)
          Repeater {
            model: root.svc ? root.svc.availableSources : []
            Button {
              required property var modelData
              text: modelData.label
              selected: !!root.svc && root.svc.source === modelData.value
              bordered: true
              foreground: root.foreground
              accent: root.accent
              fontSize: Style.font.bodySmall
              tooltipText: modelData.value === "auto"
                ? "Follow whatever is playing"
                : "Stick to " + modelData.label + " only"
              onClicked: root.set("source", modelData.value)
            }
          }
        }
        Text {
          textFormat: Text.PlainText
          width: parent.width
          text: root.svc ? "Now: " + root.svc.sourceStatus : ""
          color: root.subtle
          font.family: Style.font.family
          font.pixelSize: Style.font.caption
          elide: Text.ElideRight
        }

        Label { text: "SLEEP TIMER" }
        ButtonGroup {
          foreground: root.foreground
          accent: root.accent
          fontSize: Style.font.bodySmall
          options: [
            { value: "off", label: "Off" },
            { value: "15", label: "15m" },
            { value: "30", label: "30m" },
            { value: "60", label: "1h" },
            { value: "end", label: "End of song", tooltip: "Pause when this track ends" }
          ]
          value: root.svc ? root.svc.sleepChoice : "off"
          onChanged: function(v) {
            if (!root.svc) return
            if (v === "end") root.svc.setSleepEndOfTrack()
            else root.svc.setSleep(v === "off" ? 0 : Number(v))
          }
        }
        Text {
          visible: !!(root.svc && root.svc.sleepActive)
          textFormat: Text.PlainText
          text: {
            if (!root.svc) return ""
            if (root.svc.sleepEndOfTrack) return "Pausing at the end of this song, with a 20 s fade."
            var t = Math.ceil(root.svc.sleepRemaining / 1000)
            var m = Math.floor(t / 60), sec = t % 60
            return "Pausing in " + m + ":" + (sec < 10 ? "0" : "") + sec + " · fades out the last 20 s"
          }
          color: root.accent
          font.family: Style.font.family
          font.pixelSize: Style.font.caption
        }
    }
  }
}
