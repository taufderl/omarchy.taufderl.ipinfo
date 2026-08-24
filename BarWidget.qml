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
    readonly property bool showPublicIP: root.setting("showPublicIP", true) !== false
    readonly property bool showLoopback: root.setting("showLoopback", false) === true
    readonly property bool showIPv6: root.setting("showIPv6", true) !== false
    readonly property bool showDocker: root.setting("showDocker", false) === true

    property var interfaces: []
    property var publicInfo: null
    property bool loading: false
    property string lastError: ""

    property var publicInfoV6: null
    property bool loadingV6: false
    property string lastErrorV6: ""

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
        panelLoader.item.publicInfoV6 = Qt.binding(function() { return root.publicInfoV6 })
        panelLoader.item.loadingV6 = Qt.binding(function() { return root.loadingV6 })
        panelLoader.item.showPublicIP = Qt.binding(function() { return root.showPublicIP })
    }

    function refreshInterfaces() {
        if (ifaceProc.running) return
        ifaceProc.running = true
    }

    function refreshPublicInfo() {
        if (!root.showPublicIP) return
        if (root.loading) return
        root.loading = true
        publicInfoProc.command = IPInfo.curlArgsV4()
        publicInfoProc.running = true
    }

    // v6.ipinfo.io only answers over IPv6, so failing here is the normal,
    // unremarkable case on an IPv4-only network — errors are tracked but
    // never surfaced as loudly as the v4 fetch's.
    function refreshPublicInfoV6() {
        if (!root.showPublicIP) return
        if (root.loadingV6) return
        root.loadingV6 = true
        publicInfoV6Proc.command = IPInfo.curlArgsV6()
        publicInfoV6Proc.running = true
    }

    function refresh() {
        refreshInterfaces()
        refreshPublicInfo()
        refreshPublicInfoV6()
    }

    // Settings are the only way this flips at runtime (there's no separate
    // UI toggle) — clearing stale results here means turning the lookup
    // back on doesn't briefly show the last data fetched before it was
    // disabled, and turning it off doesn't leave a stale error/IP behind
    // for a section the panel is about to hide.
    onShowPublicIPChanged: {
        if (root.showPublicIP) {
            root.refreshPublicInfo()
            root.refreshPublicInfoV6()
        } else {
            root.publicInfo = null
            root.publicInfoV6 = null
            root.lastError = ""
            root.lastErrorV6 = ""
        }
    }

    implicitWidth: button.implicitWidth
    implicitHeight: button.implicitHeight

    onBarChanged: injectPanel()
    onSettingsChanged: injectPanel()

    Component.onCompleted: refresh()

    // Piped through `head -c` (IPInfo.ifaceCommand()) so the producer itself
    // is capped — a swapped-out/hostile `ip` can't grow the shared shell by
    // flooding stdout; see Model.js's MAX_IFACE_BYTES.
    Process {
        id: ifaceProc
        running: false
        command: IPInfo.ifaceCommand()
        stdout: StdioCollector {
            id: ifaceStdout
            waitForEnd: true
            onStreamFinished: {
                root.interfaces = IPInfo.parseInterfaces(text, {
                    showLoopback: root.showLoopback,
                    showIPv6: root.showIPv6,
                    showDocker: root.showDocker
                })
            }
        }
    }

    property string _publicInfoOutput: ""
    property string _publicInfoV6Output: ""

    // curl (not XMLHttpRequest) so a hostile/chunked response can actually
    // be aborted mid-download by --max-filesize instead of only being
    // rejected after QML has already buffered all of it — see Model.js's
    // curlArgsFor()/interpretCurlResult().
    Process {
        id: publicInfoProc
        command: []
        stdout: StdioCollector { id: publicInfoStdout; waitForEnd: true; onStreamFinished: root._publicInfoOutput = text }
        onExited: function(exitCode) {
            root.loading = false
            var result = IPInfo.interpretCurlResult(exitCode, String(publicInfoStdout.text || root._publicInfoOutput || ""), "ipinfo.io")
            if (result.info) {
                root.publicInfo = result.info
                root.lastError = ""
            } else {
                root.lastError = result.error || "Failed to reach ipinfo.io"
            }
        }
    }

    Process {
        id: publicInfoV6Proc
        command: []
        stdout: StdioCollector { id: publicInfoV6Stdout; waitForEnd: true; onStreamFinished: root._publicInfoV6Output = text }
        onExited: function(exitCode) {
            root.loadingV6 = false
            var result = IPInfo.interpretCurlResult(exitCode, String(publicInfoV6Stdout.text || root._publicInfoV6Output || ""), "v6.ipinfo.io")
            if (result.info) {
                root.publicInfoV6 = result.info
                root.lastErrorV6 = ""
            } else {
                root.publicInfoV6 = null
                root.lastErrorV6 = result.error || "Failed to reach v6.ipinfo.io"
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
        text: "󰇧"
        tooltipText: root.lastError.length > 0
            ? root.lastError
            : (root.publicInfo
                ? "Public: " + root.publicInfo.ip +
                  (root.publicInfo.city ? " (" + root.publicInfo.city + ", " + root.publicInfo.country + ")" : "") +
                  (root.publicInfoV6 ? "\nPublic IPv6: " + root.publicInfoV6.ip : "") +
                  (root.primaryIPv4 ? "\nLocal: " + root.primaryIPv4 : "")
                : "Fetching IP info…")
        onPressed: function(buttonCode) {
            if (buttonCode === Qt.LeftButton) root.toggle()
        }
    }
}
