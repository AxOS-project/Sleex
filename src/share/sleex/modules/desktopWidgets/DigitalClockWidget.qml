pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.modules.common
import qs.services
import SleexUiKit.Widgets
import SleexUiKit.Functions
import SleexUiKit.Appearance
import "../common/widgets/widgetCanvas"

AbstractWidget {
    id: root

    widgetId: "digitalClock"

    readonly property real centerX: WidgetRegistry.widgetX(root.widgetId, root.screenWidth * 0.5)
    readonly property real centerY: WidgetRegistry.widgetY(root.widgetId, root.screenHeight * 0.32)
    readonly property color colText: Config.options.background.clockMode === "light"
        ? Appearance.colors.colPrimary
        : ColorUtils.colorWithLightness(Appearance.colors.colPrimary, 0.12)
    readonly property int textHorizontalAlignment: root.previewMode
        ? Text.AlignHCenter
        : (centerX < root.screenWidth / 3
            ? Text.AlignLeft
            : (centerX > root.screenWidth * 2 / 3 ? Text.AlignRight : Text.AlignHCenter))

    x: root.previewMode ? 0 : (centerX - implicitWidth / 2)
    y: root.previewMode ? 0 : (centerY - implicitHeight / 2)
    draggable: !root.previewMode && !Config.options.background.widgetsLocked

    implicitWidth: clockColumn.implicitWidth
    implicitHeight: clockColumn.implicitHeight

    function commitPosition() {
        WidgetRegistry.updatePosition(root.widgetId, root.x + root.implicitWidth / 2, root.y + root.implicitHeight / 2)
    }

    function requestDelete() {
        WidgetRegistry.removeWidget(root.widgetId)
    }

    ColumnLayout {
        id: clockColumn
        spacing: -5

        StyledText {
            Layout.fillWidth: true
            horizontalAlignment: root.textHorizontalAlignment
            font.family: Config.options.background.clockFontFamily ?? "Sans Serif"
            font.pixelSize: 95 * (root.previewMode ? 1 : Config.options.background.clockSizeMultiplier)
            color: root.colText
            style: Text.Raised
            styleColor: Appearance.colors.colShadow
            text: DateTime.time
        }

        StyledText {
            visible: Config.options.background.showClockDate
            Layout.fillWidth: true
            horizontalAlignment: root.textHorizontalAlignment
            font.family: Config.options.background.clockFontFamily ?? "Sans Serif"
            font.pixelSize: 25 * (root.previewMode ? 1 : Config.options.background.clockSizeMultiplier)
            color: root.colText
            style: Text.Raised
            styleColor: Appearance.colors.colShadow
            text: DateTime.date
        }
    }

    WheelHandler {
        enabled: !root.previewMode && !Config.options.background.widgetsLocked
        acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
        onWheel: (event) => {
            if (event.angleDelta.y < 0)
                Config.options.background.clockSizeMultiplier = Math.max(0.3, Config.options.background.clockSizeMultiplier - 0.1)
            else if (event.angleDelta.y > 0)
                Config.options.background.clockSizeMultiplier = Math.min(7, Config.options.background.clockSizeMultiplier + 0.1)
        }
    }
}
