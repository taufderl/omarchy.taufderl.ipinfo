import QtQuick
import Quickshell
import qs.Commons
import qs.Ui

Panel {
    id: root
    moduleName: "taufderl.ipinfo"
    manageIpc: false

    // bar.barForeground (the base Panel's root.barForeground) is tuned for
    // the bar's own background and went invisible against this popup's
    // surface on some themes. Color.popups.text — nominally the "correct"
    // token for a popup surface — also came out invisible here, for reasons
    // not worth chasing further. bar.foreground is what tadl.homeserver
    // uses for the same purpose and is proven to work, so this mirrors that.
    readonly property color contentForeground: root.bar ? root.bar.foreground : Color.foreground
    readonly property color contentUrgent: root.bar ? root.bar.urgent : Color.urgent

    property var anchorItem: null
    property var hostWidget: null

    property var interfaces: []
    property var publicInfo: null
    property bool loading: false
    property string lastError: ""

    property var publicInfoV6: null
    property bool loadingV6: false
    property bool showPublicIP: true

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
                        color: root.contentForeground
                        font.family: root.bar ? root.bar.fontFamily : Style.font.family
                        font.pixelSize: Style.font.subtitle
                        font.bold: true
                        wrapMode: Text.WordWrap
                    }

                    Text {
                        id: refreshLabel
                        text: root.loading ? "⏳" : "⟳"
                        color: root.contentForeground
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
                    color: root.contentUrgent
                    font.pixelSize: 11
                    wrapMode: Text.WordWrap
                }

                // ---- Public IP ----------------------------------------
                Column {
                    id: publicIPSection
                    visible: root.showPublicIP
                    width: parent.width
                    spacing: Style.space(10)

                Text {
                    width: parent.width
                    text: "Public IP"
                    color: root.contentForeground
                    opacity: 0.7
                    font.pixelSize: 11
                    font.bold: true
                }

                Text {
                    visible: !root.publicInfo && !root.publicInfoV6 && !root.loading && !root.loadingV6
                    width: parent.width
                    text: "Not fetched yet."
                    color: root.contentForeground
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
                            textFormat: Text.PlainText
                            color: root.contentForeground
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
                            foreground: root.contentForeground
                            fontFamily: root.bar ? root.bar.fontFamily : Style.font.family
                            onClicked: root.copyToClipboard(root.publicInfo ? (root.publicInfo.ip || "") : "")
                        }
                    }

                    Text {
                        width: parent.width
                        visible: root.loadingV6
                        text: "Checking for public IPv6…"
                        color: root.contentForeground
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
                            textFormat: Text.PlainText
                            color: root.contentForeground
                            font.family: root.bar ? root.bar.fontFamily : Style.font.family
                            font.pixelSize: 12
                            font.bold: true
                            wrapMode: Text.WrapAnywhere
                        }

                        PanelActionButton {
                            id: publicV6CopyBtn
                            iconText: "󰆏"
                            tooltipText: "Copy public IPv6"
                            foreground: root.contentForeground
                            fontFamily: root.bar ? root.bar.fontFamily : Style.font.family
                            onClicked: root.copyToClipboard(root.publicInfoV6 ? (root.publicInfoV6.ip || "") : "")
                        }
                    }

                    Text {
                        width: parent.width
                        visible: !root.publicInfoV6 && !root.loadingV6
                        text: "No public IPv6 detected."
                        color: root.contentForeground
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
                        textFormat: Text.PlainText
                        color: root.contentForeground
                        opacity: 0.85
                        font.pixelSize: 13
                        topPadding: Style.space(4)
                        wrapMode: Text.WordWrap
                    }

                    Text {
                        width: parent.width
                        visible: root.publicInfo && !!root.publicInfo.org
                        text: root.publicInfo ? (root.publicInfo.org || "") : ""
                        textFormat: Text.PlainText
                        color: root.contentForeground
                        opacity: 0.7
                        font.pixelSize: 12
                        wrapMode: Text.WordWrap
                    }
                }

                Text {
                    width: parent.width
                    text: "Public IP data: ipinfo.io"
                    color: root.contentForeground
                    opacity: 0.5
                    font.pixelSize: 10
                    wrapMode: Text.WordWrap
                }

                Rectangle {
                    width: parent.width
                    height: 1
                    color: root.contentForeground
                    opacity: 0.1
                }

                } // publicIPSection

                // ---- Local interfaces --------------------------------
                Text {
                    width: parent.width
                    text: "Local interfaces"
                    color: root.contentForeground
                    opacity: 0.7
                    font.pixelSize: 11
                    font.bold: true
                }

                Text {
                    visible: root.interfaces.length === 0
                    width: parent.width
                    text: "No interfaces found."
                    color: root.contentForeground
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
                                textFormat: Text.PlainText
                                color: root.contentForeground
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
                                    textFormat: Text.PlainText
                                    color: root.contentForeground
                                    opacity: 0.85
                                    font.family: root.bar ? root.bar.fontFamily : Style.font.family
                                    font.pixelSize: 12
                                    wrapMode: Text.WrapAnywhere
                                }

                                PanelActionButton {
                                    id: addrCopyBtn
                                    iconText: "󰆏"
                                    tooltipText: "Copy address"
                                    foreground: root.contentForeground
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
