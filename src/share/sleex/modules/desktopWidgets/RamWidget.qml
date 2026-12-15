pragma ComponentBehavior: Bound

import QtQuick
import Sleex.Services

ResourcePillWidget {
    id: root

    widgetId: "ram"
    iconName: "memory_alt"
    defaultXRatio: 0.5
    defaultYRatio: 0.72

    readonly property int ramPercent: Math.round((ResourceMonitor.memoryUsedPercentage || 0) * 100)
    readonly property real totalGb: (ResourceMonitor.memoryTotal || 0) / (1024 * 1024)
    readonly property real usedGb: Math.max(0, ((ResourceMonitor.memoryTotal || 0) - (ResourceMonitor.memoryFree || 0)) / (1024 * 1024))

    primaryValue: `${ramPercent}%`
    titleText: qsTr("RAM")
    subtitleText: totalGb > 0
        ? qsTr("%1 / %2 GB").arg(usedGb.toFixed(1)).arg(Math.round(totalGb))
        : "--"
}
