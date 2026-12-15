import QtQuick
import Quickshell
import SleexUiKit.Appearance
import qs.modules.common
import qs

/*
 * Widget to be placed on a WidgetCanvas
 */
MouseArea {
    id: root
    width: implicitWidth
    height: implicitHeight
    property alias animateXPos: xBehavior.enabled
    property alias animateYPos: yBehavior.enabled
    property bool draggable: true
    property int gridSize: 12
    property bool snapEnabled: true
    readonly property bool dragging: drag.active
    property bool showSelectionBorder: false
    property bool pinnedBottom: false

    property bool selected: false
    property bool groupDragActive: false

    property string widgetId: ""
    property bool previewMode: false
    enabled: !previewMode

    property real screenWidth: 0
    property real screenHeight: 0

    acceptedButtons: Qt.LeftButton | Qt.RightButton
    drag.target: draggable ? dragProxy : undefined
    cursorShape: (draggable && containsPress) ? Qt.ClosedHandCursor : draggable ? Qt.OpenHandCursor : Qt.ArrowCursor

    onPressed: (mouse) => {
        var canvas = findCanvas(root.parent)
        if (mouse.button === Qt.RightButton) {
            if (canvas) {
                var pt = root.mapToItem(canvas, mouse.x, mouse.y)
                canvas.requestWidgetContextMenu(root, pt.x, pt.y)
            }
            return
        }
        if (mouse.button !== Qt.LeftButton) return
        if (canvas) {
            canvas.bringToFront(root)
            GlobalStates.desktopWidgetKeyboardFocus = true
            canvas.forceActiveFocus()
        }
    }

    onClicked: (mouse) => {
        if (mouse.button !== Qt.LeftButton) return
        if (mouse.modifiers & Qt.ControlModifier) {
            root.selected = !root.selected
        } else {
            var canvas = findCanvas(root.parent)
            if (canvas) canvas.clearSelection()
            root.selected = true
        }
    }

    scale: dragging ? 1.05 : 1.0
    Behavior on scale { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }

    function center() {
        root.x = (root.parent.width - root.width) / 2
        root.y = (root.parent.height - root.height) / 2
    }

    function snap(value) {
        return Math.round(value / root.gridSize) * root.gridSize
    }

    function findCanvas(item) {
        var p = item
        while (p) {
            if (p.isWidgetCanvas === true) return p
            p = p.parent
        }
        return null
    }

    function updateCenterHighlight() {
        var canvas = findCanvas(root.parent)
        if (!canvas) return
        var widgetCenterX = dragProxy.x + root.width / 2
        var widgetCenterY = dragProxy.y + root.height / 2
        var threshold = root.gridSize
        var nearX = Math.abs(widgetCenterX - canvas.width / 2) < threshold
        var nearY = Math.abs(widgetCenterY - canvas.height / 2) < threshold
        canvas.setCenterActive(nearX, nearY)
    }

    function commitPosition() {}
    function requestDelete() {}

    Component.onCompleted: {
        if (root.previewMode) return
        var canvas = findCanvas(root.parent)
        if (canvas) canvas.registerWidget(root)
    }

    Component.onDestruction: {
        if (root.previewMode) return
        var canvas = findCanvas(root.parent)
        if (canvas) canvas.unregisterWidget(root)
    }

    Item {
        id: dragProxy
        parent: root.parent
        x: root.x
        y: root.y

        onXChanged: {
            if (!root.dragging) return
            root.updateCenterHighlight()
            var canvas = root.findCanvas(root.parent)
            if (canvas) {
                var pt = root.mapToItem(canvas, root.mouseX, root.mouseY)
                canvas.updateDragPointer(pt.x, pt.y)
            }
        }
        onYChanged: {
            if (!root.dragging) return
            root.updateCenterHighlight()
            var canvas = root.findCanvas(root.parent)
            if (canvas) {
                var pt = root.mapToItem(canvas, root.mouseX, root.mouseY)
                canvas.updateDragPointer(pt.x, pt.y)
            }
        }
    }

    Binding {
        target: root
        property: "x"
        value: root.snapEnabled ? root.snap(dragProxy.x) : dragProxy.x
        when: root.dragging
        restoreMode: Binding.RestoreNone
    }
    Binding {
        target: root
        property: "y"
        value: root.snapEnabled ? root.snap(dragProxy.y) : dragProxy.y
        when: root.dragging
        restoreMode: Binding.RestoreNone
    }

    onXChanged: {
        if (!root.dragging) return
        var canvas = findCanvas(root.parent)
        if (canvas) canvas.updateGroupDrag(root)
    }
    onYChanged: {
        if (!root.dragging) return
        var canvas = findCanvas(root.parent)
        if (canvas) canvas.updateGroupDrag(root)
    }

    onDraggingChanged: {
        var canvas = findCanvas(root.parent)
        var shouldRemove = !dragging && canvas && canvas.dragOverRemoveZone

        if (canvas) canvas.setDragging(dragging)

        if (dragging) {
            if (canvas) canvas.beginGroupDrag(root)
        } else {
            if (canvas) canvas.endGroupDrag()

            if (shouldRemove) {
                root.requestDelete()
            } else {
                root.commitPosition()
            }
        }

        dragProxy.x = root.x
        dragProxy.y = root.y
    }

    Rectangle {
        anchors.fill: parent
        visible: root.selected && root.showSelectionBorder && !Config.options.background.widgetsLocked
        color: "transparent"
        border.width: 2
        border.color: Appearance.colors.colPrimary
        radius: Appearance.rounding?.verylarge ?? 30
        z: 9999
    }

    Behavior on x {
        id: xBehavior
        enabled: !root.dragging && !root.groupDragActive
        NumberAnimation { duration: 150; easing.type: Easing.OutCubic }
    }
    Behavior on y {
        id: yBehavior
        enabled: !root.dragging && !root.groupDragActive
        NumberAnimation { duration: 150; easing.type: Easing.OutCubic }
    }
}