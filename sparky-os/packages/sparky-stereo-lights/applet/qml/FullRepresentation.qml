// SPDX-FileCopyrightText: 2026 Daniel Ramos (Capitain Jack)
// SPDX-License-Identifier: GPL-2.0-or-later

import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as QQC2
import org.kde.plasma.components as PlasmaComponents3
import org.kde.plasma.extras as PlasmaExtras
import org.kde.kirigami as Kirigami

PlasmaExtras.Representation {
    id: full

    property var lights
    readonly property bool ready: lights.state === "ready"

    Layout.minimumWidth: Kirigami.Units.gridUnit * 18
    Layout.minimumHeight: Kirigami.Units.gridUnit * 12
    Component.onCompleted: lights.refresh()

    // The tray titles the pop-up with the entry's name already; the heading says what OpenRGB reports, and opens OpenRGB
    header: PlasmaExtras.PlasmoidHeading {
        visible: full.ready
        RowLayout {
            anchors.fill: parent
            PlasmaComponents3.Label {
                Layout.fillWidth: true
                elide: Text.ElideRight
                text: full.lights.deviceCount === 0 ? i18n("OpenRGB found no lights on this computer.")
                                                    : i18np("OpenRGB, %1 device", "OpenRGB, %1 devices", full.lights.deviceCount)
            }
            PlasmaComponents3.ToolButton {
                visible: full.ready
                icon.name: "window-new"
                text: i18n("Open OpenRGB")
                display: QQC2.AbstractButton.IconOnly
                onClicked: full.lights.openOpenRgb()
                PlasmaComponents3.ToolTip { text: i18n("Open OpenRGB") }
            }
        }
    }

    contentItem: ColumnLayout {
        spacing: Kirigami.Units.largeSpacing

        // OpenRGB out of reach: say which way, and offer the one thing to do
        PlasmaExtras.PlaceholderMessage {
            Layout.fillWidth: true
            Layout.fillHeight: true
            visible: full.lights.state === "notRunning"
            iconName: "org.openrgb.OpenRGB"
            text: i18n("OpenRGB is not running.")
            explanation: i18n("Start it to choose your lights here.")
            helpfulAction: QQC2.Action {
                icon.name: "media-playback-start"
                text: i18n("Start OpenRGB")
                onTriggered: full.lights.startOpenRgb()
            }
        }
        PlasmaExtras.PlaceholderMessage {
            Layout.fillWidth: true
            Layout.fillHeight: true
            visible: full.lights.state === "noServer"
            iconName: "org.openrgb.OpenRGB"
            text: i18n("OpenRGB is running without its SDK server.")
            explanation: i18n("Start its server in OpenRGB's SDK Server tab, or open OpenRGB from its own icon by the clock.")
        }
        ColumnLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            visible: full.lights.state === "starting" || full.lights.state === "connecting"
            Item { Layout.fillHeight: true }
            PlasmaComponents3.BusyIndicator {
                Layout.alignment: Qt.AlignHCenter
            }
            PlasmaComponents3.Label {
                Layout.fillWidth: true
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.Wrap
                text: full.lights.state === "starting" ? i18n("Starting OpenRGB…") : i18n("Connecting to OpenRGB…")
            }
            Item { Layout.fillHeight: true }
        }

        // OpenRGB reached: the lights and the profiles saved in OpenRGB
        PlasmaComponents3.Switch {
            visible: full.ready && full.lights.deviceCount > 0
            text: i18n("Lights on")
            checked: full.lights.lightsOn
            enabled: full.lights.lightsOn || full.lights.canTurnOn
            onToggled: {
                full.lights.setLightsOn(checked);
                checked = Qt.binding(() => full.lights.lightsOn);
            }
        }
        PlasmaComponents3.Label {
            Layout.fillWidth: true
            visible: full.ready && full.lights.deviceCount > 0 && !full.lights.lightsOn && !full.lights.canTurnOn
            wrapMode: Text.Wrap
            opacity: 0.7
            text: i18n("Choose a profile to turn the lights on.")
        }
        // Without lights, saving a profile cannot help: the heading says so already, profiles show only if some exist
        PlasmaExtras.Heading {
            level: 4
            visible: full.ready && (full.lights.deviceCount > 0 || full.lights.profiles.length > 0)
            text: i18n("Profiles")
        }
        PlasmaComponents3.Label {
            Layout.fillWidth: true
            visible: full.ready && full.lights.deviceCount > 0 && full.lights.profiles.length === 0
            wrapMode: Text.Wrap
            opacity: 0.7
            text: i18n("No profiles saved in OpenRGB yet. Save one in OpenRGB to choose it here.")
        }
        Repeater {
            model: full.ready ? full.lights.profiles : []
            delegate: PlasmaComponents3.RadioButton {
                required property string modelData
                Layout.fillWidth: true
                text: modelData
                checked: full.lights.activeProfile === modelData
                onToggled: {
                    full.lights.loadProfile(modelData);
                    checked = Qt.binding(() => full.lights.activeProfile === modelData);
                }
            }
        }
        PlasmaComponents3.Label {
            Layout.fillWidth: true
            visible: full.lights.problem.length > 0
            wrapMode: Text.Wrap
            color: Kirigami.Theme.negativeTextColor
            text: full.lights.problem
        }
        Item {
            Layout.fillHeight: true
            visible: full.ready
        }
    }
}
