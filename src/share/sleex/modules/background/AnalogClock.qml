pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.services
import SleexUiKit.Widgets
import SleexUiKit.Appearance

ColumnLayout {
    id: root

    required property real sizeMultiplier
    required property bool showDate

    readonly property real clockSize: 200 * sizeMultiplier
    readonly property real hourAngle: ((DateTime.clock.hours % 12) + DateTime.clock.minutes / 60) * 30
    readonly property real minuteAngle: DateTime.clock.minutes * 6

    spacing: 12 * sizeMultiplier

    Item {
        Layout.alignment: Qt.AlignHCenter
        implicitWidth: root.clockSize
        implicitHeight: root.clockSize

        StyledRectangularShadow {
            target: clockFace
        }

        Rectangle {
            id: clockFace
            anchors.fill: parent
            radius: width / 2
            color: Appearance.colors.colLayer0
            antialiasing: true
            border.color: Appearance.colors.colOutline
            border.width: 1

            Rectangle {
                id: hourHand
                width: root.clockSize * 0.10
                height: root.clockSize * 0.31
                x: (clockFace.width - width) / 2
                y: clockFace.height / 2 - (height - width / 2)
                radius: width / 2
                color: "transparent"
                border.color: Appearance.colors.colOnLayer0
                border.width: Math.max(2, root.clockSize * 0.022)
                antialiasing: true

                transform: Rotation {
                    origin.x: hourHand.width / 2
                    origin.y: hourHand.height - hourHand.width / 2
                    angle: root.hourAngle

                    Behavior on angle {
                        RotationAnimation {
                            duration: 300
                            direction: RotationAnimation.Shortest
                            easing.type: Easing.OutCubic
                        }
                    }
                }
            }

            Rectangle {
                id: minuteHand
                width: root.clockSize * 0.045
                height: root.clockSize * 0.3975
                x: (clockFace.width - width) / 2
                y: clockFace.height / 2 - (height - width / 2)
                radius: width / 2
                color: Appearance.colors.colPrimary
                antialiasing: true

                transform: Rotation {
                    origin.x: minuteHand.width / 2
                    origin.y: minuteHand.height - minuteHand.width / 2
                    angle: root.minuteAngle

                    Behavior on angle {
                        RotationAnimation {
                            duration: 300
                            direction: RotationAnimation.Shortest
                            easing.type: Easing.OutCubic
                        }
                    }
                }
            }

            Rectangle {
                anchors.centerIn: parent
                width: Math.max(4, root.clockSize * 0.026)
                height: width
                radius: width / 2
                color: Appearance.colors.colLayer0
                antialiasing: true
            }
        }
    }

    Item {
        visible: root.showDate
        Layout.alignment: Qt.AlignHCenter
        implicitWidth: dateText.implicitWidth + 32 * root.sizeMultiplier
        implicitHeight: dateText.implicitHeight + 12 * root.sizeMultiplier

        StyledRectangularShadow {
            target: datePill
        }

        Rectangle {
            id: datePill
            anchors.fill: parent
            radius: height / 2
            color: Appearance.colors.colLayer0

            StyledText {
                id: dateText
                anchors.centerIn: parent
                text: DateTime.date
                color: Appearance.colors.colOnLayer0
                font.pixelSize: 16 * root.sizeMultiplier
            }
        }
    }
}
