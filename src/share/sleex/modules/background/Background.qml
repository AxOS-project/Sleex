pragma ComponentBehavior: Bound
import qs 
import qs.modules.common
import qs.modules.desktopWidgets
import qs.modules.widgetStore
import SleexUiKit.Widgets
import SleexUiKit.Appearance
import qs.services
import SleexUiKit.Functions
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Sleex.Utils
import "../common/widgets/widgetCanvas"

Scope {
    id: root

    Variants {
        model: Quickshell.screens
        PanelWindow {
            id: bgRoot
            required property var modelData
            property string wallpaperPath: Config.options.background.wallpaperPath
            property color dominantColor: Appearance.colors.colPrimary

            screen: modelData
            WlrLayershell.layer: WlrLayer.Bottom
            WlrLayershell.namespace: "quickshell:background"
            exclusionMode: ExclusionMode.Ignore
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.OnDemand
            anchors { top: true; bottom: true; left: true; right: true }
            color: "transparent"

            Item {
                id: wallpaperContainer
                anchors.fill: parent
                clip: true
                property string currentPath: ""
                property string transitionType: Config.options.background.wallpaperTransition

                readonly property bool isHorizontalWipe: transitionType === "wipe" || transitionType === "wipe_left"
                readonly property bool isVerticalWipe:   transitionType === "wipe_down" || transitionType === "wipe_up"
                readonly property bool isAnyWipe:        isHorizontalWipe || isVerticalWipe

                Connections {
                    target: currentWallpaper
                    function onIsReadyChanged() {
                        if (currentWallpaper.isReady && currentWallpaper.source !== "") {
                            wallpaperContainer.state = "animating"
                            wallpaperContainer.currentPath = currentWallpaper.source
                        }
                    }
                }

                WallpaperDisplay {
                    id: previousWallpaper
                    anchors.fill: parent
                    fillMode: Image.PreserveAspectCrop
                    opacity: 1
                    visible: opacity > 0
                }

                Rectangle {
                    id: wipeClip
                    x: wallpaperContainer.transitionType === "wipe_left"
                        ? wallpaperContainer.width - width : 0
                    y: wallpaperContainer.transitionType === "wipe_up"
                        ? wallpaperContainer.height - height : 0

                    width:  wallpaperContainer.width
                    height: wallpaperContainer.height
                    color: "transparent"
                    clip: wallpaperContainer.state === "animating" && wallpaperContainer.isAnyWipe

                    WallpaperDisplay {
                        id: currentWallpaper
                        x: wallpaperContainer.transitionType === "wipe_left" ? -wipeClip.x : 0
                        y: wallpaperContainer.transitionType === "wipe_up"   ? -wipeClip.y : 0
                        width:  wallpaperContainer.width
                        height: wallpaperContainer.height
                        fillMode: Image.PreserveAspectCrop
                        opacity: 1
                    }
                }

                states: State {
                    name: "animating"
                    PropertyChanges { target: currentWallpaper; opacity: 1.0; scale: 1.0 }
                    PropertyChanges { target: previousWallpaper; opacity: 0.0 }
                    PropertyChanges { target: wipeClip; width: wallpaperContainer.width; height: wallpaperContainer.height }
                }

                transitions: Transition {
                    onRunningChanged: if (!running) previousWallpaper.source = ""
                    to: "animating"
                    ParallelAnimation {
                        NumberAnimation {
                            target: currentWallpaper; property: "opacity"
                            from: wallpaperContainer.isAnyWipe ? 1 : 0
                            to: 1; duration: Config.options.background.transitionDuration
                        }
                        NumberAnimation {
                            target: previousWallpaper; property: "opacity"
                            from: 1; to: 0; duration: Config.options.background.transitionDuration
                        }
                        NumberAnimation {
                            target: currentWallpaper; property: "scale"
                            from: wallpaperContainer.transitionType === "scale" ? 1.15 : 1.0
                            to: 1.0; duration: Config.options.background.transitionDuration; easing.type: Easing.OutCubic
                        }

                        NumberAnimation {
                            target: wipeClip; property: "width"
                            from: wallpaperContainer.isHorizontalWipe ? 0 : wallpaperContainer.width
                            to: wallpaperContainer.width
                            duration: wallpaperContainer.isHorizontalWipe
                                        ? Config.options.background.transitionDuration : 0
                            easing.type: Easing.InOutCubic
                        }

                        NumberAnimation {
                            target: wipeClip; property: "height"
                            from: wallpaperContainer.isVerticalWipe ? 0 : wallpaperContainer.height
                            to: wallpaperContainer.height
                            duration: wallpaperContainer.isVerticalWipe
                                        ? Config.options.background.transitionDuration : 0
                            easing.type: Easing.InOutCubic
                        }
                    }
                }

                Connections {
                    target: bgRoot
                    function onWallpaperPathChanged() {
                        var path = bgRoot.wallpaperPath
                        if (path === wallpaperContainer.currentPath) return

                        previousWallpaper.source = wallpaperContainer.currentPath
                        currentWallpaper.source = path

                        currentWallpaper.playing = false
                        currentWallpaper.playing = true

                        if (wallpaperContainer.isHorizontalWipe) wipeClip.width  = 0
                        if (wallpaperContainer.isVerticalWipe)   wipeClip.height = 0

                        wallpaperContainer.state = ""
                        wallpaperContainer.state = "animating"
                        wallpaperContainer.currentPath = path
                    }
                }

                Component.onCompleted: {
                    currentWallpaper.source = bgRoot.wallpaperPath
                    wallpaperContainer.currentPath = bgRoot.wallpaperPath
                    wallpaperContainer.state = "animating"
                }
            }

            WidgetCanvas {
                id: widgetCanvas
                anchors.fill: parent
                z: 1
                dragOverRemoveZone: widgetStore.dropToRemoveActive

                onWidgetContextMenuRequested: (widget, mx, my) => {
                    globalBgContextMenu.close()
                    globalWidgetMenu.openAt(widget, mx, my, bgRoot.screen.width, bgRoot.screen.height)
                }

                MouseArea {
                    anchors.fill: parent
                    z: 0
                    enabled: !desktopIconsLoader.active
                    acceptedButtons: Qt.LeftButton | Qt.RightButton
                    onPressed: (mouse) => {
                        if (!Config.options.background.widgetsLocked && mouse.button === Qt.LeftButton) {
                            mouse.accepted = false
                            return
                        }
                        if (mouse.button === Qt.RightButton) {
                            globalBgContextMenu.openAt(mouse.x, mouse.y, width, height)
                        } else {
                            globalBgContextMenu.close()
                        }
                    }
                }

                Loader {
                    id: desktopIconsLoader
                    anchors.fill: parent
                    z: 0
                    active: Config.options.background.showDesktopIcons
                    sourceComponent: DesktopIcons {
                        contextMenu: globalDesktopMenu
                        bgContextMenu: globalBgContextMenu
                    }
                }

                Repeater {
                    model: WidgetRegistry.availableWidgets
                    delegate: Loader {
                        id: desktopWidgetLoader
                        required property var modelData
                        active: Boolean(WidgetRegistry.placedWidgets[modelData.id]?.enabled)
                        z: 1
                        source: modelData.componentUrl

                        Binding {
                            target: desktopWidgetLoader.item
                            property: "screenWidth"
                            value: bgRoot.screen.width
                            when: desktopWidgetLoader.status === Loader.Ready
                        }
                        Binding {
                            target: desktopWidgetLoader.item
                            property: "screenHeight"
                            value: bgRoot.screen.height
                            when: desktopWidgetLoader.status === Loader.Ready
                        }
                    }
                }

                Loader {
                    anchors.fill: parent
                    active: Config.options.background.showWatermark
                    sourceComponent: Watermark { visibleWatermark: true }
                }
                
                Loader {
                    anchors.fill: parent
                    active: Config.options.background.enableQuote
                    sourceComponent: Quote { visibleQuote: true }
                }

                PostIt { id: postItManager; z: 50 }
            }

            DesktopIconContextMenu {
                id: globalDesktopMenu
                z: 9999
                onOpenFileRequested: (path, isDir) => desktopIconsLoader.item?.exec(path, isDir)
                onRenameRequested: (path) => {
                    if (desktopIconsLoader.item) desktopIconsLoader.item.editingFilePath = path
                }
            }

            WidgetStore {
                id: widgetStore
                z: 200
                widgetCanvas: widgetCanvas
                screenWidth: bgRoot.screen.width
                screenHeight: bgRoot.screen.height
            }

            DesktopWidgetContextMenu {
                id: globalWidgetMenu
                z: 9999
            }

            BackgroundContextMenu {
                id: globalBgContextMenu
                z: 9999
            }
        }
    }
}
