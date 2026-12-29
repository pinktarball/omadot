import QtQuick
import Quickshell
import Quickshell.Io

Item {
  id: root
  property var shell: null
  readonly property string cli: Quickshell.env("HOME") + "/.config/omarchy/plugins/local.omadot/bin/omadot"

  function ensureBarWidget() {
    if (!shell || !shell.pluginRegistry || typeof shell.pluginRegistry.inBar !== "function") return
    if (!shell.pluginRegistry.inBar("local.omadot") && !putOnBar.running) putOnBar.running = true
  }

  Process {
    id: installCli
    command: [root.cli, "install-cli"]
    onExited: root.ensureBarWidget()
    Component.onCompleted: running = true
  }

  Process {
    id: putOnBar
    command: ["omarchy", "bar", "put", "local.omadot", "--section", "right"]
  }

  Timer {
    interval: 60000
    repeat: true
    running: true
    triggeredOnStart: true
    onTriggered: if (!scheduled.running) scheduled.running = true
  }

  Process {
    id: scheduled
    command: [root.cli, "scheduled"]
  }

  onShellChanged: Qt.callLater(root.ensureBarWidget)
}
