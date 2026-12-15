pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell.Widgets
import qs.modules.common
import qs.services
import SleexUiKit.Widgets
import SleexUiKit.Appearance
import "../common/widgets/widgetCanvas"

AbstractWidget {
    id: root

    widgetId: "weather"

    x: root.previewMode ? 0 : (WidgetRegistry.widgetX(root.widgetId, root.screenWidth * 0.5) - implicitWidth / 2)
    y: root.previewMode ? 0 : (WidgetRegistry.widgetY(root.widgetId, root.screenHeight * 0.62) - implicitHeight / 2)
    draggable: !root.previewMode && !Config.options.background.widgetsLocked

    implicitWidth: card.width
    implicitHeight: card.height

    function commitPosition() {
        WidgetRegistry.updatePosition(root.widgetId, root.x + root.implicitWidth / 2, root.y + root.implicitHeight / 2)
    }

    function requestDelete() {
        WidgetRegistry.removeWidget(root.widgetId)
    }

    function materialSymbolForCode(code) {
        const c = parseInt(code)
        if (isNaN(c)) return "cloud"
        if (c === 0) return "sunny"
        if (c <= 2) return "partly_cloudy_day"
        if (c === 3) return "cloud"
        if (c <= 48) return "foggy"
        if (c <= 67) return "rainy"
        if (c <= 77) return "weather_snowy"
        if (c <= 82) return "rainy"
        if (c <= 86) return "weather_snowy"
        if (c <= 99) return "thunderstorm"
        return "cloud"
    }

    ClippingRectangle {
        id: card
        width: mainLayout.implicitWidth
        height: mainLayout.implicitHeight
        radius: Appearance.rounding.normal
        color: Appearance.m3colors.m3background

        StyledRectangularShadow {
            target: card
            z: -2
            visible: true
        }

        RowLayout {
            id: mainLayout
            spacing: 0

            Rectangle {
                Layout.preferredWidth: Math.max(160, leftColumn.implicitWidth + 32)
                Layout.minimumHeight: 160
                Layout.fillHeight: true
                color: Appearance.colors.colPrimary
                clip: true

                ColumnLayout {
                    id: leftColumn
                    anchors.centerIn: parent
                    spacing: 5

                    MaterialSymbol {
                        Layout.alignment: Qt.AlignHCenter
                        text: root.materialSymbolForCode(Weather.weatherCode)
                        iconSize: 56
                        color: Appearance.colors.colOnPrimary
                    }

                    StyledText {
                        Layout.alignment: Qt.AlignHCenter
                        text: Weather.temperature || "--°"
                        font.pixelSize: 32
                        font.weight: Font.Bold
                        color: Appearance.colors.colOnPrimary
                    }
                }
            }

            Item {
                Layout.preferredWidth: rightColumn.implicitWidth + 32
                Layout.fillHeight: true

                ColumnLayout {
                    id: rightColumn
                    x: 16
                    y: 16
                    height: parent.height - 32
                    spacing: 8

                    StyledText {
                        text: Weather.locationName || "--"
                        font.pixelSize: 20
                        font.weight: Font.Medium
                        color: Appearance.colors.colOnLayer0
                    }

                    StyledText {
                        text: Weather.condition || "--"
                        font.pixelSize: 14
                        font.weight: Font.DemiBold
                        color: Appearance.colors.colOnLayer0
                        opacity: 0.7
                    }

                    Item {
                        Layout.fillHeight: true
                    }

                    RowLayout {
                        spacing: 16
                        opacity: 0.4

                        RowLayout {
                            spacing: 2
                            MaterialSymbol {
                                text: "water_drop"
                                font.pixelSize: 12
                                color: Appearance.colors.colOnLayer0
                            }
                            StyledText {
                                text: Weather.humidity ? `${Weather.humidity}%` : "--%"
                                font.pixelSize: 12
                                font.weight: Font.DemiBold
                                color: Appearance.colors.colOnLayer0
                            }
                        }

                        RowLayout {
                            spacing: 2
                            MaterialSymbol {
                                text: "air"
                                font.pixelSize: 12
                                color: Appearance.colors.colOnLayer0
                            }
                            StyledText {
                                text: Weather.windSpeed ? `${Weather.windSpeed} km/h` : "-- km/h"
                                font.pixelSize: 12
                                font.weight: Font.DemiBold
                                color: Appearance.colors.colOnLayer0
                            }
                        }
                    }
                }
            }
        }
    }
}
