pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import QtQuick.Shapes
import qs.modules.common
import SleexUiKit.Widgets
import SleexUiKit.Appearance
import "../common/widgets/widgetCanvas"

AbstractWidget {
    id: root

    property string iconName: "memory"
    property string primaryValue: "0%"
    property string titleText: ""
    property string subtitleText: ""
    property real defaultXRatio: 0.5
    property real defaultYRatio: 0.5

    x: root.previewMode ? 0 : (WidgetRegistry.widgetX(root.widgetId, root.screenWidth * root.defaultXRatio) - implicitWidth / 2)
    y: root.previewMode ? 0 : (WidgetRegistry.widgetY(root.widgetId, root.screenHeight * root.defaultYRatio) - implicitHeight / 2)
    draggable: !root.previewMode && !Config.options.background.widgetsLocked

    implicitWidth: pillCard.width
    implicitHeight: pillCard.height

    function commitPosition() {
        WidgetRegistry.updatePosition(root.widgetId, root.x + root.implicitWidth / 2, root.y + root.implicitHeight / 2)
    }

    function requestDelete() {
        WidgetRegistry.removeWidget(root.widgetId)
    }

    StyledRectangularShadow {
        target: pillCard
        z: -1
    }

    Rectangle {
        id: pillCard
        width: Math.max(296, pillRow.implicitWidth + 36)
        height: 88
        radius: height / 2
        color: Appearance.colors.colLayer0
        antialiasing: true

        RowLayout {
            id: pillRow
            anchors.verticalCenter: parent.verticalCenter
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.leftMargin: 16
            anchors.rightMargin: 24
            spacing: 16

            // Material 3 Expressive 4-lobe scalloped icon badge
            Item {
                id: cloverBadge
                Layout.preferredWidth: 58
                Layout.preferredHeight: 58

                Rectangle {
                    anchors.fill: parent
                    radius: parent.width / 2
                    color: Appearance.colors.colPrimary
                }

                MaterialSymbol {
                    anchors.centerIn: parent
                    text: root.iconName
                    iconSize: 26
                    color: Appearance.colors.colOnPrimary
                }
            }

            StyledText {
                text: root.primaryValue
                font.pixelSize: 38
                font.weight: Font.Black
                color: Appearance.colors.colOnLayer0
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 1

                StyledText {
                    text: root.titleText
                    font.pixelSize: 16
                    font.weight: Font.DemiBold
                    color: Appearance.colors.colOnLayer0
                    elide: Text.ElideRight
                    Layout.fillWidth: true
                }

                StyledText {
                    text: root.subtitleText
                    font.pixelSize: 13
                    color: Appearance.colors.colSubtext
                    elide: Text.ElideRight
                    Layout.fillWidth: true
                }
            }
        }
    }
}
