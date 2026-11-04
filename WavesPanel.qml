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
  readonly property int gap: Style.space(10)

  implicitWidth: Style.space(400)
  implicitHeight: maxPanelHeight > 0 ? Math.min(maxPanelHeight, body.implicitHeight) : body.implicitHeight

  function set(key, value) { if (service) service.set(key, value) }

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

      // --- on/off trigger -------------------------------------------------
      Toggle {
        width: parent.width
        label: "Visualizer"
        description: root.service && root.service.saver
          ? "Paused by battery saver."
          : "Animated waves driven by cava. Off shows the song title instead."
        foreground: root.foreground
        accent: root.accent
        checked: !!(root.service && root.service.visualizerEnabled)
        onClicked: if (root.service) root.service.toggleVisualizer()
      }

      // --- effect ---------------------------------------------------------
      Label { text: "EFFECT" }
      ButtonGroup {
        width: parent.width
        foreground: root.foreground
        accent: root.accent
        fontSize: Style.font.bodySmall
        options: [
          { value: "wave", label: "Wave", tooltip: "Dual harmonic wave" },
          { value: "bars", label: "Bars", tooltip: "Mirrored equalizer" },
          { value: "dots", label: "Dots", tooltip: "Beads riding the spectrum" },
          { value: "particles", label: "Sparks", tooltip: "Flowing particles" },
          { value: "pulse", label: "Pulse", tooltip: "Bass glow + spectrum line" },
          { value: "mirror", label: "Mirror", tooltip: "Filled symmetric spectrum" }
        ]
        value: root.service ? root.service.mode : "wave"
        onChanged: function(v) { root.set("mode", v) }
      }

      Label { text: "COLOR" }
      ButtonGroup {
        foreground: root.foreground
        accent: root.accent
        fontSize: Style.font.bodySmall
        options: [ { value: "accent", label: "Theme accent" }, { value: "text", label: "Bar text" } ]
        value: root.service ? root.service.colorMode : "accent"
        onChanged: function(v) { root.set("colorMode", v) }
      }

      // --- size -----------------------------------------------------------
      Label { text: "SIZE IN THE BAR" }
      Row {
        width: parent.width
        spacing: Style.space(8)
        RowLabel { text: "Waves"; width: Style.space(64) }
        PanelSlider {
          id: widthSlider
          bar: root.bar
          width: parent.width - Style.space(64) - Style.space(52) - Style.space(16)
          anchors.verticalCenter: parent.verticalCenter
          minimum: 40; maximum: 240; step: 4; integer: true
          value: root.service ? root.service.vizWidth : 84
          onMoved: function(v) { root.set("vizWidth", Math.round(v)) }
        }
        RowLabel { text: (root.service ? root.service.vizWidth : 84) + " px"; color: root.subtle; width: Style.space(52) }
      }
      Row {
        width: parent.width
        spacing: Style.space(8)
        RowLabel { text: "Lyrics"; width: Style.space(64) }
        PanelSlider {
          bar: root.bar
          width: parent.width - Style.space(64) - Style.space(52) - Style.space(16)
          anchors.verticalCenter: parent.verticalCenter
          minimum: 120; maximum: 600; step: 20; integer: true
          value: root.service ? root.service.lyricsWidth : 260
          onMoved: function(v) { root.set("lyricsWidth", Math.round(v)) }
        }
        RowLabel { text: (root.service ? root.service.lyricsWidth : 260) + " px"; color: root.subtle; width: Style.space(52) }
      }

      // --- beatjump -------------------------------------------------------
      Toggle {
        width: parent.width
        label: "Beatjump"
        description: "Waves bounce on kicks and 808 hits."
        foreground: root.foreground
        accent: root.accent
        checked: !!(root.service && root.service.beatEnabled)
        onClicked: if (root.service) root.service.toggleBeat()
      }
      Row {
        spacing: Style.space(8)
        visible: !!(root.service && root.service.beatEnabled)
        RowLabel { text: "Sensitivity" }
        ButtonGroup {
          foreground: root.foreground
          accent: root.accent
          fontSize: Style.font.bodySmall
          options: [ { value: "soft", label: "Soft" }, { value: "normal", label: "Normal" }, { value: "hard", label: "Hard" } ]
          value: root.service ? root.service.beatSensitivity : "normal"
          onChanged: function(v) { root.set("beatSensitivity", v) }
        }
      }

      PanelSeparator { width: parent.width; foreground: root.foreground }

      // --- bar layout -----------------------------------------------------
      Toggle {
        width: parent.width
        label: "Lyric line in the bar"
        description: "The line being sung, next to the waves (synced lyrics only)."
        foreground: root.foreground
        accent: root.accent
        checked: !!(root.service && root.service.lyricsEnabled)
        onClicked: if (root.service) root.service.toggleLyrics()
      }

      Label { text: "ALBUM ART" }
      ButtonGroup {
        foreground: root.foreground
        accent: root.accent
        fontSize: Style.font.bodySmall
        options: [ { value: "off", label: "Off" }, { value: "left", label: "Left of waves" }, { value: "right", label: "Right of waves" } ]
        value: root.service ? root.service.albumArt : "off"
        onChanged: function(v) { root.set("albumArt", v) }
      }

      Label { text: "POSITION IN THE BAR" }
      ButtonGroup {
        foreground: root.foreground
        accent: root.accent
        fontSize: Style.font.bodySmall
        options: [ { value: "left", label: "Left" }, { value: "center", label: "Center" }, { value: "right", label: "Right" } ]
        value: root.pendingSection || root.currentSection
        onChanged: function(v) { root.moveTo(v) }
      }

      PanelSeparator { width: parent.width; foreground: root.foreground }

      // --- performance ----------------------------------------------------
      Label { text: "PERFORMANCE" }
      Row {
        spacing: Style.space(8)
        RowLabel { text: "Frame rate" }
        ButtonGroup {
          foreground: root.foreground
          accent: root.accent
          fontSize: Style.font.bodySmall
          options: [ { value: "30", label: "Eco · 30" }, { value: "60", label: "Smooth · 60" } ]
          value: String(root.service ? root.service.fpsCap : 30)
          onChanged: function(v) { root.set("fpsCap", Number(v)) }
        }
      }
      Toggle {
        width: parent.width
        label: "Battery saver"
        description: "Stops cava, lyrics and artwork. The bar shows only the song title."
        foreground: root.foreground
        accent: root.accent
        checked: !!(root.service && root.service.batterySaver)
        onClicked: if (root.service) root.service.toggleSaver()
      }
      Toggle {
        width: parent.width
        label: "Battery saver when unplugged"
        description: root.service && root.service.onBattery ? "On battery now." : "On AC power now."
        foreground: root.foreground
        accent: root.accent
        checked: !!(root.service && root.service.saverOnBattery)
        onClicked: if (root.service) root.set("saverOnBattery", !root.service.saverOnBattery)
      }
    }
  }
}
