pragma ComponentBehavior: Bound

import QtQuick
import qs.modules.common
import qs.modules.mediaControls
import SleexUiKit.Widgets
import SleexUiKit.Appearance
import "../common/widgets/widgetCanvas"

AbstractWidget {
    id: root

    widgetId: "mediaPlayer"

    draggable: !root.previewMode && !Config.options.background.widgetsLocked

    implicitWidth: Appearance.sizes.mediaControlsWidth
    implicitHeight: Appearance.sizes.mediaControlsHeight

    x: root.previewMode ? 0 : (WidgetRegistry.widgetX(root.widgetId, root.screenWidth * 0.5) - implicitWidth / 2)
    y: root.previewMode ? 0 : (WidgetRegistry.widgetY(root.widgetId, root.screenHeight * 0.72) - implicitHeight / 2)

    function commitPosition() {
        WidgetRegistry.updatePosition(root.widgetId, root.x + root.implicitWidth / 2, root.y + root.implicitHeight / 2)
    }

    function requestDelete() {
        WidgetRegistry.removeWidget(root.widgetId)
    }

    StyledRectangularShadow {
        target: mediaControls
        z: -1
    }

    MediaControls {
        id: mediaControls
        anchors.fill: parent
        enabled: !root.previewMode
    }
}
