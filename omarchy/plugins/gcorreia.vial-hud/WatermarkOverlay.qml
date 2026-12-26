import QtQuick
import qs.Commons
import qs.Commons as Commons
import "."

Item {
  id: root

  readonly property real keyUnit: Math.round(Style.space(34) * VialStore.overlayScale)
  readonly property int pad: Math.round(Style.space(12) * VialStore.overlayScale)
  readonly property int headerHeight: Math.round(Style.space(18) * VialStore.overlayScale)
  readonly property int boardPxW: Math.ceil(VialStore.boardWidth * keyUnit)
  readonly property int boardPxH: Math.ceil(VialStore.boardHeight * keyUnit)

  implicitWidth: boardPxW + pad * 2
  implicitHeight: boardPxH + headerHeight + pad * 2
  width: implicitWidth
  height: implicitHeight
  opacity: VialStore.overlayOpacity

  Behavior on opacity {
    NumberAnimation { duration: Style.duration(160); easing.type: Easing.OutCubic }
  }

  Rectangle {
    id: backdrop
    anchors.fill: parent
    radius: Style.cornerRadius
    color: Util.alpha(Commons.Color.background, 0.76)
    border.width: 1
    border.color: Util.alpha(Commons.Color.foreground, 0.16)

    // Subtle header row: Board name + L0 / L1 legend key
    Row {
      id: headerRow
      anchors.top: parent.top
      anchors.left: parent.left
      anchors.right: parent.right
      anchors.topMargin: Math.round(root.pad * 0.65)
      anchors.leftMargin: root.pad
      anchors.rightMargin: root.pad
      height: root.headerHeight
      spacing: Style.space(8)

      Text {
        text: VialStore.boardName
        font.family: Style.font.family
        font.pixelSize: Math.max(9, Math.round(10 * VialStore.overlayScale))
        font.bold: true
        color: Util.alpha(Commons.Color.foreground, 0.72)
        anchors.verticalCenter: parent.verticalCenter
      }

      Text {
        text: "·"
        font.family: Style.font.family
        font.pixelSize: Math.max(9, Math.round(10 * VialStore.overlayScale))
        color: Util.alpha(Commons.Color.foreground, 0.35)
        anchors.verticalCenter: parent.verticalCenter
      }

      Text {
        text: "L0"
        font.family: Style.font.family
        font.pixelSize: Math.max(9, Math.round(10 * VialStore.overlayScale))
        font.bold: true
        color: Util.alpha(Commons.Color.foreground, 0.85)
        anchors.verticalCenter: parent.verticalCenter
      }

      Text {
        text: "L1"
        font.family: Style.font.family
        font.pixelSize: Math.max(9, Math.round(10 * VialStore.overlayScale))
        font.bold: true
        color: Commons.Color.accent
        anchors.verticalCenter: parent.verticalCenter
      }
    }

    // Physical key canvas
    Item {
      id: boardCanvas
      x: root.pad
      y: root.pad + root.headerHeight
      width: root.boardPxW
      height: root.boardPxH

      Repeater {
        model: VialStore.keys

        Item {
          id: keySlot
          required property var modelData

          readonly property real u: root.keyUnit
          readonly property real inset: Math.max(1.5, u * 0.065)
          readonly property bool isLayerKey: modelData.l0Kind === "layer"
          readonly property bool isModKey: modelData.l0Kind === "mod" || modelData.l0Kind === "action"
          readonly property bool hasL1: !!(modelData.l1 && modelData.l1.length > 0)

          x: modelData.x * u
          y: modelData.y * u
          width: modelData.w * u
          height: modelData.h * u

          transform: Rotation {
            origin.x: (keySlot.modelData.rx - keySlot.modelData.x) * keySlot.u
            origin.y: (keySlot.modelData.ry - keySlot.modelData.y) * keySlot.u
            angle: keySlot.modelData.r || 0
          }

          Rectangle {
            id: cap
            anchors.fill: parent
            anchors.margins: keySlot.inset
            radius: Math.max(3, Math.round(keySlot.u * 0.16))
            color: keySlot.isLayerKey
              ? Util.alpha(Commons.Color.accent, 0.28)
              : (keySlot.isModKey
                ? Util.alpha(Commons.Color.foreground, 0.11)
                : Util.alpha(Commons.Color.foreground, 0.06))
            border.width: 1
            border.color: keySlot.isLayerKey
              ? Util.alpha(Commons.Color.accent, 0.72)
              : Util.alpha(Commons.Color.foreground, 0.22)

            // Layer 1 sub-legend (top-right in accent color)
            Text {
              visible: keySlot.hasL1
              text: keySlot.modelData.l1 || ""
              textFormat: Text.PlainText
              anchors.top: parent.top
              anchors.right: parent.right
              anchors.topMargin: Math.max(1, Math.round(keySlot.u * 0.06))
              anchors.rightMargin: Math.max(2, Math.round(keySlot.u * 0.09))
              width: parent.width - Math.round(keySlot.u * 0.14)
              horizontalAlignment: Text.AlignRight
              elide: Text.ElideRight
              maximumLineCount: 1
              font.family: Style.font.family
              font.bold: true
              font.pixelSize: Math.max(7, Math.round(keySlot.u * ((keySlot.modelData.l1 || "").length > 2 ? 0.21 : 0.28)))
              color: Commons.Color.accent
            }

            // Layer 0 primary legend (centered when alone, bottom-left when paired with L1)
            Text {
              text: keySlot.modelData.l0 || ""
              textFormat: Text.PlainText
              anchors.left: parent.left
              anchors.right: parent.right
              anchors.leftMargin: Math.max(2, Math.round(keySlot.u * 0.09))
              anchors.rightMargin: Math.max(2, Math.round(keySlot.u * 0.09))
              anchors.bottom: keySlot.hasL1 ? parent.bottom : undefined
              anchors.bottomMargin: keySlot.hasL1 ? Math.max(1, Math.round(keySlot.u * 0.07)) : 0
              anchors.verticalCenter: keySlot.hasL1 ? undefined : parent.verticalCenter
              horizontalAlignment: keySlot.hasL1 ? Text.AlignLeft : Text.AlignHCenter
              elide: Text.ElideRight
              maximumLineCount: 1
              font.family: Style.font.family
              font.bold: keySlot.isLayerKey || (keySlot.modelData.l0 || "").length === 1
              font.pixelSize: {
                var len = (keySlot.modelData.l0 || "").length
                var factor = len <= 1 ? 0.36 : (len <= 3 ? 0.26 : 0.22)
                return Math.max(7, Math.round(keySlot.u * factor))
              }
              color: keySlot.isLayerKey
                ? Commons.Color.accent
                : (keySlot.isModKey
                  ? Util.alpha(Commons.Color.foreground, 0.80)
                  : Commons.Color.foreground)
            }
          }
        }
      }
    }
  }
}
