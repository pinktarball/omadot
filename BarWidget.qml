import QtQuick
import Quickshell
import Quickshell.Io
import qs.Commons
import qs.Commons as Commons
import qs.Ui

// The shell exports QML-only singleton types; standalone qmllint sees these
// QObject members as dynamic because this install has no generated qmltypes.
// qmllint disable missing-property

BarWidget {
  id: root
  moduleName: "local.omadot"
  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight

  property bool popupOpen: false
  property bool initialized: false
  property int pendingCount: 0
  property string summary: ""
  property string condition: "clean"
  readonly property string cli: Quickshell.env("HOME") + "/.config/omarchy/plugins/local.omadot/bin/omadot"

  Commons.Translations { id: strings; directory: Qt.resolvedUrl("i18n") }

  function close() { popupOpen = false }
  function refresh() { statusProcess.running = true }
  function refreshPanel() {
    if (panelLoader.item && panelLoader.item["refresh"])
      panelLoader.item["refresh"]()
  }

  onBarChanged: refresh()
  Component.onCompleted: refresh()

  Process {
    id: statusProcess
    command: [root.cli, "status", "--json"]
    stdout: StdioCollector {
      onStreamFinished: {
        try {
          const result = JSON.parse(text)
          root.initialized = result.initialized === true
          root.pendingCount = Number(result.pending || 0)
          root.condition = result.error || (result.lastStatus !== null && result.lastStatus !== undefined && Number(result.lastStatus) !== 0) ? "error" : (!root.initialized ? "setup" : (root.pendingCount ? "pending" : "clean"))
          root.summary = String(result.error || result.lastOutput || "")
        } catch (e) {
      root.initialized = false
      root.condition = "setup"
          root.summary = "omadot status unavailable"
        }
      }
    }
  }

  WidgetButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    text: root.condition === "error" ? "󰅚" : (root.condition === "setup" ? "󰋜" : (root.pendingCount ? "󰆓 " + root.pendingCount : "󰆓"))
    active: root.condition === "error"
    tooltipText: root.condition === "error" ? root.summary : (root.condition === "setup" ? strings.t("setup.welcomeTip") : (root.pendingCount ? strings.t("panel.pending", root.pendingCount).arg(Commons.I18n.formatNumber(root.pendingCount)) : strings.t("panel.clean")))
    onPressed: function(mouseButton) {
      if (mouseButton === Qt.LeftButton) {
        root.popupOpen = !root.popupOpen
        if (root.popupOpen) Qt.callLater(root.refreshPanel)
      }
      else root.refresh()
    }
  }

  PopupCard {
    id: popup
    anchorItem: root
    bar: root.bar
    owner: root
    open: root.popupOpen
    contentWidth: popup.fittedContentWidth(Style.space(560))
    contentHeight: popup.fittedContentHeight(panelLoader.item ? panelLoader.item["implicitHeight"] : Style.space(80))
    Loader {
      id: panelLoader
      width: parent.width
      source: Qt.resolvedUrl("PanelContent.qml")
      onLoaded: {
        if ("hostWidget" in item) item["hostWidget"] = root
        if ("bar" in item) item["bar"] = root.bar
        if (root.popupOpen && item["refresh"]) item["refresh"]()
      }
    }
  }
}
// qmllint enable missing-property
