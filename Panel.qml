import QtQuick
import Quickshell
import qs.Commons
import qs.Ui

Panel {
    id: root
    moduleName: "taufderl.ipinfo"
    manageIpc: false

    property var anchorItem: null
    property var hostWidget: null

    property var interfaces: []
    property var publicInfo: null
    property bool loading: false
    property string lastError: ""

    signal refreshRequested()

    function open() {
        root.controller.show()
    }

    function close() {
        root.controller.hide()
    }

    function switchPanel(direction) {
        if (root.bar && typeof root.bar.switchPanelFrom === "function")
            return root.bar.switchPanelFrom(root.hostWidget || root, direction)
        return false
    }

    function addressLine(iface) {
        return iface.addresses.map(function(a) { return a.address }).join(", ")
    }

    KeyboardPanel {
        id: panel
        anchorItem: root.anchorItem
        owner: root.hostWidget || root
        bar: root.bar
        open: root.opened
        focusTarget: keyCatcher
        contentWidth: panel.fittedContentWidth(Style.space(340))
        contentHeight: panel.fittedContentHeight(content.implicitHeight)

        PanelKeyCatcher {
            id: keyCatcher
            anchors.fill: parent
            onCloseRequested: root.close()
            onTabRequested: function(direction) { root.switchPanel(direction) }

            Column {
                id: content
                width: parent.width
                spacing: Style.space(10)

                Row {
                    width: parent.width
                    spacing: Style.space(8)

                    Text {
                        width: parent.width - refreshLabel.width - Style.space(8)
                        text: "🌐 IP Info"
                        color: root.barForeground
                        font.family: root.bar ? root.bar.fontFamily : Style.font.family
                        font.pixelSize: Style.font.subtitle
                        font.bold: true
                        wrapMode: Text.WordWrap
                    }

                    Text {
                        id: refreshLabel
                        text: root.loading ? "⏳" : "⟳"
                        color: root.barForeground
                        font.pixelSize: Style.font.subtitle

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.refreshRequested()
                        }
                    }
                }

                Text {
                    visible: root.lastError.length > 0
                    width: parent.width
                    text: root.lastError
                    color: "#ff5555"
                    font.pixelSize: 11
                    wrapMode: Text.WordWrap
                }

                // ---- Local interfaces --------------------------------
                Text {
                    width: parent.width
                    text: "Local interfaces"
                    color: root.barForeground
                    opacity: 0.7
                    font.pixelSize: 11
                    font.bold: true
                }

                Text {
                    visible: root.interfaces.length === 0
                    width: parent.width
                    text: "No interfaces found."
                    color: root.barForeground
                    opacity: 0.7
                    font.pixelSize: 13
                }

                Repeater {
                    model: root.interfaces

                    Row {
                        width: content.width
                        spacing: Style.space(6)

                        Rectangle {
                            width: 8
                            height: 8
                            radius: 4
                            color: modelData.up ? "#50fa7b" : "#6272a4"
                            anchors.verticalCenter: parent.verticalCenter
                        }

                        Text {
                            width: parent.width - 14
                            text: modelData.name + "  " + root.addressLine(modelData)
                            color: root.barForeground
                            font.family: root.bar ? root.bar.fontFamily : Style.font.family
                            font.pixelSize: 13
                            wrapMode: Text.WordWrap
                        }
                    }
                }

                Rectangle {
                    width: parent.width
                    height: 1
                    color: root.barForeground
                    opacity: 0.1
                }

                // ---- Public IP ----------------------------------------
                Text {
                    width: parent.width
                    text: "Public IP"
                    color: root.barForeground
                    opacity: 0.7
                    font.pixelSize: 11
                    font.bold: true
                }

                Text {
                    visible: !root.publicInfo && !root.loading
                    width: parent.width
                    text: "Not fetched yet."
                    color: root.barForeground
                    opacity: 0.7
                    font.pixelSize: 13
                }

                Column {
                    visible: root.publicInfo !== null
                    width: parent.width
                    spacing: Style.space(2)

                    Text {
                        width: parent.width
                        text: root.publicInfo ? root.publicInfo.ip || "" : ""
                        color: root.barForeground
                        font.family: root.bar ? root.bar.fontFamily : Style.font.family
                        font.pixelSize: 15
                        font.bold: true
                    }

                    Text {
                        width: parent.width
                        visible: root.publicInfo && (root.publicInfo.city || root.publicInfo.region || root.publicInfo.country)
                        text: root.publicInfo
                            ? [root.publicInfo.city, root.publicInfo.region, root.publicInfo.country].filter(function(s) { return s && s.length > 0 }).join(", ")
                            : ""
                        color: root.barForeground
                        opacity: 0.85
                        font.pixelSize: 13
                        wrapMode: Text.WordWrap
                    }

                    Text {
                        width: parent.width
                        visible: root.publicInfo && !!root.publicInfo.org
                        text: root.publicInfo ? (root.publicInfo.org || "") : ""
                        color: root.barForeground
                        opacity: 0.7
                        font.pixelSize: 12
                        wrapMode: Text.WordWrap
                    }
                }

                Text {
                    width: parent.width
                    text: "Public IP data: ipinfo.io"
                    color: root.barForeground
                    opacity: 0.5
                    font.pixelSize: 10
                    wrapMode: Text.WordWrap
                }
            }
        }
    }
}
