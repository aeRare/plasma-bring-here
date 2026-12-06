import QtQuick
import QtQuick.Controls as QQC
import QtQuick.Layouts
import org.kde.plasma.plasmoid
import org.kde.plasma.plasma5support as Support
import "windowFilter.js" as WindowFilter

PlasmoidItem {
    id: root
    property string pending: ""
    property string destination: ""
    property string topology: ""
    property bool byMonitor: false
    property string message: ""
    property var windows: []
    property string searchQuery: ""
    readonly property var filteredWindows: WindowFilter.matchWindows(windows, searchQuery)
    readonly property var monitorGroups: {
        const groups = new Map()
        for (const w of windows) {
            if (!groups.has(w.from)) groups.set(w.from, [])
            groups.get(w.from).push(w.id)
        }
        return Array.from(groups.keys()).sort().map(from => ({from: from, ids: groups.get(from)}))
    }
    property bool moving: false
    property int requestNumber: 0
    readonly property string instanceNonce: Date.now().toString(36) + Math.random().toString(36).slice(2)

    function errorMessage(code) {
        switch (code) {
        case "err_screen": return i18n("Could not uniquely identify the panel screen.")
        case "err_changed": return i18n("The window or destination changed. Refresh the list.")
        case "err_batch_changed": return i18n("The screens or windows changed. Refresh before moving.")
        case "err_move": return i18n("Move not confirmed. Check the destination before trying again.")
        case "err_request": return i18n("KWin could not complete the request.")
        case "err_receiver": return i18n("Could not register the local reply handler.")
        case "err_busy": return i18n("Another panel is querying KWin. Try again.")
        case "err_load": return i18n("KWin did not load the widget action.")
        case "err_route": return i18n("KWin did not assign a dedicated path to the widget.")
        case "err_timeout": return i18n("KWin did not respond. Check where the window is before trying again.")
        case "err_geometry": return i18n("Invalid panel geometry.")
        case "err_selection": return i18n("Invalid selection.")
        case "err_helper": return i18n("Could not contact KWin. Check the session log.")
        default: return i18n("Could not contact KWin. Check the session log.")
        }
    }

    function quoteShell(value) {
        return "'" + value.replace(/'/g, "'\\''") + "'"
    }

    function request(selection, batch) {
        if (pending !== "") return
        batch = batch || null
        const helperUrl = Qt.resolvedUrl("../code/request.py").toString()
        if (!helperUrl.startsWith("file:///")) {
            message = i18n("The local widget installation could not be found.")
            return
        }
        const g = screenGeometry
        moving = selection !== null || batch !== null
        message = moving ? i18n("Moving…") : i18n("Looking for windows…")
        windows = []
        const args = JSON.stringify({rect: [g.x, g.y, g.width, g.height], select: selection, batch: batch,
                                     nonce: instanceNonce + ":" + (++requestNumber)})
        pending = "/usr/bin/python3 " + quoteShell(decodeURIComponent(helperUrl.slice(7))) + " " + quoteShell(args)
        engine.connectSource(pending)
        watchdog.restart()
    }

    onExpandedChanged: {
        if (expanded) {
            searchQuery = ""
            request(null)
        }
    }

    Support.DataSource {
        id: engine
        engine: "executable"
        connectedSources: []
        interval: 0
        onNewData: (source, data) => {
            if (source !== root.pending || data["exit code"] === undefined) return
            disconnectSource(source)
            root.pending = ""
            watchdog.stop()
            try {
                if (data["exit code"] !== 0) throw new Error("helper")
                const result = JSON.parse(data.stdout)
                if (!result.ok) {
                    root.message = root.errorMessage(result.error)
                } else {
                    root.destination = result.destination
                    root.topology = result.topology || ""
                    root.windows = (result.windows || []).map(w => ({
                        id: w.id, from: w.from, title: w.title || i18n("Untitled window")
                    }))
                    if (result.moved !== undefined) {
                        root.message = result.failed ? i18n("Moved: %1 · Unconfirmed: %2", result.moved, result.failed)
                                                     : i18n("Windows moved: %1", result.moved)
                    } else {
                        root.message = root.moving ? i18n("Window moved.") : (root.windows.length ? "" : i18n("No movable windows on other screens."))
                        if (root.moving) root.expanded = false
                    }
                }
            } catch (_) {
                root.message = i18n("Could not run the request. Check the widget requirements.")
            }
        }
    }

    Timer {
        id: watchdog
        interval: 14000
        onTriggered: {
            engine.disconnectSource(root.pending)
            root.pending = ""
            root.message = i18n("No response. Check the destination before trying again.")
        }
    }

    compactRepresentation: QQC.ToolButton {
        icon.name: "window-duplicate"
        text: i18n("Bring Here")
        display: QQC.AbstractButton.IconOnly
        Accessible.name: text
        onClicked: root.expanded = !root.expanded
    }

    fullRepresentation: ColumnLayout {
        Layout.minimumWidth: 320
        Layout.minimumHeight: 250
        Layout.preferredWidth: 420
        Layout.preferredHeight: 320
        spacing: 8

        QQC.Label {
            Layout.fillWidth: true
            text: root.destination ? i18n("Bring to %1", root.destination) : i18n("Bring Here")
            textFormat: Text.PlainText
            font.bold: true
        }
        QQC.TabBar {
            id: tabs
            Layout.fillWidth: true
            Component.onCompleted: currentIndex = root.byMonitor ? 1 : 0
            onCurrentIndexChanged: root.byMonitor = currentIndex === 1
            QQC.TabButton { text: i18n("Windows") }
            QQC.TabButton { text: i18n("By monitor") }
        }
        QQC.Label {
            Layout.fillWidth: true
            wrapMode: Text.Wrap
            textFormat: Text.PlainText
            text: root.message || (root.byMonitor ? i18n("Choose a source monitor.")
                  : root.windows.length > 0 && root.filteredWindows.length === 0
                    ? i18n("No matches.") : i18n("Tap the window you want to bring here."))
        }
        RowLayout {
            Layout.fillWidth: true
            visible: !root.byMonitor
            QQC.TextField {
                Layout.fillWidth: true
                placeholderText: i18n("Filter by window or screen")
                Accessible.name: placeholderText
                text: root.searchQuery
                onTextEdited: root.searchQuery = text
            }
            QQC.ToolButton {
                visible: root.searchQuery.length > 0
                icon.name: "edit-clear"
                text: i18n("Clear filter")
                display: QQC.AbstractButton.IconOnly
                Accessible.name: text
                onClicked: root.searchQuery = ""
            }
        }
        QQC.ScrollView {
            Layout.fillWidth: true
            Layout.fillHeight: true
            ListView {
                id: list
                clip: true
                model: root.byMonitor ? root.monitorGroups : root.filteredWindows
                onModelChanged: positionViewAtBeginning()
                delegate: QQC.ItemDelegate {
                    id: row
                    required property var modelData
                    width: list.width
                    height: 52
                    text: root.byMonitor ? i18n("%1 · Bring here (%2)", modelData.from, (modelData.ids || []).length)
                                         : modelData.title + " · " + modelData.from
                    contentItem: QQC.Label {
                        text: row.text
                        textFormat: Text.PlainText
                        elide: Text.ElideRight
                        verticalAlignment: Text.AlignVCenter
                    }
                    onClicked: {
                        if (root.byMonitor)
                            root.request(null, {from: modelData.from, to: root.destination,
                                                ids: modelData.ids, topology: root.topology})
                        else
                            root.request({id: modelData.id, from: modelData.from, to: root.destination})
                    }
                }
            }
        }
        QQC.Button {
            text: i18n("Refresh")
            enabled: root.pending === ""
            onClicked: root.request(null)
        }
    }
}
