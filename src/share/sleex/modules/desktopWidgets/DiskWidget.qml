pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.modules.common
import Sleex.Services
import SleexUiKit.Widgets
import SleexUiKit.Functions
import SleexUiKit.Appearance
import "../common/widgets/widgetCanvas"

AbstractWidget {
    id: root

    widgetId: "disk"

    readonly property real totalBytes: ResourceMonitor.diskTotal || 0
    readonly property real freeBytes: ResourceMonitor.diskFree || 0
    readonly property real usedBytes: ResourceMonitor.diskUsed || 0
    readonly property real usedRatio: Math.max(0, Math.min(1, ResourceMonitor.diskUsedPercentage || 0))
    readonly property int usedPercent: Math.round(usedRatio * 100)

    function formatSize(bytes) {
        if (bytes <= 0) return "0 GB"
        const gb = bytes / (1024 * 1024 * 1024)
        if (gb >= 1024) return `${(gb / 1024).toFixed(1)} TB`
        if (gb >= 10) return `${Math.round(gb)} GB`
        return `${gb.toFixed(1)} GB`
    }

    function formatSizeNumber(bytes) {
        if (bytes <= 0) return "0"
        const gb = bytes / (1024 * 1024 * 1024)
        if (gb >= 1024) return `${(gb / 1024).toFixed(1)} TB`
        if (gb >= 10) return `${Math.round(gb)}`
        return `${gb.toFixed(1)}`
    }

    readonly property string freeText: totalBytes > 0
        ? qsTr("%1 free").arg(formatSize(freeBytes))
        : qsTr("No disk data")
    readonly property string usedSummaryText: totalBytes > 0
        ? qsTr("%1 of %2 used").arg(formatSizeNumber(usedBytes)).arg(formatSize(totalBytes))
        : "--"

    x: root.previewMode ? 0 : (WidgetRegistry.widgetX(root.widgetId, root.screenWidth * 0.32) - implicitWidth / 2)
    y: root.previewMode ? 0 : (WidgetRegistry.widgetY(root.widgetId, root.screenHeight * 0.58) - implicitHeight / 2)
    draggable: !root.previewMode && !Config.options.background.widgetsLocked

    implicitWidth: outerPill.width
    implicitHeight: outerPill.height

    function commitPosition() {
        WidgetRegistry.updatePosition(root.widgetId, root.x + root.implicitWidth / 2, root.y + root.implicitHeight / 2)
    }

    function requestDelete() {
        WidgetRegistry.removeWidget(root.widgetId)
    }

    StyledRectangularShadow {
        target: outerPill
        z: -1
    }

    Rectangle {
        id: outerPill
        width: 316
        height: 88
        radius: height / 2
        color: Appearance.colors.colLayer0
        antialiasing: true

        // Inner progress track pill
        Rectangle {
            id: trackPill
            anchors.fill: parent
            anchors.margins: 12
            radius: height / 2
            color: Appearance.colors.colLayer1
            antialiasing: true

            readonly property real minFillWidth: height
            readonly property real maxFillWidth: width - 54
            readonly property real targetFillWidth: Math.max(minFillWidth, Math.min(maxFillWidth, width * root.usedRatio))
            readonly property bool textFitsInsideFill: targetFillWidth >= textColumn.implicitWidth + height + 24

            // Filled progress bar
            Rectangle {
                id: fillPill
                anchors.left: parent.left
                anchors.top: parent.top
                anchors.bottom: parent.bottom
                width: trackPill.targetFillWidth
                radius: height / 2
                color: Appearance.colors.colPrimary
                antialiasing: true

                Behavior on width {
                    NumberAnimation {
                        duration: 350
                        easing.type: Easing.OutCubic
                    }
                }

                // Circular drive icon badge anchored at the right end of the fill
                Rectangle {
                    id: iconBadge
                    anchors.right: parent.right
                    anchors.rightMargin: 6
                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.height - 12
                    height: width
                    radius: width / 2
                    color: ColorUtils.mix(Appearance.colors.colPrimary, Appearance.colors.colOnPrimary, 0.16)
                    antialiasing: true

                    MaterialSymbol {
                        anchors.centerIn: parent
                        text: "hard_drive"
                        iconSize: 22
                        color: Appearance.colors.colPrimary
                        fill: 1
                    }
                }
            }

            // Free / used labels (sit inside fill when wide enough, otherwise cleanly beside it)
            ColumnLayout {
                id: textColumn
                anchors.verticalCenter: parent.verticalCenter
                x: trackPill.textFitsInsideFill ? 18 : (fillPill.width + 12)
                width: trackPill.textFitsInsideFill
                    ? Math.max(0, fillPill.width - trackPill.height - 20)
                    : Math.max(0, trackPill.width - fillPill.width - 62)
                spacing: 1

                StyledText {
                    Layout.fillWidth: true
                    text: root.freeText
                    font.pixelSize: 15
                    font.weight: Font.DemiBold
                    color: trackPill.textFitsInsideFill ? Appearance.colors.colOnPrimary : Appearance.colors.colOnLayer1
                    elide: Text.ElideRight
                }

                StyledText {
                    Layout.fillWidth: true
                    text: root.usedSummaryText
                    font.pixelSize: 12
                    color: trackPill.textFitsInsideFill
                        ? ColorUtils.transparentize(Appearance.colors.colOnPrimary, 0.25)
                        : Appearance.colors.colSubtext
                    elide: Text.ElideRight
                }
            }

            // Right-side usage percentage
            StyledText {
                anchors.right: parent.right
                anchors.rightMargin: 14
                anchors.verticalCenter: parent.verticalCenter
                text: `${root.usedPercent}%`
                font.pixelSize: 14
                font.weight: Font.Medium
                color: Appearance.colors.colOnLayer1
            }
        }
    }
}
