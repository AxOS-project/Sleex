pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.modules.common
import qs.modules.desktopWidgets
import SleexUiKit.Widgets
import SleexUiKit.Appearance

Item {
    id: root

    property int cardWidth: 340
    property int cardHeight: 600
    property int cornerSize: Appearance.rounding.screenRounding ?? 20
    property bool previewsActive: false
    property bool dropToRemoveActive: false
    required property real screenWidth
    required property real screenHeight

    signal widgetDragStarted(var widgetData, real sceneX, real sceneY)
    signal widgetDragMoved(real sceneX, real sceneY)
    signal widgetDragEnded(var widgetData, real sceneX, real sceneY)
    signal widgetToggleRequested(var widgetData)

    width: cardWidth
    height: cardHeight + cornerSize * 2

    // Sticked inverted corner above the drawer on the right edge
    RoundCorner {
        id: topRightInvertedCorner
        anchors.right: parent.right
        anchors.bottom: mainCard.top
        size: root.cornerSize
        corner: cornerEnum.bottomRight
        color: Appearance.colors.colLayer0
    }

    // Sticked inverted corner below the drawer on the right edge
    RoundCorner {
        id: bottomRightInvertedCorner
        anchors.right: parent.right
        anchors.top: mainCard.bottom
        size: root.cornerSize
        corner: cornerEnum.topRight
        color: Appearance.colors.colLayer0
    }

    Rectangle {
        id: mainCard
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        width: root.cardWidth
        height: root.cardHeight
        antialiasing: true
        color: Appearance.colors.colLayer0
        topLeftRadius: Appearance.rounding.large ?? 24
        bottomLeftRadius: Appearance.rounding.large ?? 24

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: 18
            spacing: 14

            // Header
            RowLayout {
                Layout.fillWidth: true
                spacing: 10

                MaterialSymbol {
                    text: "widgets"
                    iconSize: 22
                    color: Appearance.colors.colPrimary
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 1

                    StyledText {
                        text: qsTr("Widget Store")
                        font.pixelSize: Appearance.font.pixelSize.large
                        font.weight: Font.DemiBold
                        color: Appearance.colors.colOnLayer0
                    }

                    StyledText {
                        text: qsTr("Drag widgets onto your desktop")
                        font.pixelSize: Appearance.font.pixelSize.smaller
                        color: Appearance.colors.colSubtext
                    }
                }
            }

            // Scrollable list of available widgets
            StyledFlickable {
                Layout.fillWidth: true
                Layout.fillHeight: true
                contentHeight: widgetsColumn.implicitHeight
                clip: true

                ColumnLayout {
                    id: widgetsColumn
                    width: parent.width
                    spacing: 12

                    Repeater {
                        model: WidgetRegistry.availableWidgets

                        delegate: WidgetStoreCard {
                            required property var modelData
                            Layout.fillWidth: true
                            widgetData: modelData
                            isPlaced: Boolean(WidgetRegistry.placedWidgets[modelData.id]?.enabled)
                            previewsActive: root.previewsActive
                            screenWidth: root.screenWidth
                            screenHeight: root.screenHeight

                            onDragStarted: (data, sx, sy) => root.widgetDragStarted(data, sx, sy)
                            onDragMoved: (sx, sy) => root.widgetDragMoved(sx, sy)
                            onDragEnded: (data, sx, sy) => root.widgetDragEnded(data, sx, sy)
                            onToggleRequested: (data) => root.widgetToggleRequested(data)
                        }
                    }
                }
            }
        }

        // Drop-to-remove overlay when dragging an active desktop widget over the store
        Rectangle {
            anchors.fill: parent
            anchors.margins: 12
            radius: Appearance.rounding.normal
            visible: root.dropToRemoveActive
            color: Appearance.colors.colErrorContainer
            border.width: 2
            border.color: Appearance.colors.colError

            ColumnLayout {
                anchors.centerIn: parent
                spacing: 10

                MaterialSymbol {
                    Layout.alignment: Qt.AlignHCenter
                    text: "delete"
                    iconSize: 40
                    color: Appearance.colors.colOnErrorContainer
                }

                StyledText {
                    Layout.alignment: Qt.AlignHCenter
                    text: qsTr("Drop to remove widget")
                    font.pixelSize: Appearance.font.pixelSize.large
                    font.weight: Font.Medium
                    color: Appearance.colors.colOnErrorContainer
                }
            }
        }
    }
}
