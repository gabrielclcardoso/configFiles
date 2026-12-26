import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "."

Panel {
  id: root
  moduleName: "gcorreia.vial-hud"
  ipcTarget: "gcorreia.vial-hud-panel"

  readonly property color foreground: bar ? bar.foreground : Commons.Color.foreground
  readonly property color dim: Qt.darker(foreground, 1.55)
  readonly property color barIconColor: VialStore.overlayVisible ? barForeground : Qt.darker(barForeground, 1.55)

  readonly property var positionOptions: [
    { id: "bottom-center", label: "Bottom" },
    { id: "bottom-left", label: "B-Left" },
    { id: "bottom-right", label: "B-Right" },
    { id: "top-right", label: "T-Right" },
    { id: "center", label: "Center" }
  ]

  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight

  BarIconButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    text: "\uf11c"
    foreground: root.barIconColor
    dimmed: !VialStore.overlayVisible
    slotSize: Style.bar.statusSlot
    tooltipText: VialStore.overlayVisible
      ? (VialStore.boardName + " HUD: On (right-click to hide)")
      : (VialStore.boardName + " HUD: Off (right-click to show)")
    onPressed: function(btn) {
      if (btn === Qt.RightButton) VialStore.toggle()
      else root.toggle()
    }
  }

  PopupCard {
    id: popup
    anchorItem: button
    bar: root.bar
    owner: root
    open: root.opened
    contentWidth: fittedContentWidth(Style.space(300))
    contentHeight: fittedContentHeight(contentColumn.implicitHeight)

    ColumnLayout {
      id: contentColumn
      anchors.left: parent.left
      anchors.right: parent.right
      spacing: Style.space(12)

      // Header + Visibility Toggle
      RowLayout {
        Layout.fillWidth: true
        spacing: Style.space(8)

        ColumnLayout {
          Layout.fillWidth: true
          spacing: Style.space(2)

          Text {
            text: VialStore.boardName + " HUD"
            font.family: Style.font.family
            font.pixelSize: Style.font.title
            font.bold: true
            color: Commons.Color.popups.text
          }

          Text {
            text: {
              if (VialStore.loading) return "Reading keyboard..."
              if (VialStore.errorText) return VialStore.errorText
              var src = VialStore.source === "live" ? "Live USB" : (VialStore.source === "cache" ? "Cached" : "Idle")
              return src + (VialStore.updatedAt ? (" · " + VialStore.updatedAt) : "") + " · L0 / L1"
            }
            font.family: Style.font.family
            font.pixelSize: Style.font.bodySmall
            color: VialStore.errorText ? Commons.Color.urgent : Util.alpha(Commons.Color.popups.text, 0.65)
            elide: Text.ElideRight
            Layout.fillWidth: true
          }
        }

        ToggleSwitch {
          checked: VialStore.overlayVisible
          onToggled: VialStore.toggle()
        }
      }

      // Position selector
      ColumnLayout {
        Layout.fillWidth: true
        spacing: Style.space(6)

        Text {
          text: "Position"
          font.family: Style.font.family
          font.pixelSize: Style.font.bodySmall
          font.bold: true
          color: Util.alpha(Commons.Color.popups.text, 0.72)
        }

        Flow {
          Layout.fillWidth: true
          spacing: Style.space(6)

          Repeater {
            model: root.positionOptions

            Rectangle {
              required property var modelData
              readonly property bool selected: VialStore.position === modelData.id

              width: posLabel.implicitWidth + Style.space(14)
              height: Style.space(26)
              radius: Style.cornerRadius
              color: selected
                ? Util.alpha(Commons.Color.accent, 0.25)
                : (posMouse.containsMouse ? Util.alpha(Commons.Color.popups.text, 0.12) : Util.alpha(Commons.Color.popups.text, 0.06))
              border.width: 1
              border.color: selected ? Commons.Color.accent : Util.alpha(Commons.Color.popups.text, 0.16)

              Text {
                id: posLabel
                anchors.centerIn: parent
                text: modelData.label
                font.family: Style.font.family
                font.pixelSize: Style.font.bodySmall
                font.bold: selected
                color: selected ? Commons.Color.accent : Commons.Color.popups.text
              }

              MouseArea {
                id: posMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: VialStore.setPosition(modelData.id)
              }
            }
          }
        }
      }

      // Opacity slider
      ColumnLayout {
        Layout.fillWidth: true
        spacing: Style.space(4)

        RowLayout {
          Layout.fillWidth: true
          Text {
            text: "Opacity"
            font.family: Style.font.family
            font.pixelSize: Style.font.bodySmall
            font.bold: true
            color: Util.alpha(Commons.Color.popups.text, 0.72)
          }
          Item { Layout.fillWidth: true }
          Text {
            text: Math.round(VialStore.overlayOpacity * 100) + "%"
            font.family: Style.font.family
            font.pixelSize: Style.font.bodySmall
            color: Commons.Color.popups.text
          }
        }

        Item {
          Layout.fillWidth: true
          height: Style.space(20)

          Rectangle {
            id: opacityTrack
            anchors.verticalCenter: parent.verticalCenter
            width: parent.width
            height: Style.space(6)
            radius: Style.space(3)
            color: Util.alpha(Commons.Color.popups.text, 0.18)

            Rectangle {
              width: parent.width * ((VialStore.overlayOpacity - 0.15) / 0.80)
              height: parent.height
              radius: parent.radius
              color: Commons.Color.accent
            }
          }

          MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            function updateFromX(mx) {
              var ratio = Math.max(0, Math.min(1, mx / Math.max(1, width)))
              VialStore.setOpacity(0.15 + ratio * 0.80)
            }
            onPressed: function(mouse) { updateFromX(mouse.x) }
            onPositionChanged: function(mouse) { if (pressed) updateFromX(mouse.x) }
          }
        }
      }

      // Scale slider
      ColumnLayout {
        Layout.fillWidth: true
        spacing: Style.space(4)

        RowLayout {
          Layout.fillWidth: true
          Text {
            text: "Scale"
            font.family: Style.font.family
            font.pixelSize: Style.font.bodySmall
            font.bold: true
            color: Util.alpha(Commons.Color.popups.text, 0.72)
          }
          Item { Layout.fillWidth: true }
          Text {
            text: Math.round(VialStore.overlayScale * 100) + "%"
            font.family: Style.font.family
            font.pixelSize: Style.font.bodySmall
            color: Commons.Color.popups.text
          }
        }

        Item {
          Layout.fillWidth: true
          height: Style.space(20)

          Rectangle {
            id: scaleTrack
            anchors.verticalCenter: parent.verticalCenter
            width: parent.width
            height: Style.space(6)
            radius: Style.space(3)
            color: Util.alpha(Commons.Color.popups.text, 0.18)

            Rectangle {
              width: parent.width * ((VialStore.overlayScale - 0.65) / 0.70)
              height: parent.height
              radius: parent.radius
              color: Commons.Color.accent
            }
          }

          MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            function updateFromX(mx) {
              var ratio = Math.max(0, Math.min(1, mx / Math.max(1, width)))
              VialStore.setScale(0.65 + ratio * 0.70)
            }
            onPressed: function(mouse) { updateFromX(mouse.x) }
            onPositionChanged: function(mouse) { if (pressed) updateFromX(mouse.x) }
          }
        }
      }

      // Refresh button
      Rectangle {
        Layout.fillWidth: true
        height: Style.space(32)
        radius: Style.cornerRadius
        color: refreshMouse.containsMouse
          ? Util.alpha(Commons.Color.accent, 0.25)
          : Util.alpha(Commons.Color.popups.text, 0.08)
        border.width: 1
        border.color: refreshMouse.containsMouse
          ? Commons.Color.accent
          : Util.alpha(Commons.Color.popups.text, 0.18)

        Text {
          anchors.centerIn: parent
          text: VialStore.loading ? "Refreshing..." : "\uf021  Refresh from Keyboard"
          font.family: Style.font.family
          font.pixelSize: Style.font.bodySmall
          font.bold: true
          color: Commons.Color.popups.text
        }

        MouseArea {
          id: refreshMouse
          anchors.fill: parent
          hoverEnabled: true
          cursorShape: Qt.PointingHandCursor
          onClicked: VialStore.refresh()
        }
      }
    }
  }
}
