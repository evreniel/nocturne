pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Window

Item {
    id: root
    width: Screen.width
    height: Screen.height

    property color surface: "#0B0E13"
    property color surfaceContainer: "#141922"
    property color textPrimary: "#E8E4DD"
    property color textMuted: "#9AA3B2"
    property color outline: "#3B4454"
    property color primary: "#EA5367"
    property color textInverse: "#180407"
    property color hover: "#1C222C"
    property color error: "#FF6B6B"
    property real u: Math.min(width / 1920, height / 1080)
    property int sessionIndex: sessionModel.lastIndex
    property string userName: userModel.lastUser
    property string statusText: ""

    ListModel {
        id: powerModel
        ListElement { glyph: "\u23FB"; label: "Shutdown"; action: "powerOff" }
        ListElement { glyph: "\u21BB"; label: "Reboot"; action: "reboot" }
        ListElement { glyph: "\u23F8"; label: "Suspend"; action: "suspend" }
        ListElement { glyph: "\u2299"; label: "Hibernate"; action: "hibernate" }
    }

    Connections {
        target: sddm
        function onLoginFailed() {
            root.statusText = "Login failed. Check your password and try again."
            passwordField.text = ""
            passwordField.forceActiveFocus()
        }
    }

    function attemptLogin() {
        if (passwordField.text.length === 0) {
            root.statusText = "Enter your password"
            passwordField.forceActiveFocus()
            return
        }
        root.statusText = ""
        sddm.login(userNameField.text, passwordField.text, root.sessionIndex)
    }

    function cycleSession() {
        if (sessionModel.count > 0) {
            root.sessionIndex = (root.sessionIndex + 1) % sessionModel.count
        }
    }

    Rectangle {
        anchors.fill: parent
        color: root.surface
    }

    onWidthChanged: gridCanvas.requestPaint()
    onHeightChanged: gridCanvas.requestPaint()

    Timer {
        id: clockTimer
        interval: 1000
        running: true
        repeat: true
        property date now: new Date()
        onTriggered: now = new Date()
        Component.onCompleted: now = new Date()
    }

    Item {
        id: leftPane
        anchors.left: parent.left
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        width: root.width * 0.56

        Item {
            id: formArea
            x: Math.max(36 * root.u, leftPane.width * 0.16)
            y: 140 * root.u
            width: Math.min(400 * root.u, leftPane.width * 0.56)
            height: leftPane.height - y

            Text {
                id: clockText
                anchors.left: parent.left
                anchors.top: parent.top
                color: root.textPrimary
                font.pixelSize: Math.round(128 * root.u)
                font.bold: true
                font.letterSpacing: -3 * root.u
                text: Qt.formatTime(clockTimer.now, "HH:mm")
            }

            Text {
                id: dateText
                anchors.left: parent.left
                anchors.top: clockText.bottom
                anchors.topMargin: 10 * root.u
                color: root.textMuted
                font.pixelSize: Math.round(26 * root.u)
                font.bold: true
                text: Qt.formatDate(clockTimer.now, "dddd d MMMM")
            }

            Item {
                id: loginForm
                anchors.left: parent.left
                anchors.top: dateText.bottom
                anchors.topMargin: 210 * root.u
                width: parent.width
                height: 210 * root.u

                Rectangle {
                    id: userField
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.top: parent.top
                    height: 44 * root.u
                    radius: height / 2
                    color: root.surfaceContainer
                    border.color: userNameField.activeFocus ? root.primary : root.outline
                    border.width: Math.max(1, root.u)

                    Canvas {
                        id: userIcon
                        anchors.left: parent.left
                        anchors.leftMargin: 14 * root.u
                        anchors.verticalCenter: parent.verticalCenter
                        width: 18 * root.u
                        height: 18 * root.u
                        onPaint: {
                            var ctx = getContext("2d")
                            ctx.reset()
                            ctx.strokeStyle = root.textMuted
                            ctx.lineWidth = Math.max(1.5, 1.6 * root.u)
                            ctx.beginPath()
                            ctx.arc(width * 0.5, height * 0.3, width * 0.2, 0, Math.PI * 2)
                            ctx.stroke()
                            ctx.beginPath()
                            ctx.arc(width * 0.5, height * 1.02, width * 0.38, Math.PI * 1.1, Math.PI * 1.9)
                            ctx.stroke()
                        }
                    }

                    TextInput {
                        id: userNameField
                        anchors.left: parent.left
                        anchors.leftMargin: 44 * root.u
                        anchors.right: parent.right
                        anchors.rightMargin: 18 * root.u
                        anchors.verticalCenter: parent.verticalCenter
                        text: root.userName
                        color: root.textPrimary
                        selectionColor: root.primary
                        selectedTextColor: root.textInverse
                        font.pixelSize: Math.round(17 * root.u)
                        selectByMouse: true
                        focus: root.userName.length === 0
                        KeyNavigation.tab: passwordField
                        onAccepted: passwordField.forceActiveFocus()
                    }
                }

                Rectangle {
                    id: passwordBox
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.top: userField.bottom
                    anchors.topMargin: 14 * root.u
                    height: 44 * root.u
                    radius: height / 2
                    color: root.surfaceContainer
                    border.color: passwordField.activeFocus ? root.primary : root.outline
                    border.width: Math.max(1, root.u)

                    Canvas {
                        id: keyIcon
                        anchors.left: parent.left
                        anchors.leftMargin: 12 * root.u
                        anchors.verticalCenter: parent.verticalCenter
                        width: 20 * root.u
                        height: 20 * root.u
                        onPaint: {
                            var ctx = getContext("2d")
                            ctx.reset()
                            ctx.strokeStyle = root.textMuted
                            ctx.lineWidth = Math.max(1.5, 1.6 * root.u)
                            ctx.beginPath()
                            ctx.arc(width * 0.32, height * 0.42, width * 0.2, 0, Math.PI * 2)
                            ctx.stroke()
                            ctx.beginPath()
                            ctx.moveTo(width * 0.47, height * 0.56)
                            ctx.lineTo(width * 0.88, height * 0.92)
                            ctx.moveTo(width * 0.68, height * 0.76)
                            ctx.lineTo(width * 0.78, height * 0.66)
                            ctx.moveTo(width * 0.79, height * 0.85)
                            ctx.lineTo(width * 0.88, height * 0.76)
                            ctx.stroke()
                        }
                    }

                    TextInput {
                        id: passwordField
                        anchors.left: parent.left
                        anchors.leftMargin: 44 * root.u
                        anchors.right: parent.right
                        anchors.rightMargin: 18 * root.u
                        anchors.verticalCenter: parent.verticalCenter
                        echoMode: TextInput.Password
                        passwordCharacter: "*"
                        color: root.textPrimary
                        selectionColor: root.primary
                        selectedTextColor: root.textInverse
                        font.pixelSize: Math.round(17 * root.u)
                        selectByMouse: true
                        focus: root.userName.length > 0
                        KeyNavigation.tab: userNameField
                        onAccepted: root.attemptLogin()
                    }
                }

                Rectangle {
                    id: loginButton
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.top: passwordBox.bottom
                    anchors.topMargin: 16 * root.u
                    height: 44 * root.u
                    radius: height / 2
                    color: loginMouse.pressed ? Qt.darker(root.primary, 1.15)
                        : loginMouse.containsMouse ? Qt.lighter(root.primary, 1.08) : root.primary

                    Text {
                        anchors.centerIn: parent
                        color: root.textInverse
                        font.pixelSize: Math.round(16 * root.u)
                        font.bold: true
                        text: "Login"
                    }

                    MouseArea {
                        id: loginMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.attemptLogin()
                    }
                }

                Text {
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.top: loginButton.bottom
                    anchors.topMargin: 12 * root.u
                    color: root.error
                    font.pixelSize: Math.round(14 * root.u)
                    horizontalAlignment: Text.AlignHCenter
                    text: root.statusText
                    visible: root.statusText.length > 0
                }
            }
        }

        Item {
            id: powerRow
            anchors.left: formArea.left
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 150 * root.u
            width: formArea.width
            height: 76 * root.u

            Row {
                anchors.horizontalCenter: parent.horizontalCenter
                spacing: Math.round(28 * root.u)

                Repeater {
                    model: powerModel

                    delegate: Item {
                        id: powerDelegate
                        required property string glyph
                        required property string label
                        required property string action
                        width: 64 * root.u
                        height: 76 * root.u
                        property bool available: {
                            if (action === "powerOff") return sddm.canPowerOff
                            if (action === "reboot") return sddm.canReboot
                            if (action === "suspend") return sddm.canSuspend
                            return sddm.canHibernate
                        }

                        Rectangle {
                            id: powerCircle
                            anchors.horizontalCenter: parent.horizontalCenter
                            anchors.top: parent.top
                            width: 38 * root.u
                            height: 38 * root.u
                            radius: width / 2
                            color: powerMouse.containsMouse ? root.hover : "transparent"
                            border.color: parent.available ? root.outline : root.surfaceContainer
                            border.width: Math.max(1, root.u)

                            Text {
                                anchors.centerIn: parent
                                color: parent.parent.available ? root.textMuted : root.outline
                                font.pixelSize: Math.round(20 * root.u)
                                text: powerDelegate.glyph
                            }

                            MouseArea {
                                id: powerMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                enabled: parent.parent.available
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    if (powerDelegate.action === "powerOff") sddm.powerOff()
                                    else if (powerDelegate.action === "reboot") sddm.reboot()
                                    else if (powerDelegate.action === "suspend") sddm.suspend()
                                    else if (powerDelegate.action === "hibernate") sddm.hibernate()
                                }
                            }
                        }

                        Text {
                            anchors.horizontalCenter: parent.horizontalCenter
                            anchors.top: powerCircle.bottom
                            anchors.topMargin: 8 * root.u
                            color: parent.available ? root.textMuted : root.outline
                            font.pixelSize: Math.round(11 * root.u)
                            text: powerDelegate.label
                        }
                    }
                }
            }
        }

        Text {
            anchors.left: formArea.left
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 84 * root.u
            color: root.textMuted
            font.pixelSize: Math.round(13 * root.u)
            text: sessionModel.count > 0
                ? "Session (" + (root.sessionIndex + 1) + " of " + sessionModel.count + ")"
                : "Session"

            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: root.cycleSession()
            }
        }

        Text {
            anchors.left: formArea.left
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 54 * root.u
            color: root.textMuted
            font.pixelSize: Math.round(13 * root.u)
            text: "Virtual Keyboard (off)"
        }
    }

    Item {
        id: rightPane
        anchors.left: leftPane.right
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.bottom: parent.bottom

        Canvas {
            id: gridCanvas
            anchors.fill: parent
            opacity: 1
            onPaint: {
                var ctx = getContext("2d")
                ctx.reset()
                ctx.lineWidth = Math.max(1, 1.2 * root.u)
                var cx = width * 0.53
                var cy = height * 0.5
                var vanishX = width * 0.69
                var vanishY = height * 0.47
                for (var i = 0; i < 6; i++) {
                    var scale = 0.92 - i * 0.145
                    var hw = Math.min(width, height) * 0.49 * scale
                    var hh = hw * 0.86
                    var mix = i * 0.055
                    var left = cx - hw
                    var right = cx + hw
                    var top = cy - hh
                    var bottom = cy + hh
                    ctx.strokeStyle = i % 2 === 0
                        ? "rgba(234, 83, 103, 0.30)"
                        : "rgba(59, 68, 84, 0.95)"
                    ctx.beginPath()
                    ctx.moveTo(left + (vanishX - left) * mix, top + (vanishY - top) * mix)
                    ctx.lineTo(right + (vanishX - right) * mix, top + (vanishY - top) * mix)
                    ctx.lineTo(right + (vanishX - right) * mix, bottom + (vanishY - bottom) * mix)
                    ctx.lineTo(left + (vanishX - left) * mix, bottom + (vanishY - bottom) * mix)
                    ctx.closePath()
                    ctx.stroke()
                    var innerMix = mix + 0.12
                    ctx.beginPath()
                    ctx.moveTo(left + (vanishX - left) * innerMix, top + (vanishY - top) * innerMix)
                    ctx.lineTo(right + (vanishX - right) * innerMix, top + (vanishY - top) * innerMix)
                    ctx.stroke()
                }
                ctx.strokeStyle = "rgba(234, 83, 103, 0.18)"
                ctx.beginPath()
                ctx.moveTo(cx, 0)
                ctx.lineTo(vanishX, vanishY)
                ctx.lineTo(cx, height)
                ctx.moveTo(0, cy)
                ctx.lineTo(vanishX, vanishY)
                ctx.lineTo(width, cy)
                ctx.stroke()
            }
        }

        Rectangle {
            id: artFrame
            anchors.centerIn: parent
            width: Math.min(parent.width * 0.68, parent.height * 0.78)
            height: width * 1.08
            color: root.surfaceContainer
            border.color: root.outline
            border.width: Math.max(1, root.u)
            radius: 4 * root.u
            clip: true

            Image {
                anchors.fill: parent
                anchors.margins: 6 * root.u
                source: "Ellen.png"
                fillMode: Image.PreserveAspectCrop
                horizontalAlignment: Image.AlignHCenter
                verticalAlignment: Image.AlignVCenter
                asynchronous: true
                cache: true
            }

            Rectangle {
                anchors.fill: parent
                color: "transparent"
                border.color: root.outline
                border.width: Math.max(1, root.u)
                radius: 4 * root.u
            }
        }
    }
}
