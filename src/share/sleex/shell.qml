//@ pragma UseQApplication
//@ pragma Env QS_NO_RELOAD_POPUP=1
//@ pragma Env QT_QUICK_CONTROLS_STYLE=Basic
//@ pragma IconTheme Papirus

// Adjust this to make the shell smaller or larger
//@ pragma Env QT_SCALE_FACTOR=1

import qs.modules.common
import qs.modules.bar
import qs.modules.cheatsheet
import qs.modules.dock
import qs.modules.mediaControls
import qs.modules.notificationPopup
import qs.modules.onScreenDisplay
import qs.modules.overview
import qs.modules.polkit
import qs.modules.screenCorners
import qs.modules.session
import qs.modules.dashboard
import qs.modules.wallpaperSelector
import qs.modules.background
import qs.modules.lockscreen
import qs.modules.screensaver
import qs.modules.BatteryPopup
import qs.modules.cornerPopup

import Quickshell
import QtQuick
import QtQuick.Controls
import qs.services

import Sleex.Core
import SleexUiKit.Appearance

ShellRoot {
    // Enable/disable modules here. False = not loaded at all, so rest assured
    // no unnecessary stuff will take up memory if you decide to only use, say, the overview.
    property bool enableBar: true
    property bool enableCheatsheet: true
    property bool enableDock: true
    property bool enableMediaControls: true
    property bool enableNotificationPopup: true
    property bool enableOnScreenDisplayBrightness: false
    property bool enableOnScreenDisplayVolume: false
    property bool enableOverview: true
    property bool enablePolkit: true
    property bool enableReloadPopup: true
    property bool enableBatteryPopup: true
    property bool enableCriticalBatteryOverlay: true
    property bool enableScreenCorners: false
    property bool enableSession: true
    property bool enableDashboard: true
    property bool enableWallSelector: true
    property bool enableBackground: true
    property bool enableCornerPopup: true
    property bool systemSleeping: false

    AppearanceBridge {} // Init the bridge to populate the Appearance singleton

    function syncHyprlandBlurRule(): void {
        const enabled = Config.options.appearance.transparency ? "true" : "false"
        Quickshell.execDetached([
            "hyprctl",
            "eval",
            `if sleex_set_quickshell_blur then sleex_set_quickshell_blur(${enabled}) end`
        ])
    }

    Connections {
        target: Config.options.appearance
        function onTransparencyChanged() {
            if (Config.loaded) syncHyprlandBlurRule()
        }
    }

    Connections {
        target: SuspendFader
        function onPrepareForSleep(sleeping) {
            systemSleeping = sleeping
        }
    }

    Binding {
        target: AutoBrightness
        property: "enabled"
        value: Config.options.display.autoBrightness && AutoBrightness.available
    }

    Binding {
        target: AutoBrightness
        property: "paused"
        value: systemSleeping || GlobalStates.screenLocked || GlobalStates.screensaverActive
    }

    Connections {
        target: AutoBrightness
        function onBrightnessApplied(level) {
            Brightness.syncBacklightBrightness(level)
        }
    }

    // Force initialization of some singletons
    Component.onCompleted: {
        Appearance.themeLoader.filePath = Directories.generatedMaterialThemePath
        FirstRunExperience.load()
        Cliphist.refresh()
        Idle.init();
        FocusOnOpen.init()
        NightLight.load()
        SuspendFader.start()
        syncHyprlandBlurRule()
    }

    LazyLoader { active: enableBar; component: Bar {} }
    LazyLoader { active: enableCheatsheet; component: Cheatsheet {} }
    LazyLoader { active: enableDock && Config.options.dock.enabled; component: Dock {} }
    LazyLoader { active: enableNotificationPopup; component: NotificationPopup {} }
    LazyLoader { active: enableOnScreenDisplayBrightness; component: OnScreenDisplayBrightness {} }
    LazyLoader { active: enableOnScreenDisplayVolume; component: OnScreenDisplayVolume {} }
    LazyLoader { active: enableOverview; component: Overview {} }
    LazyLoader { active: enablePolkit; component: Polkit {} }
    LazyLoader { active: enableReloadPopup; component: ReloadPopup {} }
    LazyLoader { active: enableBatteryPopup; component: BatteryPopup {} }
    // The countdown border is only of any use while the countdown runs, so it
    // is not loaded - and its layer surfaces are not created - before that.
    LazyLoader { active: enableCriticalBatteryOverlay && Battery.criticalActionWanted; component: CriticalBatteryOverlay {} }
    LazyLoader { active: enableScreenCorners; component: ScreenCorners {} }
    LazyLoader { active: enableSession; component: Session {} }
    LazyLoader { active: enableDashboard; component: Dashboard {} }
    LazyLoader { active: enableWallSelector; component: WallpaperSelector {} }
    LazyLoader { active: enableBackground; component: Background {} }
    LazyLoader { active: enableCornerPopup; component: CornerPopup {} }
    LazyLoader { active: GlobalStates.screenLocked; component: Lock {}}
    LazyLoader { active: GlobalStates.screensaverActive; component: Screensaver {} }
}
