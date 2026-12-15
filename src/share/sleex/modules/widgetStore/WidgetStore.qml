pragma ComponentBehavior: Bound

import QtQuick
import qs.modules.common
import qs.modules.desktopWidgets
import SleexUiKit.Widgets
import SleexUiKit.Appearance

Item {
    id: root

    required property var widgetCanvas
    required property real screenWidth
    required property real screenHeight

    property int cardWidth: 340
    property int cardHeight: Math.round(Math.min(Math.max(screenHeight * 0.6, 360), screenHeight - 120))
    property int cornerSize: Appearance.rounding.screenRounding ?? 20
    property int triggerWidth: 20
    property int triggerHeight: 120

    property var activeDragWidget: null
    property real dragSceneX: 0
    property real dragSceneY: 0

    readonly property bool draggingFromStore: activeDragWidget !== null
    readonly property bool draggingOverDesktop: draggingFromStore && (dragSceneX < root.width - cardWidth)
    readonly property bool dropToRemoveActive: !Config.options.background.widgetsLocked
        && widgetCanvas.draggingWidget
        && (widgetCanvas.dragPointerX >= root.width - (drawerContainer.revealed ? cardWidth : 90))

    readonly property bool drawerRevealed: !Config.options.background.widgetsLocked
        && ((drawerHover.hovered && !draggingOverDesktop) || dropToRemoveActive)

    anchors.fill: parent

    // Right-edge sticked drawer container + hover trigger
    Item {
        id: drawerContainer
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        enabled: !Config.options.background.widgetsLocked

        readonly property bool revealed: root.drawerRevealed

        HoverHandler {
            id: drawerHover
            enabled: !Config.options.background.widgetsLocked
        }

        width: revealed ? root.cardWidth : root.triggerWidth
        height: revealed ? (root.cardHeight + root.cornerSize * 2) : root.triggerHeight

        Behavior on width {
            NumberAnimation {
                duration: Appearance.animation.elementMoveFast.duration
                easing.type: Appearance.animation.elementMoveFast.type
            }
        }

        Behavior on height {
            NumberAnimation {
                duration: Appearance.animation.elementMoveFast.duration
                easing.type: Appearance.animation.elementMoveFast.type
            }
        }

        // Subtle right-edge handle indicator when collapsed
        Rectangle {
            id: edgeHandle
            anchors.right: parent.right
            anchors.rightMargin: 4
            anchors.verticalCenter: parent.verticalCenter
            width: 5
            height: 56
            radius: width / 2
            color: Appearance.colors.colOnLayer0
            visible: !drawerContainer.revealed && !Config.options.background.widgetsLocked
            opacity: drawerHover.hovered ? 0.85 : 0.35

            Behavior on opacity {
                NumberAnimation { duration: 150 }
            }
        }

        Loader {
            id: contentLoader
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter

            property real contentOpacity: drawerContainer.revealed ? 1 : 0
            Behavior on contentOpacity {
                NumberAnimation {
                    duration: Config.options.dashboard.animationDuration
                    easing.type: Appearance.animation.elementMove.type
                    easing.bezierCurve: Appearance.animation.elementMove.bezierCurve
                }
            }

            transform: Translate {
                id: slideTransform
                x: drawerContainer.revealed ? 0 : root.cardWidth
                Behavior on x {
                    NumberAnimation {
                        duration: Config.options.dashboard.animationDuration
                        easing.type: Appearance.animation.elementMove.type
                        easing.bezierCurve: Appearance.animation.elementMove.bezierCurve
                    }
                }
            }

            // Keep loaded and visible while animating out or dragging from store
            active: drawerContainer.revealed || contentOpacity > 0 || slideTransform.x < root.cardWidth || root.draggingFromStore
            visible: contentOpacity > 0 || root.draggingFromStore
            opacity: contentOpacity

            sourceComponent: WidgetStoreContent {
                cardWidth: root.cardWidth
                cardHeight: root.cardHeight
                cornerSize: root.cornerSize
                previewsActive: drawerContainer.revealed
                dropToRemoveActive: root.dropToRemoveActive
                screenWidth: root.screenWidth
                screenHeight: root.screenHeight

                onWidgetDragStarted: (widgetData, sx, sy) => {
                    root.activeDragWidget = widgetData
                    root.dragSceneX = sx
                    root.dragSceneY = sy
                    root.widgetCanvas.setDragging(true)
                }

                onWidgetDragMoved: (sx, sy) => {
                    root.dragSceneX = sx
                    root.dragSceneY = sy
                    const nearX = Math.abs(sx - root.screenWidth / 2) < 12
                    const nearY = Math.abs(sy - root.screenHeight / 2) < 12
                    root.widgetCanvas.setCenterActive(nearX, nearY)
                }

                onWidgetDragEnded: (widgetData, sx, sy) => {
                    root.widgetCanvas.setDragging(false)
                    const dropZoneRight = root.width - (drawerContainer.revealed ? root.cardWidth : root.triggerWidth)
                    if (sx >= 0 && sy >= 0 && sx < dropZoneRight) {
                        const grid = 12
                        const snappedX = Math.round(sx / grid) * grid
                        const snappedY = Math.round(sy / grid) * grid
                        WidgetRegistry.placeWidget(widgetData.id, snappedX, snappedY)
                    }
                    root.activeDragWidget = null
                }

                onWidgetToggleRequested: (widgetData) => {
                    if (WidgetRegistry.isPlaced(widgetData.id)) {
                        WidgetRegistry.removeWidget(widgetData.id)
                    } else {
                        const defaultX = root.screenWidth * (widgetData.defaultXRatio ?? 0.5)
                        const defaultY = root.screenHeight * (widgetData.defaultYRatio ?? 0.5)
                        WidgetRegistry.placeWidget(widgetData.id, defaultX, defaultY)
                    }
                }
            }
        }
    }

    // Floating live ghost preview while dragging a widget from the store onto the desktop
    Loader {
        id: dragGhostLoader
        active: root.draggingFromStore
        source: root.activeDragWidget ? root.activeDragWidget.componentUrl : ""
        z: 10
        opacity: root.draggingOverDesktop ? 0.9 : 0.6
        scale: root.draggingOverDesktop ? 1.0 : 0.65

        x: root.dragSceneX - width / 2
        y: root.dragSceneY - height / 2

        Behavior on scale {
            NumberAnimation { duration: 140; easing.type: Easing.OutCubic }
        }

        onLoaded: {
            if (!item) return
            item.previewMode = true
            item.screenWidth = root.screenWidth
            item.screenHeight = root.screenHeight
        }
    }
}
