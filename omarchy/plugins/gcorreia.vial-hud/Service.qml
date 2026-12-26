import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import qs.Commons
import "."

Item {
  id: root

  readonly property string focusedMonitorName: Hyprland.focusedMonitor ? String(Hyprland.focusedMonitor.name || "") : ""
  readonly property int focusedWorkspaceId: Hyprland.focusedMonitor && Hyprland.focusedMonitor.activeWorkspace
    ? Hyprland.focusedMonitor.activeWorkspace.id
    : -1

  readonly property bool focusedHasFullscreen: {
    var wsId = focusedWorkspaceId
    if (wsId < 0) return false
    var toplevels = Hyprland.toplevels.values
    for (var i = 0; i < toplevels.length; i++) {
      var tl = toplevels[i]
      if (!tl || !tl.fullscreen) continue
      if (tl.workspace && tl.workspace.id === wsId) return true
    }
    return false
  }

  Connections {
    target: Hyprland
    function onRawEvent(event) {
      var name = event ? String(event.name) : ""
      if (name === "fullscreen" || name === "activewindowv2" || name === "workspace" || name === "moveworkspacev2" || name === "focusedmon") {
        Hyprland.refreshToplevels()
        Hyprland.refreshWorkspaces()
      }
    }
  }

  ShellIpc {
    target: "gcorreia.vial-hud"

    function toggle(): string {
      VialStore.toggle()
      return VialStore.overlayVisible ? "visible" : "hidden"
    }
    function show(): string {
      VialStore.show()
      return "visible"
    }
    function hide(): string {
      VialStore.hide()
      return "hidden"
    }
    function refresh(): string {
      VialStore.refresh()
      return "refreshing"
    }
    function setPosition(pos: string): string {
      return VialStore.setPosition(pos) ? "ok" : "invalid position"
    }
    function setOpacity(val: string): string {
      return VialStore.setOpacity(Number(val)) ? "ok" : "invalid opacity"
    }
    function setScale(val: string): string {
      return VialStore.setScale(Number(val)) ? "ok" : "invalid scale"
    }
    function state(): string {
      return JSON.stringify({
        visible: VialStore.overlayVisible,
        position: VialStore.position,
        opacity: VialStore.overlayOpacity,
        scale: VialStore.overlayScale,
        boardName: VialStore.boardName,
        source: VialStore.source,
        keys: VialStore.keys.length
      })
    }
  }

  Variants {
    model: Quickshell.screens

    PanelWindow {
      id: hudWindow
      required property var modelData

      readonly property bool isFocused: !root.focusedMonitorName || modelData.name === root.focusedMonitorName
      readonly property int edgeMargin: Style.space(20)
      readonly property int topOffset: Style.space(48)
      property bool remapping: false

      Connections {
        target: VialStore
        function onPositionChanged() {
          hudWindow.remapping = true
          Qt.callLater(function() { hudWindow.remapping = false })
        }
      }

      screen: modelData
      visible: !remapping
        && VialStore.overlayVisible
        && VialStore.keys.length > 0
        && isFocused
        && !root.focusedHasFullscreen

      implicitWidth: overlay.width
      implicitHeight: overlay.height

      anchors {
        top: VialStore.position === "top-right"
        bottom: VialStore.position === "bottom-center" || VialStore.position === "bottom-left" || VialStore.position === "bottom-right"
        left: VialStore.position === "bottom-left"
        right: VialStore.position === "bottom-right" || VialStore.position === "top-right"
      }

      margins {
        top: VialStore.position === "top-right" ? topOffset : 0
        bottom: (VialStore.position === "bottom-center" || VialStore.position === "bottom-left" || VialStore.position === "bottom-right") ? edgeMargin : 0
        left: VialStore.position === "bottom-left" ? edgeMargin : 0
        right: (VialStore.position === "bottom-right" || VialStore.position === "top-right") ? edgeMargin : 0
      }

      color: "transparent"
      exclusionMode: ExclusionMode.Ignore
      WlrLayershell.layer: WlrLayer.Overlay
      WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
      WlrLayershell.namespace: "gcorreia-vial-hud"

      // Completely click-through: never blocks pointer events to windows below.
      mask: Region {}

      WatermarkOverlay {
        id: overlay
        anchors.centerIn: parent
      }
    }
  }
}
