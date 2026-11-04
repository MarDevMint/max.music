import QtQuick
import Quickshell
import qs.Commons
import qs.Ui

// "Waves" tab of the max.music popup: every visualizer/bar option.
// All values live in the service (persisted to its own state file).
Item {
  id: root

  property QtObject bar: null
  property QtObject service: null
  property real maxPanelHeight: 0

  readonly property color foreground: bar ? bar.barForeground : Color.popups.text
  readonly property color accent: Color.accent
  readonly property color subtle: Qt.rgba(foreground.r, foreground.g, foreground.b, 0.55)
  readonly property int gap: Style.space(9)
  readonly property var svc: service

  // Two columns so it fits short screens (1366x768) without scrolling:
  // left = switches and sliders, right = option buttons.
  implicitWidth: Style.space(680)
  implicitHeight: maxPanelHeight > 0 ? Math.min(maxPanelHeight, body.implicitHeight) : body.implicitHeight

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

    Row {
      id: body
      width: parent.width
      spacing: Style.space(18)
      readonly property real colW: (width - spacing - Style.space(1)) / 2

      // ================================================ LEFT: switches/sliders
      Column {
        width: body.colW
        spacing: root.gap

        ToggleRow {
          label: "Visualizer"
          hint: root.svc && root.svc.saver ? "Paused by performance mode." : "Waves driven by cava."
          checked: !!(root.svc && root.svc.visualizerEnabled)
          onToggled: if (root.svc) root.svc.toggleVisualizer()
        }
        ToggleRow {
          label: "Performance mode"
          hint: "Battery saver: only the song title."
          checked: !!(root.svc && root.svc.batterySaver)
          onToggled: if (root.svc) root.svc.toggleSaver()
        }
        ToggleRow {
          label: "Hide title"
          hint: "Show a music glyph instead of the title."
          checked: !!(root.svc && root.svc.hideTitle)
          onToggled: root.set("hideTitle", !root.svc.hideTitle)
        }

        PanelSeparator { width: parent.width; foreground: root.foreground }

        Label { text: "SIZE IN THE BAR" }
        Row {
          width: parent.width
          spacing: Style.space(6)
          RowLabel { text: "Waves"; width: Style.space(48) }
          PanelSlider {
            bar: root.bar
            width: parent.width - Style.space(48) - Style.space(46) - Style.space(12)
            anchors.verticalCenter: parent.verticalCenter
            minimum: 40; maximum: 240; step: 4; integer: true
            value: root.svc ? root.svc.vizWidth : 84
            onMoved: function(v) { root.set("vizWidth", Math.round(v)) }
          }
          RowLabel { text: (root.svc ? root.svc.vizWidth : 84) + "px"; color: root.subtle; width: Style.space(46) }
        }
        Row {
          width: parent.width
          spacing: Style.space(6)
          RowLabel { text: "Lyrics"; width: Style.space(48) }
          PanelSlider {
            bar: root.bar
            width: parent.width - Style.space(48) - Style.space(46) - Style.space(12)
            anchors.verticalCenter: parent.verticalCenter
            minimum: 120; maximum: 600; step: 20; integer: true
            value: root.svc ? root.svc.lyricsWidth : 260
            onMoved: function(v) { root.set("lyricsWidth", Math.round(v)) }
          }
          RowLabel { text: (root.svc ? root.svc.lyricsWidth : 260) + "px"; color: root.subtle; width: Style.space(46) }
        }

        PanelSeparator { width: parent.width; foreground: root.foreground }

        ToggleRow {
          label: "Beatjump"
          hint: "Bounce on kicks and 808s."
          checked: !!(root.svc && root.svc.beatEnabled)
          onToggled: if (root.svc) root.svc.toggleBeat()
        }
        ToggleRow {
          label: "Lyric line in the bar"
          hint: "Line being sung (synced only)."
          checked: !!(root.svc && root.svc.lyricsEnabled)
          onToggled: if (root.svc) root.svc.toggleLyrics()
        }
        ToggleRow {
          label: "Album colors"
          hint: "Tint the waves with the cover's colour."
          checked: !!(root.svc && root.svc.albumColor)
          onToggled: root.set("albumColor", !root.svc.albumColor)
        }
        ToggleRow {
          label: "Pause when hidden"
          hint: "No drawing under fullscreen or lock."
          checked: !!(root.svc && root.svc.pauseWhenHidden)
          onToggled: root.set("pauseWhenHidden", !root.svc.pauseWhenHidden)
        }
        ToggleRow {
          label: "Performance when unplugged"
          hint: root.svc && root.svc.onBattery ? "On battery now." : "On AC power now."
          checked: !!(root.svc && root.svc.saverOnBattery)
          onToggled: root.set("saverOnBattery", !root.svc.saverOnBattery)
        }

        Row {
          spacing: Style.space(8)
          RowLabel { text: "Frame rate" }
          ButtonGroup {
            foreground: root.foreground
            accent: root.accent
            fontSize: Style.font.bodySmall
            options: [ { value: "30", label: "Eco \u00b7 30" }, { value: "60", label: "Smooth \u00b7 60" } ]
            value: String(root.svc ? root.svc.fpsCap : 30)
            onChanged: function(v) { root.set("fpsCap", Number(v)) }
          }
        }
      }

      // ================================================ RIGHT: option buttons
      Column {
        id: rightCol
        width: body.colW
        spacing: root.gap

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

        Label { text: "EFFECT" }
        ButtonGroup {
          foreground: root.foreground
          accent: root.accent
          fontSize: Style.font.bodySmall
          options: [
            { value: "wave", label: "Wave", tooltip: "Dual harmonic wave" },
            { value: "bars", label: "Bars", tooltip: "Mirrored equalizer" },
            { value: "dots", label: "Dots", tooltip: "Beads riding the spectrum" },
            { value: "particles", label: "Sparks", tooltip: "Flowing particles" }
          ]
          value: root.svc ? root.svc.mode : "wave"
          onChanged: function(v) { root.set("mode", v) }
        }
        ButtonGroup {
          foreground: root.foreground
          accent: root.accent
          fontSize: Style.font.bodySmall
          options: [
            { value: "pulse", label: "Pulse", tooltip: "Bass glow" },
            { value: "mirror", label: "Mirror", tooltip: "Filled symmetric spectrum" },
            { value: "aurora", label: "Aurora \u2726", tooltip: "Light curtains + beat shockwaves + treble sparkles" }
          ]
          value: root.svc ? root.svc.mode : "wave"
          onChanged: function(v) { root.set("mode", v) }
        }

        Label { text: "COLOR" }
        ButtonGroup {
          foreground: root.foreground
          accent: root.accent
          fontSize: Style.font.bodySmall
          options: [ { value: "accent", label: "Theme accent" }, { value: "text", label: "Bar text" } ]
          value: root.svc ? root.svc.colorMode : "accent"
          onChanged: function(v) { root.set("colorMode", v) }
        }

        Label { text: "BEAT SENSITIVITY"; visible: !!(root.svc && root.svc.beatEnabled) }
        ButtonGroup {
          visible: !!(root.svc && root.svc.beatEnabled)
          foreground: root.foreground
          accent: root.accent
          fontSize: Style.font.bodySmall
          options: [ { value: "soft", label: "Soft" }, { value: "normal", label: "Normal" }, { value: "hard", label: "Hard" } ]
          value: root.svc ? root.svc.beatSensitivity : "normal"
          onChanged: function(v) { root.set("beatSensitivity", v) }
        }

        Label { text: "ALBUM ART" }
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
}
