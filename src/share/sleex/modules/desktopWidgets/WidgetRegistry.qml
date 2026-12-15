pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import qs.modules.common

Singleton {
    id: root

    // Add new desktop widgets here to automatically expose them in the Widget Store
    readonly property list<var> availableWidgets: [
        {
            id: "digitalClock",
            name: qsTr("Digital Clock"),
            description: qsTr("Minimal digital time and date"),
            icon: "schedule",
            componentUrl: Qt.resolvedUrl("DigitalClockWidget.qml"),
            defaultXRatio: 0.5,
            defaultYRatio: 0.32,
            previewScale: 0.34
        },
        {
            id: "analogClock",
            name: qsTr("Analog Clock"),
            description: qsTr("Classic circular clock face"),
            icon: "pace",
            componentUrl: Qt.resolvedUrl("AnalogClockWidget.qml"),
            defaultXRatio: 0.5,
            defaultYRatio: 0.32,
            previewScale: 0.44
        },
        {
            id: "weather",
            name: qsTr("Weather"),
            description: qsTr("Current temperature and conditions"),
            icon: "partly_cloudy_day",
            componentUrl: Qt.resolvedUrl("WeatherWidget.qml"),
            defaultXRatio: 0.5,
            defaultYRatio: 0.62,
            previewScale: 0.52
        },
        {
            id: "mediaPlayer",
            name: qsTr("Media Player"),
            description: qsTr("Now playing and playback controls"),
            icon: "music_note",
            componentUrl: Qt.resolvedUrl("MediaPlayerWidget.qml"),
            defaultXRatio: 0.5,
            defaultYRatio: 0.72,
            previewScale: 0.48
        },
        {
            id: "disk",
            name: qsTr("Storage"),
            description: qsTr("Disk usage and free space"),
            icon: "hard_drive",
            componentUrl: Qt.resolvedUrl("DiskWidget.qml"),
            defaultXRatio: 0.32,
            defaultYRatio: 0.58,
            previewScale: 0.78
        },
        {
            id: "cpu",
            name: qsTr("CPU"),
            description: qsTr("Processor usage and temperature"),
            icon: "memory",
            componentUrl: Qt.resolvedUrl("CpuWidget.qml"),
            defaultXRatio: 0.32,
            defaultYRatio: 0.72,
            previewScale: 0.8
        },
        {
            id: "ram",
            name: qsTr("RAM"),
            description: qsTr("Memory usage and capacity"),
            icon: "memory_alt",
            componentUrl: Qt.resolvedUrl("RamWidget.qml"),
            defaultXRatio: 0.5,
            defaultYRatio: 0.72,
            previewScale: 0.8
        },
        {
            id: "temp",
            name: qsTr("Temperature"),
            description: qsTr("CPU thermal reading and status"),
            icon: "device_thermostat",
            componentUrl: Qt.resolvedUrl("TempWidget.qml"),
            defaultXRatio: 0.68,
            defaultYRatio: 0.72,
            previewScale: 0.8
        }
    ]

    // Map of widgetId -> { enabled: bool, x: real, y: real }
    property var placedWidgets: ({})
    property bool loaded: false

    function widgetById(widgetId) {
        for (let i = 0; i < availableWidgets.length; i++) {
            if (availableWidgets[i].id === widgetId)
                return availableWidgets[i]
        }
        return null
    }

    function isPlaced(widgetId) {
        return Boolean(root.placedWidgets[widgetId]?.enabled)
    }

    function widgetX(widgetId, fallbackX) {
        const entry = root.placedWidgets[widgetId]
        return (entry && entry.x > 0) ? entry.x : fallbackX
    }

    function widgetY(widgetId, fallbackY) {
        const entry = root.placedWidgets[widgetId]
        return (entry && entry.y > 0) ? entry.y : fallbackY
    }

    function widgetScale(widgetId, fallbackScale) {
        const entry = root.placedWidgets[widgetId]
        return (entry && entry.scale > 0) ? entry.scale : (fallbackScale ?? 1.0)
    }

    function placeWidget(widgetId, centerX, centerY) {
        const next = Object.assign({}, root.placedWidgets)
        const existing = next[widgetId] || {}
        next[widgetId] = {
            enabled: true,
            x: centerX !== undefined ? centerX : (existing.x || 0),
            y: centerY !== undefined ? centerY : (existing.y || 0),
            scale: existing.scale > 0 ? existing.scale : 1.0
        }
        root.placedWidgets = next
        saveState()
    }

    function updatePosition(widgetId, centerX, centerY) {
        const existing = root.placedWidgets[widgetId]
        if (!existing || !existing.enabled)
            return
        const next = Object.assign({}, root.placedWidgets)
        next[widgetId] = {
            enabled: true,
            x: centerX,
            y: centerY,
            scale: existing.scale > 0 ? existing.scale : 1.0
        }
        root.placedWidgets = next
        saveState()
    }

    function updateScale(widgetId, newScale) {
        const existing = root.placedWidgets[widgetId]
        if (!existing || !existing.enabled)
            return
        const next = Object.assign({}, root.placedWidgets)
        next[widgetId] = {
            enabled: true,
            x: existing.x || 0,
            y: existing.y || 0,
            scale: newScale
        }
        root.placedWidgets = next
        saveState()
    }

    function removeWidget(widgetId) {
        const existing = root.placedWidgets[widgetId]
        if (!existing)
            return
        const next = Object.assign({}, root.placedWidgets)
        next[widgetId] = {
            enabled: false,
            x: existing.x || 0,
            y: existing.y || 0,
            scale: existing.scale > 0 ? existing.scale : 1.0
        }
        root.placedWidgets = next
        saveState()
    }

    function saveState() {
        stateFileView.setText(JSON.stringify(root.placedWidgets, null, 2))
    }

    function migrateFromLegacyConfig() {
        const bg = Config.options.background
        const migrated = {}

        if (bg.enableClock) {
            const clockId = bg.clockFormat === "analog" ? "analogClock" : "digitalClock"
            migrated[clockId] = {
                enabled: true,
                x: bg.clockX || 0,
                y: bg.clockY || 0,
                scale: bg.clockSizeMultiplier > 0 ? bg.clockSizeMultiplier : 1.0
            }
        }
        if (bg.enableWeatherWidget && Config.options.dashboard.enableWeather) {
            migrated["weather"] = {
                enabled: true,
                x: bg.weatherX || 0,
                y: bg.weatherY || 0
            }
        }
        if (bg.enableMediaWidget) {
            migrated["mediaPlayer"] = {
                enabled: true,
                x: bg.mediaX || 0,
                y: bg.mediaY || 0
            }
        }

        root.placedWidgets = migrated
        root.loaded = true
        saveState()
    }

    Component.onCompleted: {
        const configDir = Directories.desktopWidgetsPath.substring(0, Directories.desktopWidgetsPath.lastIndexOf("/"))
        Quickshell.execDetached(["mkdir", "-p", configDir])
        stateFileView.reload()
    }

    FileView {
        id: stateFileView
        path: Qt.resolvedUrl(Directories.desktopWidgetsPath)
        onLoaded: {
            try {
                const parsed = JSON.parse(stateFileView.text())
                if (parsed && typeof parsed === "object" && !Array.isArray(parsed)) {
                    root.placedWidgets = parsed
                    root.loaded = true
                    return
                }
            } catch (e) {
                console.warn("[WidgetRegistry] Failed to parse desktop_widgets.json:", e)
            }
            root.migrateFromLegacyConfig()
        }
        onLoadFailed: (error) => {
            if (error === FileViewError.FileNotFound) {
                root.migrateFromLegacyConfig()
            } else {
                console.warn("[WidgetRegistry] Error loading desktop_widgets.json:", error)
                root.loaded = true
            }
        }
    }
}
