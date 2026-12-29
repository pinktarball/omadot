pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import Quickshell
import Quickshell.Io
import qs.Commons
import qs.Commons as Commons
import qs.Ui

// Omarchy's source-only singleton qmldir files do not give standalone qmllint
// enough type data to resolve Style and Color members.
// qmllint disable missing-property

Item {
  id: root
  property var shell: null
  property var manifest: null
  property var bar: null
  property var hostWidget: null
  property bool opened: true
  property var status: ({})
  property var configData: ({})
  property string message: ""
  property string tab: "setup"
  property string repoPathText: "~/.dotfiles"
  property string repoUrlText: ""
  property string remoteUrlText: ""
  property string branchNameText: ""
  property string branchChoice: ""
  property string tagNameText: ""
  property bool confirmTag: false
  property var expandedGroups: ({})
  property string commitTitle: new Date().toISOString().slice(0, 10)
  property string commitBody: ""
  property string diffPreview: ""
  property bool waitingForPackages: false
  readonly property string cli: Quickshell.env("HOME") + "/.config/omarchy/plugins/local.omadot/bin/omadot"
  readonly property color foreground: bar && bar.foreground ? bar.foreground : Commons.Color.foreground
  readonly property color dim: Qt.darker(foreground, 1.5)
  readonly property color accent: Commons.Color.accent
  readonly property var reviewItems: (status.review || []).filter(function(item) { return item.state !== "same" && item.state !== "kept" })
  readonly property var setupRows: {
    const rootNode = { key: "", files: [], children: ({}), count: 0 }
    const files = status.files || []
    for (let i = 0; i < files.length; i++) {
      const path = String(files[i].path)
      const parts = path.split("/")
      let node = rootNode
      node.count++
      for (let part = 0; part < parts.length - 1; part++) {
        const key = node.key ? node.key + parts[part] + "/" : parts[part] + "/"
        if (!node.children[key]) node.children[key] = { key: key, files: [], children: ({}), count: 0 }
        node = node.children[key]
        node.count++
      }
      node.files.push(path)
    }

    const rows = []
    function addFiles(node, depth) {
      const paths = node.files.slice().sort()
      for (let i = 0; i < paths.length; i++)
        rows.push({ kind: "file", path: paths[i], depth: depth })
    }
    function addGroups(node, depth) {
      const keys = Object.keys(node.children).sort()
      for (let i = 0; i < keys.length; i++) {
        const child = node.children[keys[i]]
        rows.push({ kind: "group", key: child.key, count: child.count, depth: depth })
        if (expandedGroups[child.key]) {
          addFiles(child, depth + 1)
          addGroups(child, depth + 1)
        }
      }
    }
    if (rootNode.files.length) {
      rows.push({ kind: "home", key: strings.t("setup.homeRoot"), count: rootNode.files.length, depth: 0, paths: rootNode.files })
      if (expandedGroups["__home__"])
        addFiles(rootNode, 1)
    }
    addGroups(rootNode, 0)
    return rows
  }
  implicitHeight: main.implicitHeight

  Commons.Translations { id: strings; directory: Qt.resolvedUrl("i18n") }

  function refresh() {
    if (!statusProc.running) statusProc.running = true
    if (!configProc.running) configProc.running = true
  }
  function run(args) {
    message = ""
    actionProc.command = [cli].concat(args)
    actionProc.running = true
  }
  function saveSetting(key, value) { run(["config", "set", key, String(value)]) }
  function toggleGroup(key) {
    const next = Object.assign({}, expandedGroups)
    next[key] = !next[key]
    expandedGroups = next
  }
  function ignoreSetupGroup(group) {
    if (group.kind === "home")
      run(["ignore-group"].concat(group.paths))
    else
      run(["ignore-group", "--directory", group.key])
  }
  function installRequirements() {
    const dependencies = status.dependencies || ({})
    const missing = []
    if (!dependencies.git) missing.push("git")
    if (!dependencies.gitleaks) missing.push("gitleaks")
    if (missing.length === 0) { refresh(); return }
    const bin = (Quickshell.env("OMARCHY_PATH") || "/usr/share/omarchy") + "/bin"
    try {
      Quickshell.execDetached([bin + "/omarchy-launch-floating-terminal-with-presentation", bin + "/omarchy-pkg-add " + missing.join(" ")])
      waitingForPackages = true
      message = ""
    } catch (e) {
      waitingForPackages = false
      message = strings.t("setup.installLaunchFailed") + ": " + String(e)
    }
  }
  function startCreate() {
    if (!status.dependencies || !status.dependencies.gitleaks) { message = strings.t("setup.installBeforeCreate"); return }
    run(["create", "--path", repoPathText])
    message = strings.t("setup.creating")
  }
  function startConnect() {
    if (!status.dependencies || !status.dependencies.gitleaks) { message = strings.t("setup.installBeforeConnect"); return }
    if (repoUrlText.trim() === "") { message = strings.t("setup.enterUrl"); return }
    run(["connect", repoUrlText.trim(), "--path", repoPathText])
    message = strings.t("setup.connecting")
  }
  function close() { if (hostWidget && hostWidget.close) hostWidget.close() }

  Process {
    id: statusProc
    command: [root.cli, "status", "--json"]
    stdout: StdioCollector {
      onStreamFinished: {
        try {
          root.status = JSON.parse(text)
          if (root.status.remote && !remoteUrlField.activeFocus)
            root.remoteUrlText = root.status.remote.url || ""
          if (!root.branchChoice || (root.status.branches || []).indexOf(root.branchChoice) < 0)
            root.branchChoice = root.status.remote ? root.status.remote.branch || "" : ""
          if (!root.tagNameText && root.status.suggestedTag)
            root.tagNameText = root.status.suggestedTag
          if (!root.status.initialized) root.tab = "setup"
          else if (!root.status.hasCommit) root.tab = "first"
          else if (root.status.projectMode === "existing" && (root.tab === "setup" || root.tab === "first")) root.tab = "review"
          else if (root.status.projectMode === "new" && root.tab === "first") root.tab = "changes"
          if (root.status.initialized && root.status.repoPath) root.repoPathText = root.status.repoPath
          if (root.status.dependencies && root.status.dependencies.git && root.status.dependencies.gitleaks)
            root.waitingForPackages = false
        } catch (e) {
          root.status = ({ initialized: false, error: strings.t("setup.statusUnavailable") })
        }
      }
    }
  }
  Process {
    id: configProc
    command: [root.cli, "config", "show", "--json"]
    stdout: StdioCollector {
      onStreamFinished: {
        try {
          root.configData = JSON.parse(text)
          if (!root.status.initialized && !repoPathField.activeFocus && root.configData.repoPath)
            root.repoPathText = root.configData.repoPath
        } catch (e) {}
      }
    }
  }
  Process {
    id: actionProc
    stdout: StdioCollector { onStreamFinished: if (text.trim() !== "") root.message = text.trim().slice(-1200) }
    stderr: StdioCollector { onStreamFinished: if (text.trim() !== "") root.message = text.trim().slice(-1200) }
    onExited: function(code) {
      if (code !== 0) root.waitingForPackages = false
      if (code !== 0 && root.message === "") root.message = strings.t("setup.actionFailed")
      if (code === 0 && root.message === "") root.message = strings.t("setup.done")
      if (code === 0 && root.confirmTag) root.confirmTag = false
      if (code === 0 && root.message.indexOf("package installer") >= 0) root.waitingForPackages = true
      root.refresh()
      if (root.hostWidget && root.hostWidget.refresh) root.hostWidget.refresh()
    }
  }
  Process {
    id: summaryProc
    command: [root.cli, "summary"]
    stdout: StdioCollector { onStreamFinished: { root.commitBody = text.trim(); root.message = strings.t("commit.summaryReady") } }
    stderr: StdioCollector { onStreamFinished: if (text.trim() !== "") root.message = text.trim().slice(-1200) }
    onExited: function(code) { if (code !== 0 && root.message === "") root.message = strings.t("commit.summaryFailed") }
  }
  Process {
    id: diffProc
    command: [root.cli, "diff", "--", ""]
    stdout: StdioCollector { onStreamFinished: root.diffPreview = text }
  }
  Timer {
    interval: 2500
    repeat: true
    running: root.waitingForPackages
    onTriggered: root.refresh()
  }

  Column {
    id: main
    width: parent.width
    spacing: Style.space(10)

    PanelHero {
      width: parent.width
      height: implicitHeight
      title: root.status.initialized
        ? (root.status.hasCommit ? strings.t("panel.title") : strings.t("setup.firstTitle"))
        : strings.t("setup.welcome")
      meta: root.status.initialized
        ? (root.status.hasCommit
            ? root.status.summary
            : strings.tn("setup.firstMeta", Number(root.status.pending || 0)).arg(Commons.I18n.formatNumber(Number(root.status.pending || 0))))
        : strings.t("setup.safeMeta")
      detail: root.status.initialized && root.status.projectMode === "existing" && root.status.differentCount > 0
        ? strings.tn("setup.conflictCount", Number(root.status.differentCount)).arg(Commons.I18n.formatNumber(root.status.differentCount)) : ""
      foreground: root.status.error ? Commons.Color.urgent : root.foreground
      iconComponent: Component {
        Text {
          textFormat: Text.PlainText
          text: root.status.error ? "󰅚" : (root.status.initialized ? "󰆓" : "󰋜")
          color: root.status.error ? Commons.Color.urgent : root.accent
          font.family: Style.font.family
          font.pixelSize: Style.font.display
        }
      }
      trailingControl: Component {
        PanelActionButton {
          iconText: "󰅖"
          tooltipText: strings.t("panel.close")
          foreground: root.foreground
          onClicked: root.close()
        }
      }
    }

    PanelSeparator { width: parent.width; height: implicitHeight; foreground: root.foreground }

    Row {
      visible: !!root.status.initialized && !!root.status.hasCommit && root.tab !== "review"
      spacing: Style.space(6)
      Button { text: strings.t("panel.changes"); selected: root.tab === "changes"; onClicked: root.tab = "changes" }
      Button { text: strings.t("panel.commitTab"); selected: root.tab === "commit"; onClicked: root.tab = "commit" }
      Button { text: strings.t("panel.settings"); selected: root.tab === "settings"; onClicked: { root.tab = "settings"; root.refresh() } }
    }

    Flickable {
      id: body
      width: parent.width
      height: Math.min(bodyColumn.implicitHeight, Style.space(570))
      contentWidth: width
      contentHeight: bodyColumn.implicitHeight
      clip: true
      boundsBehavior: Flickable.StopAtBounds
      flickableDirection: Flickable.VerticalFlick
      ScrollBar.vertical: ScrollBar { policy: body.contentHeight > body.height ? ScrollBar.AsNeeded : ScrollBar.AlwaysOff }

      Column {
        id: bodyColumn
        width: body.width
        spacing: Style.space(12)

        Column {
          visible: !root.status.initialized
          width: parent.width
          spacing: Style.space(12)

          BorderSurface {
            width: parent.width
            implicitHeight: depsColumn.implicitHeight + Style.space(24)
            height: implicitHeight
            color: Qt.rgba(root.foreground.r, root.foreground.g, root.foreground.b, 0.045)
            borderSpec: Border.controlSpec("normal", root.foreground, root.accent)
            Column {
              id: depsColumn
              anchors.fill: parent
              anchors.margins: Style.space(12)
              spacing: Style.space(7)
              PanelSectionHeader { text: strings.t("setup.requirements"); foreground: root.foreground }
              Text {
                width: parent.width
                textFormat: Text.PlainText
                text: strings.t("setup.requirementStatus")
                  .arg(root.status.dependencies && root.status.dependencies.git ? strings.t("setup.available") : strings.t("setup.missing"))
                  .arg(root.status.dependencies && root.status.dependencies.gitleaks ? strings.t("setup.available") : strings.t("setup.missing"))
                color: root.dim
                font.family: Style.font.family
                font.pixelSize: Style.font.body
                wrapMode: Text.Wrap
              }
              Text { width: parent.width; visible: root.status.hook === "other"; textFormat: Text.PlainText; text: strings.t("setup.hookPreserved"); color: root.dim; font.family: Style.font.family; font.pixelSize: Style.font.caption; wrapMode: Text.Wrap }
              Button {
                visible: !root.status.dependencies || !root.status.dependencies.git || !root.status.dependencies.gitleaks
                text: strings.t("setup.installRequirements")
                iconText: "󰚰"
                bordered: true
                onClicked: root.installRequirements()
              }
              Text { width: parent.width; visible: root.waitingForPackages; textFormat: Text.PlainText; text: strings.t("setup.installing"); color: root.dim; font.family: Style.font.family; font.pixelSize: Style.font.caption; wrapMode: Text.Wrap }
            }
          }

          BorderSurface {
            width: parent.width
            implicitHeight: createColumn.implicitHeight + Style.space(24)
            height: implicitHeight
            color: Qt.rgba(root.foreground.r, root.foreground.g, root.foreground.b, 0.045)
            borderSpec: Border.controlSpec("normal", root.foreground, root.accent)
            Column {
              id: createColumn
              anchors.fill: parent
              anchors.margins: Style.space(12)
              spacing: Style.space(8)
              PanelSectionHeader { text: strings.t("setup.newHeading"); foreground: root.foreground }
              Text { width: parent.width; textFormat: Text.PlainText; text: strings.t("setup.newDescription"); color: root.dim; font.family: Style.font.family; font.pixelSize: Style.font.body; wrapMode: Text.Wrap }
              TextField { id: repoPathField; width: parent.width; text: root.repoPathText; placeholderText: "~/.dotfiles"; onTextEdited: root.repoPathText = text }
              Button {
                text: strings.t("setup.createProject")
                iconText: "󰆓"
                bordered: true
                enabled: !!root.status.dependencies && !!root.status.dependencies.git && !!root.status.dependencies.gitleaks
                onClicked: root.startCreate()
              }
            }
          }

          BorderSurface {
            width: parent.width
            implicitHeight: connectColumn.implicitHeight + Style.space(24)
            height: implicitHeight
            color: Qt.rgba(root.foreground.r, root.foreground.g, root.foreground.b, 0.045)
            borderSpec: Border.controlSpec("normal", root.foreground, root.accent)
            Column {
              id: connectColumn
              anchors.fill: parent
              anchors.margins: Style.space(12)
              spacing: Style.space(8)
              PanelSectionHeader { text: strings.t("setup.existingHeading"); foreground: root.foreground }
              Text { width: parent.width; textFormat: Text.PlainText; text: strings.t("setup.existingDescription"); color: root.dim; font.family: Style.font.family; font.pixelSize: Style.font.body; wrapMode: Text.Wrap }
              TextField { width: parent.width; text: root.repoUrlText; placeholderText: strings.t("setup.urlPlaceholder"); onTextEdited: root.repoUrlText = text }
              TextField { width: parent.width; text: root.repoPathText; placeholderText: "~/.dotfiles"; onTextEdited: root.repoPathText = text }
              Button {
                text: strings.t("setup.connectProject")
                iconText: "󰌘"
                bordered: true
                enabled: !!root.status.dependencies && !!root.status.dependencies.git && !!root.status.dependencies.gitleaks
                onClicked: root.startConnect()
              }
            }
          }

          Text { width: parent.width; textFormat: Text.PlainText; text: strings.t("setup.noCheckout"); color: root.dim; font.family: Style.font.family; font.pixelSize: Style.font.caption; wrapMode: Text.Wrap }
        }

        Column {
          visible: !!root.status.initialized && !root.status.hasCommit
          width: parent.width
          spacing: Style.space(10)
          PanelSectionHeader { text: strings.t("setup.firstSection"); foreground: root.foreground }
          Text { width: parent.width; textFormat: Text.PlainText; text: strings.t("setup.firstDescription").arg(Commons.I18n.formatNumber(Number(root.status.pending || 0))); color: root.dim; font.family: Style.font.family; font.pixelSize: Style.font.body; wrapMode: Text.Wrap }
          Text { width: parent.width; textFormat: Text.PlainText; text: strings.t("setup.reviewGroups"); color: root.dim; font.family: Style.font.family; font.pixelSize: Style.font.caption; wrapMode: Text.Wrap }
          Text {
            visible: !!root.status.scanTruncated
            width: parent.width
            textFormat: Text.PlainText
            text: strings.t("setup.scanStopped").arg(root.status.scanTruncatedAt || "HOME")
            color: Commons.Color.urgent
            font.family: Style.font.family
            font.pixelSize: Style.font.caption
            wrapMode: Text.Wrap
          }
          Button {
            visible: !!root.status.scanTruncated && !!root.status.scanTruncatedAt && root.status.scanTruncatedAt !== "HOME"
            text: strings.t("setup.ignoreScannedFolder").arg(root.status.scanTruncatedAt)
            onClicked: root.run(["ignore-group", "--directory", root.status.scanTruncatedAt])
          }
          Text {
            visible: Number(root.status.skippedLargeFiles || 0) > 0
            width: parent.width
            textFormat: Text.PlainText
            text: strings.t("setup.skippedLarge").arg(Commons.I18n.formatNumber(Number(root.status.skippedLargeFiles || 0)))
            color: root.dim
            font.family: Style.font.family
            font.pixelSize: Style.font.caption
            wrapMode: Text.Wrap
          }
          Repeater {
            model: root.setupRows
            delegate: Row {
              id: setupRow
              required property var modelData
              width: body.width
              x: Style.space(12) * setupRow.modelData.depth
              spacing: Style.space(8)
              Text {
                width: parent.width - (setupRow.modelData.kind === "file" ? ignoreFile.width : ignoreGroup.width + groupToggle.width) - Style.space(20)
                textFormat: Text.PlainText
                text: setupRow.modelData.kind === "file" ? setupRow.modelData.path
                  : setupRow.modelData.key + " · " + strings.t("setup.groupCount").arg(Commons.I18n.formatNumber(setupRow.modelData.count))
                color: setupRow.modelData.kind === "file" ? root.dim : root.foreground
                font.family: Style.font.family
                font.pixelSize: setupRow.modelData.kind === "file" ? Style.font.caption : Style.font.body
                elide: Text.ElideMiddle
                anchors.verticalCenter: parent.verticalCenter
              }
              Button {
                id: groupToggle
                visible: setupRow.modelData.kind !== "file"
                text: root.expandedGroups[setupRow.modelData.kind === "home" ? "__home__" : setupRow.modelData.key] ? strings.t("setup.hideGroup") : strings.t("setup.reviewGroup")
                onClicked: root.toggleGroup(setupRow.modelData.kind === "home" ? "__home__" : setupRow.modelData.key)
              }
              Button {
                id: ignoreGroup
                visible: setupRow.modelData.kind !== "file"
                text: strings.t("setup.ignoreGroup")
                onClicked: root.ignoreSetupGroup(setupRow.modelData)
              }
              Button {
                id: ignoreFile
                visible: setupRow.modelData.kind === "file"
                text: strings.t("setup.ignoreFile")
                onClicked: root.run(["ignore", setupRow.modelData.path])
              }
            }
          }
          BorderSurface {
            width: parent.width
            implicitHeight: firstCommitColumn.implicitHeight + Style.space(24)
            height: implicitHeight
            color: Qt.rgba(root.accent.r, root.accent.g, root.accent.b, 0.07)
            borderSpec: Border.controlSpec("normal", root.accent, root.accent)
            Column {
              id: firstCommitColumn
              anchors.fill: parent
              anchors.margins: Style.space(12)
              spacing: Style.space(8)
              Text { width: parent.width; textFormat: Text.PlainText; text: strings.t("setup.firstConfirm"); color: root.foreground; font.family: Style.font.family; font.pixelSize: Style.font.body; wrapMode: Text.Wrap }
              Button { text: strings.t("setup.createFirstCommit"); iconText: "󰄬"; bordered: true; enabled: root.status.pending > 0 && !root.status.scanTruncated && root.status.dependencies && root.status.dependencies.gitleaks; onClicked: root.run(["commit-initial"]) }
            }
          }
        }

        Column {
          visible: root.tab === "review" && !!root.status.initialized && !!root.status.hasCommit
          width: parent.width
          spacing: Style.space(10)
          PanelSectionHeader { text: strings.t("review.heading"); foreground: root.foreground }
          Text { width: parent.width; textFormat: Text.PlainText; text: strings.t("review.description"); color: root.dim; font.family: Style.font.family; font.pixelSize: Style.font.body; wrapMode: Text.Wrap }
          Text { visible: root.status.differentCount === 0; width: parent.width; textFormat: Text.PlainText; text: strings.t("review.allResolved"); color: root.accent; font.family: Style.font.family; font.pixelSize: Style.font.body }
          Repeater {
            model: root.reviewItems
            delegate: BorderSurface {
              id: reviewCard
              required property var modelData
              width: body.width
              implicitHeight: reviewRow.implicitHeight + Style.space(20)
              height: implicitHeight
              color: Qt.rgba(root.foreground.r, root.foreground.g, root.foreground.b, 0.045)
              borderSpec: Border.controlSpec("normal", root.foreground, root.accent)
              Column {
                id: reviewRow
                anchors.fill: parent
                anchors.margins: Style.space(10)
                spacing: Style.space(7)
                Text { width: parent.width; textFormat: Text.PlainText; text: reviewCard.modelData.path; color: root.foreground; font.family: Style.font.family; font.pixelSize: Style.font.body; font.bold: true; wrapMode: Text.WrapAnywhere }
                Text { width: parent.width; textFormat: Text.PlainText; text: strings.t("review.state." + reviewCard.modelData.state); color: root.dim; font.family: Style.font.family; font.pixelSize: Style.font.caption; wrapMode: Text.Wrap }
                Row {
                  spacing: Style.space(6)
                  Button {
                    visible: ["different", "missing", "symlink"].indexOf(reviewCard.modelData.state) >= 0
                    text: reviewCard.modelData.state === "missing" ? strings.t("review.installMissing") : strings.t("review.installRemote")
                    bordered: true
                    onClicked: root.run(["install-remote", reviewCard.modelData.path])
                  }
                  Button {
                    visible: ["different", "missing", "symlink"].indexOf(reviewCard.modelData.state) >= 0
                    text: strings.t("review.keepLocal")
                    onClicked: root.run(["keep-local", reviewCard.modelData.path])
                  }
                  Button {
                    visible: reviewCard.modelData.state === "different"
                    text: strings.t("review.diff")
                    onClicked: { diffProc.command = [root.cli, "diff", reviewCard.modelData.path]; diffProc.running = true }
                  }
                }
              }
            }
          }
          Text { visible: !!root.status.reviewTruncated; width: parent.width; textFormat: Text.PlainText; text: strings.t("review.truncated"); color: root.dim; font.family: Style.font.family; font.pixelSize: Style.font.caption; wrapMode: Text.Wrap }
          TextArea { visible: root.diffPreview !== ""; width: parent.width; implicitHeight: Style.space(150); readOnly: true; text: root.diffPreview; wrapMode: TextEdit.NoWrap; font.family: "monospace" }
          Button { text: strings.t("review.manager"); bordered: true; onClicked: root.tab = "changes" }
        }

        Column {
          visible: !!root.status.hasCommit && root.tab === "changes"
          width: parent.width
          spacing: Style.space(8)
          PanelSectionHeader { text: strings.t("panel.currentChanges"); foreground: root.foreground }
          Text { width: parent.width; textFormat: Text.PlainText; text: root.status.pending ? strings.tn("panel.pending", Number(root.status.pending)).arg(Commons.I18n.formatNumber(root.status.pending)) : strings.t("panel.clean"); color: root.dim; font.family: Style.font.family; font.pixelSize: Style.font.body }
          Repeater {
            model: root.status.files || []
            delegate: Row {
              id: changedFile
              required property var modelData
              width: body.width
              spacing: Style.space(6)
              Text { width: parent.width - addButton.width - ignoreButton.width - discardButton.width - Style.space(30); textFormat: Text.PlainText; text: changedFile.modelData.path; color: root.foreground; font.family: Style.font.family; font.pixelSize: Style.font.body; elide: Text.ElideMiddle; anchors.verticalCenter: parent.verticalCenter; MouseArea { anchors.fill: parent; onClicked: { diffProc.command = [root.cli, "diff", changedFile.modelData.path]; diffProc.running = true } } }
              Button { id: addButton; visible: changedFile.modelData.untracked; text: strings.t("panel.add"); onClicked: root.run(["add", changedFile.modelData.path]) }
              Button { id: ignoreButton; visible: changedFile.modelData.untracked; text: strings.t("panel.ignore"); onClicked: root.run(["ignore", changedFile.modelData.path]) }
              Button { id: discardButton; visible: !changedFile.modelData.untracked; text: strings.t("panel.discard"); onClicked: root.run(["revert", changedFile.modelData.path]) }
            }
          }
          TextArea { visible: root.diffPreview !== ""; width: parent.width; implicitHeight: Style.space(130); readOnly: true; text: root.diffPreview; wrapMode: TextEdit.NoWrap; font.family: "monospace" }
        }

        Column {
          visible: !!root.status.hasCommit && root.tab === "commit"
          width: parent.width
          spacing: Style.space(8)
          PanelSectionHeader { text: strings.t("commit.heading"); foreground: root.foreground }
          Text { width: parent.width; textFormat: Text.PlainText; text: strings.t("commit.explain"); color: root.dim; font.family: Style.font.family; font.pixelSize: Style.font.body; wrapMode: Text.Wrap }
          Row {
            spacing: Style.space(6)
            Button { text: strings.t("commit.stage"); onClicked: root.run(["stage"]) }
            Button { text: strings.t("commit.generate"); bordered: true; onClicked: summaryProc.running = true }
            Button { text: strings.t("commit.custom"); onClicked: { root.commitTitle = new Date().toISOString().slice(0, 10); root.commitBody = "" } }
          }
          TextField { width: parent.width; text: root.commitTitle; placeholderText: strings.t("commit.title"); onTextEdited: root.commitTitle = text }
          TextArea { width: parent.width; text: root.commitBody; placeholderText: strings.t("commit.body"); implicitHeight: Style.space(130); wrapMode: TextEdit.Wrap; onTextChanged: root.commitBody = text }
          CheckBox { text: strings.t("commit.push"); checked: !!root.configData.autoPush; onToggled: root.saveSetting("autoPush", checked ? "true" : "false") }
          Button { text: strings.t("commit.commitNow"); iconText: "󰄬"; bordered: true; onClicked: { const args = ["commit", "--title", root.commitTitle, "--body", root.commitBody]; if (root.configData.autoPush) args.push("--push"); root.run(args) } }
        }

        Column {
          visible: !!root.status.hasCommit && root.tab === "settings"
          width: parent.width
          spacing: Style.space(8)
          PanelSectionHeader { text: strings.t("settings.knownGoodHeading"); foreground: root.foreground }
          Text { width: parent.width; textFormat: Text.PlainText; text: strings.t("settings.knownGoodHelp"); color: root.dim; font.family: Style.font.family; font.pixelSize: Style.font.body; wrapMode: Text.Wrap }
          Row {
            spacing: Style.space(6)
            TextField { width: Style.space(190); text: root.tagNameText; placeholderText: root.status.suggestedTag || "YYYY-MM-DD"; onTextEdited: root.tagNameText = text }
            Button { visible: !root.confirmTag; text: strings.t("settings.markKnownGood"); bordered: true; onClicked: root.confirmTag = true }
          }
          Row {
            visible: root.confirmTag
            spacing: Style.space(6)
            Text { text: strings.t("settings.confirmTag").arg(root.tagNameText.trim() || root.status.suggestedTag || "YYYY-MM-DD"); color: root.dim; font.family: Style.font.family; font.pixelSize: Style.font.caption; anchors.verticalCenter: parent.verticalCenter }
            Button { text: strings.t("settings.createTag"); onClicked: root.run(["tag-create", root.tagNameText.trim()]) }
            Button { text: strings.t("settings.cancel"); onClicked: root.confirmTag = false }
          }
          Text { width: parent.width; visible: (root.status.tags || []).length > 0; textFormat: Text.PlainText; text: strings.t("settings.tagsList").arg((root.status.tags || []).join(" · ")); color: root.dim; font.family: Style.font.family; font.pixelSize: Style.font.caption; wrapMode: Text.Wrap }
          Button { visible: (root.status.tags || []).length > 0 && !!root.status.remote && !!root.status.remote.url; text: strings.t("settings.pushTags"); onClicked: root.run(["tag-push"]) }
          PanelSeparator { width: parent.width; height: implicitHeight; foreground: root.foreground }
          PanelSectionHeader { text: strings.t("settings.profilesHeading"); foreground: root.foreground }
          Text { width: parent.width; textFormat: Text.PlainText; text: strings.t("settings.profilesHelp"); color: root.dim; font.family: Style.font.family; font.pixelSize: Style.font.body; wrapMode: Text.Wrap }
          Row {
            spacing: Style.space(6)
            ComboBox {
              id: branchSelector
              width: Style.space(155)
              model: root.status.branches || []
              currentIndex: Math.max(0, model.indexOf(root.branchChoice))
              onActivated: root.branchChoice = currentText
            }
            Button { text: strings.t("settings.switchBranch").arg(root.branchChoice || "…"); bordered: true; enabled: root.branchChoice !== "" && root.branchChoice !== (root.status.remote ? root.status.remote.branch : ""); onClicked: root.run(["branch-switch", root.branchChoice]) }
            Button { visible: !!root.status.remote && !!root.status.remote.branch && root.status.remote.branch !== (root.status.mainBranch || ""); text: strings.t("settings.mergeMain").arg(root.status.mainBranch || "main"); onClicked: root.run(["branch-merge-main"]) }
          }
          Row {
            spacing: Style.space(6)
            TextField { width: Style.space(155); text: root.branchNameText; placeholderText: strings.t("settings.branchNamePlaceholder"); onTextEdited: root.branchNameText = text }
            Button { text: strings.t("settings.createBranch"); enabled: root.branchNameText.trim() !== ""; onClicked: { const name = root.branchNameText.trim(); root.run(["branch-create", name]); root.branchChoice = name } }
          }
          Text { width: parent.width; textFormat: Text.PlainText; text: strings.t("settings.branchSafety"); color: root.dim; font.family: Style.font.family; font.pixelSize: Style.font.caption; wrapMode: Text.Wrap }
          PanelSeparator { width: parent.width; height: implicitHeight; foreground: root.foreground }
          PanelSectionHeader { text: strings.t("settings.remoteHeading"); foreground: root.foreground }
          Text {
            width: parent.width
            textFormat: Text.PlainText
            text: !root.status.remote || !root.status.remote.url
              ? strings.t("settings.remoteMissing")
              : (!root.status.remote.upstream
                  ? strings.t("settings.remoteNotPublished").arg(root.status.remote.branch || strings.t("settings.currentBranch"))
                  : strings.t("settings.remoteCounts").arg(root.status.remote.branch || "").arg(root.status.remote.ahead || 0).arg(root.status.remote.behind || 0))
            color: root.dim
            font.family: Style.font.family
            font.pixelSize: Style.font.body
            wrapMode: Text.Wrap
          }
          TextField { id: remoteUrlField; width: parent.width; text: root.remoteUrlText; placeholderText: "git@github.com:you/dotfiles.git"; onTextEdited: root.remoteUrlText = text }
          Row {
            spacing: Style.space(6)
            Button { text: strings.t("settings.saveRemote"); bordered: true; enabled: root.remoteUrlText.trim() !== ""; onClicked: root.run(["remote-set", root.remoteUrlText.trim()]) }
            Button { text: strings.t("settings.push"); enabled: !!root.status.remote && !!root.status.remote.url && !!root.status.hasCommit; onClicked: root.run(["push"]) }
            Button { text: strings.t("settings.pull"); enabled: !!root.status.remote && !!root.status.remote.url && !!root.status.hasCommit && Number(root.status.trackedPending || 0) === 0; onClicked: root.run(["pull"]) }
          }
          Text { width: parent.width; textFormat: Text.PlainText; text: strings.t("settings.remoteHelp"); color: root.dim; font.family: Style.font.family; font.pixelSize: Style.font.caption; wrapMode: Text.Wrap }
          PanelSeparator { width: parent.width; height: implicitHeight; foreground: root.foreground }
          PanelSectionHeader { text: strings.t("settings.aiHeading"); foreground: root.foreground }
          ComboBox {
            width: parent.width
            model: ["auto", "ollama", "gemini", "gemini-api", "claude", "anthropic-api", "codex", "sgpt", "llm", "openai", "xai", "custom"]
            Component.onCompleted: currentIndex = Math.max(0, model.indexOf(root.configData.provider || "auto"))
            onActivated: root.saveSetting("provider", currentText)
          }
          TextField { width: parent.width; text: root.configData.model || ""; placeholderText: strings.t("settings.model"); onEditingFinished: root.saveSetting("model", text) }
          TextField { width: parent.width; text: root.configData.command || ""; placeholderText: strings.t("settings.command"); onEditingFinished: root.saveSetting("command", text) }
          Button { text: strings.t("settings.testAI"); onClicked: root.run(["summary", "--test"]) }
          PanelSeparator { width: parent.width; height: implicitHeight; foreground: root.foreground }
          PanelSectionHeader { text: strings.t("settings.scheduleHeading"); foreground: root.foreground }
          ComboBox {
            width: parent.width
            model: ["off", "daily", "weekly", "monthly"]
            Component.onCompleted: currentIndex = Math.max(0, model.indexOf(root.configData.schedule || "off"))
            onActivated: root.saveSetting("schedule", currentText)
          }
          TextField { width: parent.width; text: root.configData.time || "20:00"; placeholderText: strings.t("settings.time"); onEditingFinished: root.saveSetting("time", text) }
          Text {
            width: parent.width
            textFormat: Text.PlainText
            text: root.status.hook === "omadot" ? strings.t("settings.scanOn") : (root.status.hook === "other" ? strings.t("settings.scanOther") : strings.t("settings.scanMissing"))
            color: root.status.hook === "omadot" ? root.accent : root.dim
            font.family: Style.font.family
            font.pixelSize: Style.font.body
            wrapMode: Text.Wrap
          }
          Text {
            width: parent.width
            textFormat: Text.PlainText
            text: root.status.shellAlias ? strings.t("settings.aliasOn") : strings.t("settings.aliasOff")
            color: root.dim
            font.family: Style.font.family
            font.pixelSize: Style.font.body
            wrapMode: Text.Wrap
          }
          Button { visible: !root.status.shellAlias; text: strings.t("settings.addAlias"); onClicked: root.run(["install-alias"]) }
          Button { visible: root.status.hook === "missing"; text: strings.t("settings.enableScan"); bordered: true; onClicked: root.run(["install-hook"]) }
          Text { visible: !!root.status.lastRun; width: parent.width; textFormat: Text.PlainText; text: strings.t("settings.lastCommit").arg(root.status.lastRun).arg(root.status.lastStatus === 0 ? strings.t("settings.success") : strings.t("settings.failed")) + "\n" + root.status.lastOutput; color: root.dim; font.family: Style.font.family; font.pixelSize: Style.font.caption; wrapMode: Text.Wrap }
        }
      }
    }

    Text {
      visible: root.message !== ""
      width: parent.width
      textFormat: Text.PlainText
      text: root.message
      color: root.message.indexOf("error") >= 0 || root.message.indexOf("Error") >= 0 ? Commons.Color.urgent : root.dim
      font.family: Style.font.family
      font.pixelSize: Style.font.caption
      wrapMode: Text.Wrap
    }
  }

  Component.onCompleted: refresh()
}
// qmllint enable missing-property
