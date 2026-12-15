pragma ComponentBehavior: Bound

import QtQuick
import Sleex.Services

ResourcePillWidget {
    id: root

    widgetId: "cpu"
    iconName: "memory"
    defaultXRatio: 0.32
    defaultYRatio: 0.72

    readonly property int cpuPercent: Math.round((ResourceMonitor.cpuUsage || 0) * 100)
    readonly property int tempC: ResourceMonitor.cpuTemperature || 0
    readonly property string tempState: {
        if (tempC <= 0) return qsTr("idle")
        if (tempC < 60) return qsTr("cool")
        if (tempC < 80) return qsTr("warm")
        return qsTr("hot")
    }

    primaryValue: `${cpuPercent}%`
    titleText: qsTr("CPU")
    subtitleText: tempC > 0 ? `${tempC}° · ${tempState}` : tempState
}
