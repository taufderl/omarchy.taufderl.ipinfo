import QtQuick
import Quickshell
import qs.Commons
import qs.Ui

Panel {
    id: root
    moduleName: "taufderl.ipinfo"
    manageIpc: false

    // Text here uses Color.popups.text, not root.barForeground: this panel
    // renders on Color.popups.background (see KeyboardPanel), a different
    // surface than the bar. barForeground is tuned for the bar's own
    // background and can go low-contrast against the popup surface on
    // themes with bar transparency enabled.

    property var anchorItem: null
    property var hostWidget: null

    property var interfaces: []
    property var publicInfo: null
    property bool loading: false
    property string lastError: ""

    property var publicInfoV6: null
    property bool loadingV6: false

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

    function copyToClipboard(value) {
        var text = String(value || "")
        if (text === "") return
        Util.execDetached("printf %s " + Util.shellQuote(text) + " | wl-copy")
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
                        color: Color.popups.text
                        font.family: root.bar ? root.bar.fontFamily : Style.font.family
                        font.pixelSize: Style.font.subtitle
                        font.bold: true
                        wrapMode: Text.WordWrap
                    }

                    Text {
                        id: refreshLabel
                        text: root.loading ? "⏳" : "⟳"
                        color: Color.popups.text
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
                    color: Color.urgent
                    font.pixelSize: 11
                    wrapMode: Text.WordWrap
                }

                // ---- Public IP ----------------------------------------
                Text {
                    width: parent.width
                    text: "Public IP"
                    color: Color.popups.text
                    opacity: 0.7
                    font.pixelSize: 11
                    font.bold: true
                }

                Text {
                    visible: !root.publicInfo && !root.publicInfoV6 && !root.loading && !root.loadingV6
                    width: parent.width
                    text: "Not fetched yet."
                    color: Color.popups.text
                    opacity: 0.7
                    font.pixelSize: 13
                }

                Column {
                    visible: root.publicInfo !== null || root.publicInfoV6 !== null
                    width: parent.width
                    spacing: Style.space(2)

                    Row {
                        width: parent.width
                        spacing: Style.space(6)

                        Text {
                            width: parent.width - publicCopyBtn.width - Style.space(6)
                            text: root.publicInfo ? root.publicInfo.ip || "" : ""
                            color: Color.popups.text
                            font.family: root.bar ? root.bar.fontFamily : Style.font.family
                            font.pixelSize: 14
                            font.bold: true
                            wrapMode: Text.WrapAnywhere
                        }

                        PanelActionButton {
                            id: publicCopyBtn
                            visible: root.publicInfo && !!root.publicInfo.ip
                            iconText: "󰆏"
                            tooltipText: "Copy public IP"
                            foreground: Color.popups.text
                            fontFamily: root.bar ? root.bar.fontFamily : Style.font.family
                            onClicked: root.copyToClipboard(root.publicInfo ? (root.publicInfo.ip || "") : "")
                        }
                    }

                    Text {
                        width: parent.width
                        visible: root.loadingV6
                        text: "Checking for public IPv6…"
                        color: Color.popups.text
                        opacity: 0.6
                        font.pixelSize: 12
                    }

                    Row {
                        width: parent.width
                        visible: root.publicInfoV6 !== null
                        spacing: Style.space(6)

                        Text {
                            width: parent.width - publicV6CopyBtn.width - Style.space(6)
                            text: root.publicInfoV6 ? root.publicInfoV6.ip || "" : ""
                            color: Color.popups.text
                            font.family: root.bar ? root.bar.fontFamily : Style.font.family
                            font.pixelSize: 12
                            font.bold: true
                            wrapMode: Text.WrapAnywhere
                        }

                        PanelActionButton {
                            id: publicV6CopyBtn
                            iconText: "󰆏"
                            tooltipText: "Copy public IPv6"
                            foreground: Color.popups.text
                            fontFamily: root.bar ? root.bar.fontFamily : Style.font.family
                            onClicked: root.copyToClipboard(root.publicInfoV6 ? (root.publicInfoV6.ip || "") : "")
                        }
                    }

                    Text {
                        width: parent.width
                        visible: !root.publicInfoV6 && !root.loadingV6
                        text: "No public IPv6 detected."
                        color: Color.popups.text
                        opacity: 0.6
                        font.pixelSize: 12
                        wrapMode: Text.WordWrap
                    }

                    Text {
                        width: parent.width
                        visible: root.publicInfo && (root.publicInfo.city || root.publicInfo.region || root.publicInfo.country)
                        text: root.publicInfo
                            ? [root.publicInfo.city, root.publicInfo.region, root.publicInfo.country].filter(function(s) { return s && s.length > 0 }).join(", ")
                            : ""
                        color: Color.popups.text
                        opacity: 0.85
                        font.pixelSize: 13
                        topPadding: Style.space(4)
                        wrapMode: Text.WordWrap
                    }

                    Text {
                        width: parent.width
                        visible: root.publicInfo && !!root.publicInfo.org
                        text: root.publicInfo ? (root.publicInfo.org || "") : ""
                        color: Color.popups.text
                        opacity: 0.7
                        font.pixelSize: 12
                        wrapMode: Text.WordWrap
                    }
                }

                Text {
                    width: parent.width
                    text: "Public IP data: ipinfo.io"
                    color: Color.popups.text
                    opacity: 0.5
                    font.pixelSize: 10
                    wrapMode: Text.WordWrap
                }

                Rectangle {
                    width: parent.width
                    height: 1
                    color: Color.popups.text
                    opacity: 0.1
                }

                // ---- Local interfaces --------------------------------
                Text {
                    width: parent.width
                    text: "Local interfaces"
                    color: Color.popups.text
                    opacity: 0.7
                    font.pixelSize: 11
                    font.bold: true
                }

                Text {
                    visible: root.interfaces.length === 0
                    width: parent.width
                    text: "No interfaces found."
                    color: Color.popups.text
                    opacity: 0.7
                    font.pixelSize: 13
                }

                Repeater {
                    model: root.interfaces

                    Column {
                        id: ifaceBlock
                        width: content.width
                        spacing: Style.space(2)
                        property var iface: modelData

                        Row {
                            spacing: Style.space(6)

                            Rectangle {
                                width: 8
                                height: 8
                                radius: 4
                                color: ifaceBlock.iface.up ? "#50fa7b" : "#6272a4"
                                anchors.verticalCenter: parent.verticalCenter
                            }

                            Text {
                                text: ifaceBlock.iface.name
                                color: Color.popups.text
                                font.family: root.bar ? root.bar.fontFamily : Style.font.family
                                font.pixelSize: 13
                                font.bold: true
                            }
                        }

                        Repeater {
                            model: ifaceBlock.iface.addresses

                            Row {
                                width: ifaceBlock.width
                                spacing: Style.space(6)

                                Text {
                                    width: parent.width - addrCopyBtn.width - Style.space(6)
                                    text: modelData.address
                                    color: Color.popups.text
                                    opacity: 0.85
                                    font.family: root.bar ? root.bar.fontFamily : Style.font.family
                                    font.pixelSize: 12
                                    wrapMode: Text.WrapAnywhere
                                }

                                PanelActionButton {
                                    id: addrCopyBtn
                                    iconText: "󰆏"
                                    tooltipText: "Copy address"
                                    foreground: Color.popups.text
                                    fontFamily: root.bar ? root.bar.fontFamily : Style.font.family
                                    onClicked: root.copyToClipboard(modelData.address)
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
