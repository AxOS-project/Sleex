pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Effects
import QtQuick.Layouts
import qs.modules.common
import SleexUiKit.Widgets
import SleexUiKit.Appearance

Rectangle {
    id: root

    required property var widgetData
    required property bool isPlaced
    required property bool previewsActive
    required property real screenWidth
    required property real screenHeight

    signal dragStarted(var widgetData, real sceneX, real sceneY)
    signal dragMoved(real sceneX, real sceneY)
    signal dragEnded(var widgetData, real sceneX, real sceneY)
    signal toggleRequested(var widgetData)

    implicitHeight: cardColumn.implicitHeight + 24
    radius: Appearance.rounding.normal
    color: (!root.isPlaced && cardDragArea.containsMouse) ? Appearance.colors.colLayer1Hover : Appearance.colors.colLayer1
    border.width: 1
    border.color: Appearance.colors.colLayer0Border

    Behavior on color { ColorAnimation { duration: 120 } }

    ColumnLayout {
        id: cardColumn
        anchors.fill: parent
        anchors.margins: 12
        spacing: 10

        // Live scaled preview container
        Rectangle {
            id: previewBox
            Layout.fillWidth: true
            Layout.preferredHeight: 112
            radius: Appearance.rounding.small
            color: Appearance.colors.colLayer2
            clip: true

            Loader {
                id: previewLoader
                anchors.centerIn: parent
                active: root.previewsActive
                asynchronous: true
                source: root.widgetData.componentUrl
                opacity: root.isPlaced ? 0.35 : 1.0
                layer.enabled: root.isPlaced
                layer.effect: MultiEffect {
                    saturation: -1.0
                }

                Behavior on opacity { NumberAnimation { duration: 150 } }

                onLoaded: {
                    if (!item) return
                    item.previewMode = true
                    item.screenWidth = root.screenWidth
                    item.screenHeight = root.screenHeight
                }

                scale: {
                    if (!item || item.implicitWidth <= 0 || item.implicitHeight <= 0)
                        return root.widgetData.previewScale ?? 0.45
                    const maxW = previewBox.width - 20
                    const maxH = previewBox.height - 16
                    const fitScale = Math.min(maxW / item.implicitWidth, maxH / item.implicitHeight)
                    return Math.min(fitScale, root.widgetData.previewScale ?? 0.55)
                }
            }

            // Drag handle overlay over the preview box
            MouseArea {
                id: cardDragArea
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: root.isPlaced
                    ? Qt.ArrowCursor
                    : (pressed ? Qt.ClosedHandCursor : Qt.OpenHandCursor)

                property bool dragActive: false
                property real pressX: 0
                property real pressY: 0

                onPressed: (mouse) => {
                    if (root.isPlaced || mouse.button !== Qt.LeftButton) {
                        mouse.accepted = false
                        return
                    }
                    pressX = mouse.x
                    pressY = mouse.y
                    dragActive = false
                }

                onPositionChanged: (mouse) => {
                    if (!pressed || root.isPlaced) return
                    const pt = cardDragArea.mapToItem(null, mouse.x, mouse.y)
                    if (!dragActive) {
                        const dist = Math.hypot(mouse.x - pressX, mouse.y - pressY)
                        if (dist >= 6) {
                            dragActive = true
                            root.dragStarted(root.widgetData, pt.x, pt.y)
                        }
                    } else {
                        root.dragMoved(pt.x, pt.y)
                    }
                }

                onReleased: (mouse) => {
                    if (dragActive) {
                        const pt = cardDragArea.mapToItem(null, mouse.x, mouse.y)
                        dragActive = false
                        root.dragEnded(root.widgetData, pt.x, pt.y)
                    }
                }

                onCanceled: {
                    if (dragActive) {
                        dragActive = false
                        root.dragEnded(root.widgetData, -1, -1)
                    }
                }
            }

            // Subtle grayed-out placed badge in top-right of preview
            Rectangle {
                visible: root.isPlaced
                anchors.top: parent.top
                anchors.right: parent.right
                anchors.margins: 8
                implicitWidth: badgeRow.implicitWidth + 12
                implicitHeight: badgeRow.implicitHeight + 6
                radius: height / 2
                color: Appearance.colors.colLayer1
                border.width: 1
                border.color: Appearance.colors.colLayer0Border

                RowLayout {
                    id: badgeRow
                    anchors.centerIn: parent
                    spacing: 4

                    MaterialSymbol {
                        text: "check"
                        iconSize: 13
                        color: Appearance.colors.colSubtext
                    }

                    StyledText {
                        text: qsTr("Placed")
                        font.pixelSize: 11
                        font.weight: Font.Medium
                        color: Appearance.colors.colSubtext
                    }
                }
            }
        }

        // Info + quick add/remove action row
        RowLayout {
            Layout.fillWidth: true
            spacing: 10

            MaterialSymbol {
                text: root.widgetData.icon ?? "widgets"
                iconSize: 20
                color: root.isPlaced ? Appearance.colors.colSubtext : Appearance.colors.colOnLayer1
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 2

                StyledText {
                    Layout.fillWidth: true
                    text: root.widgetData.name ?? ""
                    font.pixelSize: Appearance.font.pixelSize.normal
                    font.weight: Font.Medium
                    color: root.isPlaced ? Appearance.colors.colSubtext : Appearance.colors.colOnLayer1
                    elide: Text.ElideRight
                }

                StyledText {
                    Layout.fillWidth: true
                    text: root.isPlaced ? qsTr("Active on desktop") : (root.widgetData.description ?? "")
                    font.pixelSize: Appearance.font.pixelSize.smaller
                    color: Appearance.colors.colSubtext
                    elide: Text.ElideRight
                }
            }

            RippleButton {
                implicitWidth: 34
                implicitHeight: 34
                buttonRadius: height / 2
                colBackground: root.isPlaced ? Appearance.colors.colErrorContainer : Appearance.colors.colPrimaryContainer
                colBackgroundHover: root.isPlaced ? Appearance.colors.colErrorContainer : Appearance.colors.colPrimaryContainerHover
                Accessible.name: root.isPlaced ? qsTr("Remove %1").arg(root.widgetData.name) : qsTr("Add %1").arg(root.widgetData.name)

                contentItem: MaterialSymbol {
                    anchors.centerIn: parent
                    text: root.isPlaced ? "delete" : "add"
                    iconSize: 18
                    color: root.isPlaced ? Appearance.colors.colOnErrorContainer : Appearance.colors.colOnPrimaryContainer
                }

                onClicked: root.toggleRequested(root.widgetData)
            }
        }
    }
}
