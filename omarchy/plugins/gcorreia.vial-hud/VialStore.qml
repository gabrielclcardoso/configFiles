pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

QtObject {
  id: store

  // User-configurable HUD state (persisted to ~/.local/state/omarchy/vial-hud-settings.json)
  property bool overlayVisible: true
  property string position: "bottom-center"
  property real overlayOpacity: 0.45
  property real overlayScale: 1.0

  // Keymap state loaded from vial_reader.py
  property var keys: []
  property string boardName: "Corne v4"
  property real boardWidth: 15.5
  property real boardHeight: 5.05
  property string source: ""
  property string updatedAt: ""
  property bool loading: false
  property string errorText: ""
  property bool settingsLoaded: false

  readonly property string homeDir: Quickshell.env("HOME") || ""
  readonly property string settingsPath: homeDir ? (homeDir + "/.local/state/omarchy/vial-hud-settings.json") : ""
  readonly property string readerScript: {
    var url = Qt.resolvedUrl("vial_reader.py").toString()
    return url.indexOf("file://") === 0 ? url.slice(7) : url
  }

  readonly property var validPositions: [
    "bottom-center",
    "bottom-left",
    "bottom-right",
    "top-right",
    "center"
  ]

  function clamp(v, lo, hi) {
    return Math.max(lo, Math.min(hi, v))
  }

  function toggle() {
    overlayVisible = !overlayVisible
    scheduleSave()
  }

  function show() {
    overlayVisible = true
    scheduleSave()
  }

  function hide() {
    overlayVisible = false
    scheduleSave()
  }

  function setPosition(pos) {
    var p = String(pos || "").trim()
    if (validPositions.indexOf(p) === -1) return false
    position = p
    scheduleSave()
    return true
  }

  function setOpacity(val) {
    var n = Number(val)
    if (isNaN(n)) return false
    overlayOpacity = Math.round(clamp(n, 0.15, 0.95) * 100) / 100
    scheduleSave()
    return true
  }

  function setScale(val) {
    var n = Number(val)
    if (isNaN(n)) return false
    overlayScale = Math.round(clamp(n, 0.65, 1.35) * 100) / 100
    scheduleSave()
    return true
  }

  function refresh() {
    if (readerProc.running) return
    loading = true
    errorText = ""
    readerProc.running = true
  }

  function scheduleSave() {
    if (!settingsLoaded || !settingsPath) return
    saveTimer.restart()
  }

  function applySettingsJson(text) {
    if (!text || !text.trim()) return
    try {
      var data = JSON.parse(text)
      if (typeof data.overlayVisible === "boolean") overlayVisible = data.overlayVisible
      if (typeof data.position === "string" && validPositions.indexOf(data.position) !== -1)
        position = data.position
      if (typeof data.overlayOpacity === "number" && !isNaN(data.overlayOpacity))
        overlayOpacity = clamp(data.overlayOpacity, 0.15, 0.95)
      if (typeof data.overlayScale === "number" && !isNaN(data.overlayScale))
        overlayScale = clamp(data.overlayScale, 0.65, 1.35)
    } catch (e) {
      // Ignore malformed settings file and keep defaults
    }
  }

  property FileView settingsFile: FileView {
    path: store.settingsPath
    watchChanges: false
    printErrors: false
    onLoaded: {
      store.applySettingsJson(text())
      store.settingsLoaded = true
    }
    onLoadFailed: {
      store.settingsLoaded = true
    }
  }

  property Timer saveTimer: Timer {
    interval: 250
    repeat: false
    onTriggered: {
      if (!store.settingsPath) return
      var payload = JSON.stringify({
        overlayVisible: store.overlayVisible,
        position: store.position,
        overlayOpacity: store.overlayOpacity,
        overlayScale: store.overlayScale
      }, null, 2)
      saveProc.command = [
        "python3", "-c",
        "import os, sys, pathlib; p = pathlib.Path(sys.argv[1]); p.parent.mkdir(parents=True, exist_ok=True); tmp = p.with_suffix('.tmp'); tmp.write_text(sys.argv[2]); tmp.replace(p)",
        store.settingsPath,
        payload
      ]
      saveProc.running = true
    }
  }

  property Process saveProc: Process {}

  property Process readerProc: Process {
    command: ["python3", store.readerScript]
    stdout: StdioCollector {
      onStreamFinished: {
        store.loading = false
        var raw = String(this.text || "").trim()
        if (!raw) {
          store.errorText = "Empty reader output"
          return
        }
        try {
          var data = JSON.parse(raw)
          if (data.ok && Array.isArray(data.keys)) {
            store.keys = data.keys
            store.boardName = String(data.boardName || "Vial Keyboard")
            store.boardWidth = Number(data.boardWidth) > 0 ? Number(data.boardWidth) : 15.5
            store.boardHeight = Number(data.boardHeight) > 0 ? Number(data.boardHeight) : 5.05
            store.source = String(data.source || "live")
            store.updatedAt = String(data.updatedAt || "")
            store.errorText = ""
          } else {
            store.errorText = String(data.error || "Could not read Vial keyboard")
          }
        } catch (e) {
          store.errorText = "Failed to parse keymap JSON"
        }
      }
    }
    onExited: function(code) {
      if (code !== 0 && store.loading) {
        store.loading = false
        if (!store.errorText) store.errorText = "Reader exited with code " + code
      }
    }
  }

  Component.onCompleted: {
    refresh()
  }
}
