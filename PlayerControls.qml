import QtQuick
import qs.Commons
import qs.Ui

// Bottom of the popup: progress, bar view toggle, transport with 10 s jumps,
// settings gear.
Column {
  id: root

  property QtObject bar: null
  property QtObject service: null
  property bool settingsOpen: false
  signal settingsToggled()

  readonly property color foreground: bar ? bar.barForeground : Color.popups.text
  readonly property real length: service ? service.trackLength : 0
  readonly property bool canSeek: !!(service && service.canSeek)
  spacing: Style.space(2)

  readonly property string barView: service ? service.barView : "both"
  readonly property var viewInfo: ({
    waves: { icon: "\u{F147D}", label: "waves" },
    lyrics: { icon: "\u{F0370}", label: "lyrics" },
    both: { icon: "\u{F0CB8}", label: "waves + lyrics" }
  })

  function clock(s) {
    var t = Math.max(0, Math.floor(s))
    var sec = t % 60
    return Math.floor(t / 60) + ":" + (sec < 10 ? "0" : "") + sec
  }

  component Time: Text {
    textFormat: Text.PlainText
    anchors.verticalCenter: parent.verticalCenter
    width: Style.space(40)
    color: Qt.rgba(root.foreground.r, root.foreground.g, root.foreground.b, 0.55)
    font.family: Style.font.family
    font.pixelSize: Style.font.caption
  }

  component Control: PanelActionButton {
    foreground: root.foreground
    fontSize: Style.font.icon * 1.25
  }

  Row {
    width: parent.width
    visible: root.length > 0
    Time { text: root.clock(progress.liveValue) }
    PanelSlider {
      id: progress
      bar: root.bar
      width: parent.width - Style.space(80)
      anchors.verticalCenter: parent.verticalCenter
      enabled: root.canSeek
      minimum: 0
      maximum: Math.max(1, root.length)
      step: 10
      value: root.service ? root.service.position : 0
      // Seek once, on release.
      onReleased: function(v) {
        if (!root.canSeek) return
        root.service.activePlayer.position = v
        root.service.activePlayer.positionChanged()
      }
    }
    Time { text: root.clock(root.length); horizontalAlignment: Text.AlignRight }
  }

  Item {
    width: parent.width
    height: buttons.implicitHeight

    Row {
      id: buttons
      anchors.horizontalCenter: parent.horizontalCenter
      spacing: Style.space(10)

      Control { iconText: "\u{F04AE}"; tooltipText: "Previous"; onClicked: if (root.service) root.service.previous() }
      Control { iconText: "\u{F0D2A}"; tooltipText: "Back 10 s"; enabled: root.canSeek; onClicked: root.service.seekBy(-10) }
      Control {
        iconText: root.service && root.service.isPlaying ? "\u{F03E4}" : "\u{F040A}"
        tooltipText: "Play / pause"
        onClicked: if (root.service) root.service.togglePlaying()
      }
      Control { iconText: "\u{F0D71}"; tooltipText: "Forward 10 s"; enabled: root.canSeek; onClicked: root.service.seekBy(10) }
      Control { iconText: "\u{F04AD}"; tooltipText: "Next"; onClicked: if (root.service) root.service.next() }
    }

    PanelActionButton {
      anchors.left: parent.left
      anchors.verticalCenter: parent.verticalCenter
      iconText: root.viewInfo[root.barView].icon
      tooltipText: "Bar shows " + root.viewInfo[root.barView].label + " (click to change)"
      foreground: root.foreground
      onClicked: if (root.service) root.service.cycleView()
    }

    PanelActionButton {
      anchors.right: parent.right
      anchors.verticalCenter: parent.verticalCenter
      iconText: "\u{F0493}"
      tooltipText: root.settingsOpen ? "Back to the lyrics" : "Settings"
      foreground: root.settingsOpen ? Color.accent : root.foreground
      onClicked: root.settingsToggled()
    }
  }
}
