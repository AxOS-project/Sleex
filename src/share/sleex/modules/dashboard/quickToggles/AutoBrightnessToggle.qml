import QtQuick
import qs.modules.common
import SleexUiKit.Widgets

QuickToggleButton {
    id: autoBrightnessButton
    toggled: Config.options.display.autoBrightness
    buttonIcon: toggled ? "brightness_auto" : "brightness_medium"
    onClicked: {
        Config.options.display.autoBrightness = !Config.options.display.autoBrightness
    }

    StyledToolTip {
        text: qsTr("Auto Brightness")
    }
}
