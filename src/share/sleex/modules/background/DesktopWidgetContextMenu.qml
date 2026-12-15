pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.modules.common
import SleexUiKit.Widgets
import SleexUiKit.Appearance

Item {
    id: widgetMenu

    anchors.fill: parent
    z: 999
    visible: false

    property real menuX: 0
    property real menuY: 0
    property var targetWidget: null

    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        onPressed: widgetMenu.close()
    }

    Rectangle {
        id: popupBackground
        readonly property real padding: 4

        x: widgetMenu.menuX
        y: widgetMenu.menuY

        color: Appearance.m3colors.m3background
        radius: Appearance.rounding.windowRounding
        border.width: 1
        border.color: Appearance.colors.colLayer0Border
        clip: true

        implicitWidth: menuLayout.implicitWidth + padding * 2
        implicitHeight: menuLayout.implicitHeight + padding * 2
        width: implicitWidth
        height: implicitHeight

        opacity: widgetMenu.visible ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: 150 } }

        ColumnLayout {
            id: menuLayout
            anchors.fill: parent
            anchors.margins: popupBackground.padding
            spacing: 0

            RippleButton {
                Layout.fillWidth: true
                buttonRadius: popupBackground.radius - popupBackground.padding

                contentItem: RowLayout {
                    spacing: 8
                    anchors.fill: parent
                    anchors.margins: 12
                    MaterialSymbol {
                        text: "delete"
                        iconSize: 20
                        color: Appearance.colors.colError
                    }
                    StyledText {
                        text: qsTr("Remove widget")
                        color: Appearance.colors.colError
                        Layout.fillWidth: true
                    }
                }

                onClicked: {
                    if (widgetMenu.targetWidget) {
                        widgetMenu.targetWidget.requestDelete()
                    }
                    widgetMenu.close()
                }
            }
        }
    }

    function openAt(widget, mouseX, mouseY, parentW, parentH) {
        targetWidget = widget
        menuX = Math.min(mouseX, parentW - popupBackground.implicitWidth)
        menuY = Math.min(mouseY, parentH - popupBackground.implicitHeight)
        visible = true
    }

    function close() {
        visible = false
        targetWidget = null
    }
}
