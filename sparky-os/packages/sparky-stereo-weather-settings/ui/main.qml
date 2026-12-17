// SPDX-License-Identifier: GPL-3.0-or-later
// SPDX-FileCopyrightText: 2026 Daniel Campos Ramos
import QtQuick
import QtQuick.Controls as Controls
import QtQuick.Layouts
import org.kde.kcmutils as KCM
import org.kde.kirigami as Kirigami
import org.sparky.spaceweather

KCM.SimpleKCM {
    id: page
    function tr(source) { return i18nd("kcm_sparkystereo_weather", source) }
    readonly property string photoreal: tr("Photoreal")
    readonly property string realWeather: "Sparky Stereo Real Weather"
    readonly property string machineLabel: kcm.machineLook === "RealWeather" ? realWeather
        : kcm.machineLook === "Photoreal" ? photoreal : tr("Icon Theme")

    component SettingBox: Controls.ComboBox {
        required property string key
        textRole: "label"
        valueRole: "value"
        currentIndex: indexOfValue(kcm.values[key])
        onActivated: kcm.change(key, currentValue)
    }

    Kirigami.FormLayout {
        SettingBox {
            objectName: "weatherLook"
            Kirigami.FormData.label: page.tr("Look")
            key: "Look"
            model: [
                {value: "Auto", label: page.tr("Automatic")},
                {value: "IconTheme", label: page.tr("Icon Theme")},
                {value: "Vector", label: page.tr("Vector")},
                {value: "Photoreal", label: page.photoreal},
                {value: "RealWeather", label: page.realWeather}
            ]
        }
        SettingBox {
            objectName: "weatherHardware"
            Kirigami.FormData.label: page.tr("Automatic uses")
            key: "HardwareLook"
            model: [
                {value: "", label: i18nd("kcm_sparkystereo_weather", "Machine choice (%1)", page.machineLabel)},
                {value: "Photoreal", label: page.photoreal},
                {value: "RealWeather", label: page.realWeather}
            ]
        }
        SettingBox {
            objectName: "weatherPanel"
            Kirigami.FormData.label: page.tr("Panel icon")
            key: "PanelIcon"
            model: [
                {value: "Colour", label: page.tr("Colour")},
                {value: "OneColour", label: page.tr("One Colour")}
            ]
        }
        SettingBox {
            objectName: "weatherShade"
            Kirigami.FormData.label: page.tr("Shade")
            key: "Shade"
            model: [
                {value: "Present", label: page.tr("Present")},
                {value: "Darker", label: page.tr("Darker")}
            ]
        }
        Controls.CheckBox {
            objectName: "weatherAnimation"
            text: page.tr("Animate on hover")
            checked: kcm.values["Animation"] === "true"
            onToggled: kcm.change("Animation", checked ? "true" : "false")
        }
        RowLayout {
            Kirigami.FormData.label: page.tr("Preview")
            Repeater {
                model: ["weather-clear", "weather-clear-night"]
                Kirigami.Icon {
                    required property string modelData
                    source: modelData
                    Layout.preferredWidth: Kirigami.Units.iconSizes.large
                    Layout.preferredHeight: Kirigami.Units.iconSizes.large
                    weatherTheme: true
                    weatherHovered: hover.hovered
                    HoverHandler { id: hover }
                }
            }
        }
        // Space weather (queue row 857): NOAA's global aurora forecast, the place looked up on this computer
        Item {
            Kirigami.FormData.isSection: true
            Kirigami.FormData.label: page.tr("Space weather")
        }
        Controls.CheckBox {
            id: auroraBox
            objectName: "spaceWeatherEnabled"
            readonly property string look: kcm.values["Look"] === "Auto" ? (kcm.values["HardwareLook"] || kcm.machineLook) : kcm.values["Look"]
            text: page.tr("Show the aurora over the weather widgets' place")
            checked: kcm.values["SpaceWeather/Enabled"] === "" ? look === "RealWeather" : kcm.values["SpaceWeather/Enabled"] === "true"
            onToggled: kcm.change("SpaceWeather/Enabled", checked ? "true" : "false")
        }
        // The Sun's state in the clear-day icon of the Real Weather look (row 857, continuation 3): follows the look as the
        // aurora's switch does, the person's choice wins
        Controls.CheckBox {
            id: sunBox
            objectName: "spaceWeatherSun"
            readonly property bool shown: checked && auroraBox.look === "RealWeather"
            text: page.tr("Show the Sun's activity in the clear-day icon")
            checked: kcm.values["SpaceWeather/Sun"] === "" ? auroraBox.look === "RealWeather" : kcm.values["SpaceWeather/Sun"] === "true"
            onToggled: kcm.change("SpaceWeather/Sun", checked ? "true" : "false")
        }
        SettingBox {
            objectName: "spaceWeatherLevel"
            Kirigami.FormData.label: page.tr("Aurora from")
            key: "SpaceWeather/Level"
            model: [
                {value: "10", label: page.tr("10 %, the lowest level on NOAA's aurora map")},
                {value: "50", label: page.tr("50 % on NOAA's aurora map")},
                {value: "90", label: page.tr("90 % on NOAA's aurora map")}
            ]
        }
        SettingBox {
            objectName: "spaceWeatherRefresh"
            Kirigami.FormData.label: page.tr("Update")
            key: "SpaceWeather/Refresh"
            model: [
                {value: "Hourly", label: page.tr("Every hour, or sooner when the forecast runs out")},
                {value: "Quarter", label: page.tr("Every 15 minutes")},
                {value: "Manual", label: page.tr("Only when I press Update now")}
            ]
        }
        Controls.CheckBox {
            objectName: "spaceWeatherMetered"
            text: page.tr("Also download on a metered connection")
            checked: kcm.values["SpaceWeather/Metered"] === "true"
            onToggled: kcm.change("SpaceWeather/Metered", checked ? "true" : "false")
        }
        SpaceWeatherStatus {
            id: spaceStatus
        }
        ColumnLayout {
            Kirigami.FormData.label: page.tr("Status")
            Layout.maximumWidth: Kirigami.Units.gridUnit * 28
            Controls.Label {
                objectName: "spaceWeatherStatus"
                Layout.fillWidth: true
                wrapMode: Text.Wrap
                text: spaceStatus.text
            }
            Controls.Label {
                objectName: "spaceWeatherReason"
                Layout.fillWidth: true
                visible: text.length > 0
                wrapMode: Text.Wrap
                text: spaceStatus.reason
            }
            Controls.Button {
                objectName: "spaceWeatherUpdateNow"
                text: page.tr("Update now")
                icon.name: "view-refresh"
                enabled: spaceStatus.enabled
                onClicked: spaceStatus.updateNow()
            }
        }
        Kirigami.InlineMessage {
            Layout.fillWidth: true
            visible: spaceStatus.lastError.length > 0
            text: spaceStatus.lastError
            type: Kirigami.MessageType.Error
        }
        Controls.Label {
            objectName: "spaceWeatherSent"
            Layout.maximumWidth: Kirigami.Units.gridUnit * 28
            wrapMode: Text.Wrap
            // what is downloaded with the switches as they are; with nothing on, what switching on would download (the status
            // line says that nothing is downloaded now). The X-ray class every ten minutes only where the look shows the Sun.
            text: {
                const refresh = kcm.values["SpaceWeather/Refresh"]
                const none = !auroraBox.checked && !sunBox.shown
                const parts = []
                if (auroraBox.checked || none) {
                    parts.push(refresh === "Quarter" ? page.tr("This computer downloads NOAA's global aurora forecast, the same file for everyone: about 160 KB each time it has changed, at most about 15 MB a day.")
                               : refresh === "Manual" ? page.tr("This computer downloads NOAA's global aurora forecast, the same file for everyone, only when you press Update now: about 160 KB.")
                               : page.tr("This computer downloads NOAA's global aurora forecast, the same file for everyone: about 160 KB each time it has changed, at most about 10 MB a day."))
                }
                if (sunBox.shown || none) {
                    parts.push(refresh === "Manual" ? page.tr("The Sun's X-ray class, the same file for everyone, is downloaded only when you press Update now: about 1 KB with its headers.")
                               : page.tr("The Sun's X-ray class, the same file for everyone, is downloaded every ten minutes: about 1 KB each time with its headers, at most about 160 KB a day, plus a few kilobytes each time to open the secure connection."))
                } else {
                    parts.push(page.tr("It also downloads the Sun's X-ray class with each forecast, about 1 KB with its headers."))
                }
                parts.push(page.tr("Your place is looked up on this computer and is never sent. Each request shows NOAA your internet address and the name of this program."))
                return parts.join(" ")
            }
        }
        Controls.Label {
            objectName: "spaceWeatherCredits"
            Layout.maximumWidth: Kirigami.Units.gridUnit * 28
            wrapMode: Text.Wrap
            font: Kirigami.Theme.smallFont
            text: page.tr("Aurora forecast: NOAA Space Weather Prediction Center, from the OVATION Prime model by P. Newell and co-workers (Johns Hopkins University Applied Physics Laboratory), real-time version by NOAA NCEI and SWPC. X-ray class: NOAA Space Weather Prediction Center, from the GOES satellites.")
        }
        Kirigami.InlineMessage {
            visible: kcm.error.length > 0
            text: kcm.error
            type: Kirigami.MessageType.Error
        }
    }
}
