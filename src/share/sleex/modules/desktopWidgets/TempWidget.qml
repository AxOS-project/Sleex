pragma ComponentBehavior: Bound

import QtQuick
import Sleex.Services

ResourcePillWidget {
    id: root

    widgetId: "temp"
    iconName: "device_thermostat"
    defaultXRatio: 0.68
    defaultYRatio: 0.72

    readonly property int tempC: ResourceMonitor.cpuTemperature || 0
    readonly property string tempState: {
        if (tempC <= 0) return qsTr("unavailable")
        if (tempC < 60) return qsTr("cool")
        if (tempC < 80) return qsTr("warm")
        return qsTr("hot")
    }

    primaryValue: tempC > 0 ? `${tempC}°` : "--°"
    titleText: qsTr("Temp")
    subtitleText: qsTr("CPU · %1").arg(tempState)
}
