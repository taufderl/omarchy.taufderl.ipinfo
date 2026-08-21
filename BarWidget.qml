import QtQuick
import Quickshell
import Quickshell.Io
import qs.Ui
import "Model.js" as IPInfo

BarWidget {
    id: root
    moduleName: "taufderl.ipinfo"

    // Settings — the shell only ever assigns the whole `settings` object
    // (see Bar.qml's injectProps), never individual properties, so each
    // value has to be pulled out (and defaulted) via the base's setting().
    readonly property int pollSeconds: Number(root.setting("pollSeconds", 300)) || 300
    readonly property bool showLoopback: root.setting("showLoopback", false) === true
    readonly property bool showIPv6: root.setting("showIPv6", true) !== false

    property var interfaces: []
    property var publicInfo: null
    property bool loading: false
    property string lastError: ""

    readonly property string primaryIPv4: IPInfo.firstIPv4(root.interfaces)

    readonly property bool opened: panelLoader.item
        ? panelLoader.item.opened === true
        : false
    readonly property bool popoutSwitchClosing: panelLoader.item
        ? panelLoader.item.popoutSwitchClosing === true
        : false

    function open() {
        if (panelLoader.item) panelLoader.item.open()
    }

    function close() {
        if (panelLoader.item) panelLoader.item.close()
    }

    function toggle() {
        if (panelLoader.item) panelLoader.item.toggle()
    }

    function closeForPopoutSwitch() {
        if (panelLoader.item) panelLoader.item.closeForPopoutSwitch()
    }

    function injectPanel() {
        if (!panelLoader.item) return
        panelLoader.item.bar = root.bar
        panelLoader.item.anchorItem = button
        panelLoader.item.hostWidget = root
        panelLoader.item.interfaces = Qt.binding(function() { return root.interfaces })
        panelLoader.item.publicInfo = Qt.binding(function() { return root.publicInfo })
        panelLoader.item.loading = Qt.binding(function() { return root.loading })
        panelLoader.item.lastError = Qt.binding(function() { return root.lastError })
    }

    function refreshInterfaces() {
        if (ifaceProc.running) return
        ifaceProc.running = true
    }

    function refreshPublicInfo() {
        root.loading = true
        IPInfo.fetchPublicInfo(function(info, error) {
            root.loading = false
            if (info) {
                root.publicInfo = info
                root.lastError = ""
            } else {
                root.lastError = error || "Failed to reach ipinfo.io"
            }
        })
    }

    function refresh() {
        refreshInterfaces()
        refreshPublicInfo()
    }

    implicitWidth: button.implicitWidth
    implicitHeight: button.implicitHeight

    onBarChanged: injectPanel()
    onSettingsChanged: injectPanel()

    Component.onCompleted: refresh()

    Process {
        id: ifaceProc
        running: false
        command: ["ip", "-j", "addr", "show"]
        stdout: StdioCollector {
            id: ifaceStdout
            waitForEnd: true
            onStreamFinished: {
                root.interfaces = IPInfo.parseInterfaces(text, {
                    showLoopback: root.showLoopback,
                    showIPv6: root.showIPv6
                })
            }
        }
    }

    Timer {
        interval: Math.max(30, root.pollSeconds) * 1000
        running: true
        repeat: true
        triggeredOnStart: false
        onTriggered: root.refresh()
    }

    Loader {
        id: panelLoader
        active: true
        source: Qt.resolvedUrl("Panel.qml")
        visible: false
        onLoaded: {
            root.injectPanel()
            Qt.callLater(root.injectPanel)
        }
    }

    Connections {
        target: panelLoader.item
        ignoreUnknownSignals: true
        function onRefreshRequested() { root.refresh() }
    }

    WidgetButton {
        id: button
        anchors.fill: parent
        bar: root.bar
        text: "🌐 " + (root.publicInfo && root.publicInfo.ip
            ? root.publicInfo.ip
            : (root.loading ? "…" : (root.lastError ? "⚠" : "–")))
        tooltipText: root.lastError.length > 0
            ? root.lastError
            : (root.publicInfo
                ? "Public: " + root.publicInfo.ip +
                  (root.publicInfo.city ? " (" + root.publicInfo.city + ", " + root.publicInfo.country + ")" : "") +
                  (root.primaryIPv4 ? "\nLocal: " + root.primaryIPv4 : "")
                : "Fetching IP info…")
        onPressed: function(buttonCode) {
            if (buttonCode === Qt.LeftButton) root.toggle()
        }
    }
}
