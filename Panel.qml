pragma ComponentBehavior: Bound
import QtQuick
import qs.Commons
import qs.Ui

// The shell exports QML-only singleton types; standalone qmllint sees these
// QObject members as dynamic because this install has no generated qmltypes.
// qmllint disable missing-property

Item {
  id: root
  property var shell: null
  property var manifest: null
  property var bar: null
  property var anchorItem: null
  property bool opened: false

  function open(payloadJson) {
    opened = true
    if (panel.loadedContent && panel.loadedContent["refresh"])
      panel.loadedContent["refresh"]()
  }
  function close() { opened = false }
  function toggle() { opened ? close() : open("{}") }

  KeyboardPanel {
    id: panel
    anchorItem: root.anchorItem
    owner: root
    bar: root.bar
    open: root.opened
    centerOnBar: root.anchorItem === null
    contentWidth: panel.fittedContentWidth(Style.space(600))
    contentHeight: panel.fittedContentHeight(panel.loadedContentHeight)
    content: PanelContent {
      width: parent.width
      bar: root.bar
      hostWidget: root
    }
  }
}
// qmllint enable missing-property
