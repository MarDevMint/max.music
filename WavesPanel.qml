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

  implicitWidth: Style.space(400)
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

    Column {
      id: body
      width: parent.width
      spacing: root.gap

      // --- main switches --------------------------------------------------
      ToggleRow {
        label: "Visualizer"
        hint: root.svc && root.svc.saver ? "Paused by performance mode." : "Animated waves driven by cava."
        checked: !!(root.svc && root.svc.visualizerEnabled)
        onToggled: if (root.svc) root.svc.toggleVisualizer()
      }
      ToggleRow {
        label: "Performance mode"
        hint: "Battery saver: stops cava, lyrics and artwork. Shows only the song title."
        checked: !!(root.svc && root.svc.batterySaver)
        onToggled: if (root.svc) root.svc.toggleSaver()
      }
      ToggleRow {
        label: "Hide title"
        hint: "When only the title would show, show a small music glyph instead."
        checked: !!(root.svc && root.svc.hideTitle)
        onToggled: root.set("hideTitle", !root.svc.hideTitle)
      }

      PanelSeparator { width: parent.width; foreground: root.foreground }

      // --- source ---------------------------------------------------------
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

      PanelSeparator { width: parent.width; foreground: root.foreground }

      // --- effect ---------------------------------------------------------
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
          { value: "aurora", label: "Aurora ✦", tooltip: "Light curtains + beat shockwaves + treble sparkles" },
          { value: "neon", label: "Neon ✦", tooltip: "Glowing tube, flashes on every beat" }
        ]
        value: root.svc ? root.svc.mode : "wave"
        onChanged: function(v) { root.set("mode", v) }
      }

      Row {
        spacing: Style.space(8)
        RowLabel { text: "Color" }
        ButtonGroup {
          foreground: root.foreground
          accent: root.accent
          fontSize: Style.font.bodySmall
          options: [ { value: "accent", label: "Theme accent" }, { value: "text", label: "Bar text" } ]
          value: root.svc ? root.svc.colorMode : "accent"
          onChanged: function(v) { root.set("colorMode", v) }
        }
      }

      // --- size -----------------------------------------------------------
      Label { text: "SIZE IN THE BAR" }
      Row {
        width: parent.width
        spacing: Style.space(8)
        RowLabel { text: "Waves"; width: Style.space(56) }
        PanelSlider {
          bar: root.bar
          width: parent.width - Style.space(56) - Style.space(52) - Style.space(16)
          anchors.verticalCenter: parent.verticalCenter
          minimum: 40; maximum: 240; step: 4; integer: true
          value: root.svc ? root.svc.vizWidth : 84
          onMoved: function(v) { root.set("vizWidth", Math.round(v)) }
        }
        RowLabel { text: (root.svc ? root.svc.vizWidth : 84) + " px"; color: root.subtle; width: Style.space(52) }
      }
      Row {
        width: parent.width
        spacing: Style.space(8)
        RowLabel { text: "Lyrics"; width: Style.space(56) }
        PanelSlider {
          bar: root.bar
          width: parent.width - Style.space(56) - Style.space(52) - Style.space(16)
          anchors.verticalCenter: parent.verticalCenter
          minimum: 120; maximum: 600; step: 20; integer: true
          value: root.svc ? root.svc.lyricsWidth : 260
          onMoved: function(v) { root.set("lyricsWidth", Math.round(v)) }
        }
        RowLabel { text: (root.svc ? root.svc.lyricsWidth : 260) + " px"; color: root.subtle; width: Style.space(52) }
      }

      PanelSeparator { width: parent.width; foreground: root.foreground }

      // --- beatjump -------------------------------------------------------
      ToggleRow {
        label: "Beatjump"
        hint: "Waves bounce on kicks and 808 hits."
        checked: !!(root.svc && root.svc.beatEnabled)
        onToggled: if (root.svc) root.svc.toggleBeat()
      }
      Row {
        spacing: Style.space(8)
        visible: !!(root.svc && root.svc.beatEnabled)
        RowLabel { text: "Sensitivity" }
        ButtonGroup {
          foreground: root.foreground
          accent: root.accent
          fontSize: Style.font.bodySmall
          options: [ { value: "soft", label: "Soft" }, { value: "normal", label: "Normal" }, { value: "hard", label: "Hard" } ]
          value: root.svc ? root.svc.beatSensitivity : "normal"
          onChanged: function(v) { root.set("beatSensitivity", v) }
        }
      }

      PanelSeparator { width: parent.width; foreground: root.foreground }

      // --- bar layout -----------------------------------------------------
      ToggleRow {
        label: "Lyric line in the bar"
        hint: "The line being sung, next to the waves (synced lyrics only)."
        checked: !!(root.svc && root.svc.lyricsEnabled)
        onToggled: if (root.svc) root.svc.toggleLyrics()
      }
      Row {
        spacing: Style.space(8)
        RowLabel { text: "Album art" }
        ButtonGroup {
          foreground: root.foreground
          accent: root.accent
          fontSize: Style.font.bodySmall
          options: [ { value: "off", label: "Off" }, { value: "left", label: "Left" }, { value: "right", label: "Right" } ]
          value: root.svc ? root.svc.albumArt : "off"
          onChanged: function(v) { root.set("albumArt", v) }
        }
      }
      Row {
        spacing: Style.space(8)
        RowLabel { text: "Bar position" }
        ButtonGroup {
          foreground: root.foreground
          accent: root.accent
          fontSize: Style.font.bodySmall
          options: [ { value: "left", label: "Left" }, { value: "center", label: "Center" }, { value: "right", label: "Right" } ]
          value: root.pendingSection || root.currentSection
          onChanged: function(v) { root.moveTo(v) }
        }
      }

      PanelSeparator { width: parent.width; foreground: root.foreground }

      // --- performance ----------------------------------------------------
      Row {
        spacing: Style.space(8)
        RowLabel { text: "Frame rate" }
        ButtonGroup {
          foreground: root.foreground
          accent: root.accent
          fontSize: Style.font.bodySmall
          options: [ { value: "30", label: "Eco · 30" }, { value: "60", label: "Smooth · 60" } ]
          value: String(root.svc ? root.svc.fpsCap : 30)
          onChanged: function(v) { root.set("fpsCap", Number(v)) }
        }
      }
      ToggleRow {
        label: "Performance mode when unplugged"
        hint: root.svc && root.svc.onBattery ? "On battery now." : "On AC power now."
        checked: !!(root.svc && root.svc.saverOnBattery)
        onToggled: root.set("saverOnBattery", !root.svc.saverOnBattery)
      }
    }
  }
}
