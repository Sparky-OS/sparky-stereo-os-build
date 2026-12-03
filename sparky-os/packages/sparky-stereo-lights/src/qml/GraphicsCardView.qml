// SPDX-FileCopyrightText: 2026 Daniel Ramos (Capitain Jack)
// SPDX-License-Identifier: GPL-2.0-or-later

import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as QQC2
import org.kde.plasma.components as PlasmaComponents3
import org.kde.plasma.extras as PlasmaExtras
import org.kde.kirigami as Kirigami

// The Graphics card job's pop-up: each card LACT reports, LACT's profiles, and LACT itself
ColumnLayout {
    id: view

    required property LactCard card
    readonly property bool ready: card.state === "ready"

    spacing: Kirigami.Units.largeSpacing

    GraphicsCardStatus {
        id: words
        card: view.card
    }

    RowLayout {
        Layout.fillWidth: true
        visible: view.ready
        PlasmaComponents3.Label {
            Layout.fillWidth: true
            elide: Text.ElideRight
            text: view.card.cards.length === 0 ? i18nd("plasma_applet_org.sparky.stereo.lights", "LACT found no graphics card.") : "LACT"
        }
        PlasmaComponents3.ToolButton {
            icon.name: "window-new"
            text: i18nd("plasma_applet_org.sparky.stereo.lights", "Open LACT")
            display: QQC2.AbstractButton.IconOnly
            onClicked: view.card.openLact()
            PlasmaComponents3.ToolTip { text: i18nd("plasma_applet_org.sparky.stereo.lights", "Open LACT") }
        }
    }

    PlasmaExtras.PlaceholderMessage {
        Layout.fillWidth: true
        Layout.fillHeight: true
        visible: view.card.state === "notRunning"
        iconName: "io.github.ilya_zlobintsev.LACT"
        text: i18nd("plasma_applet_org.sparky.stereo.lights", "LACT's service is not running.")
        explanation: i18nd("plasma_applet_org.sparky.stereo.lights", "Start it to see your graphics card here. The system asks for an administrator's password.")
        helpfulAction: QQC2.Action {
            icon.name: "media-playback-start"
            text: i18nd("plasma_applet_org.sparky.stereo.lights", "Start LACT's service")
            onTriggered: view.card.startService()
        }
    }
    PlasmaExtras.PlaceholderMessage {
        Layout.fillWidth: true
        Layout.fillHeight: true
        visible: view.card.state === "noAccess"
        iconName: "io.github.ilya_zlobintsev.LACT"
        text: i18nd("plasma_applet_org.sparky.stereo.lights", "This account cannot reach LACT's service.")
        explanation: i18nd("plasma_applet_org.sparky.stereo.lights", "LACT's service answers the members of the group %1. An administrator can add this account to that group, or name another group in LACT's settings (/etc/lact/config.yaml, admin_group).", view.card.socketGroup)
    }
    ColumnLayout {
        Layout.fillWidth: true
        Layout.fillHeight: true
        visible: view.card.state === "connecting"
        Item { Layout.fillHeight: true }
        PlasmaComponents3.BusyIndicator {
            Layout.alignment: Qt.AlignHCenter
        }
        PlasmaComponents3.Label {
            Layout.fillWidth: true
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.Wrap
            text: i18nd("plasma_applet_org.sparky.stereo.lights", "Connecting to LACT's service…")
        }
        Item { Layout.fillHeight: true }
    }

    // each card: its name, and its temperature, fan and power against the limit, as LACT reads them
    Repeater {
        model: view.ready ? view.card.cards : []
        delegate: ColumnLayout {
            required property var modelData
            Layout.fillWidth: true
            spacing: Kirigami.Units.smallSpacing
            PlasmaExtras.Heading {
                Layout.fillWidth: true
                level: 4
                wrapMode: Text.Wrap
                text: modelData.name
            }
            GridLayout {
                columns: 2
                columnSpacing: Kirigami.Units.largeSpacing
                PlasmaComponents3.Label {
                    visible: words.temperature(modelData).length > 0
                    opacity: 0.7
                    text: i18nd("plasma_applet_org.sparky.stereo.lights", "Temperature")
                }
                PlasmaComponents3.Label {
                    visible: words.temperature(modelData).length > 0
                    text: words.temperature(modelData)
                }
                PlasmaComponents3.Label {
                    visible: words.fan(modelData).length > 0
                    opacity: 0.7
                    text: i18nd("plasma_applet_org.sparky.stereo.lights", "Fan")
                }
                PlasmaComponents3.Label {
                    visible: words.fan(modelData).length > 0
                    text: words.fan(modelData)
                }
                PlasmaComponents3.Label {
                    visible: words.power(modelData).length > 0
                    opacity: 0.7
                    text: i18nd("plasma_applet_org.sparky.stereo.lights", "Power")
                }
                PlasmaComponents3.Label {
                    visible: words.power(modelData).length > 0
                    text: words.power(modelData)
                }
            }
        }
    }

    // LACT's profiles by name; "Default" is LACT's own default profile (no name)
    PlasmaExtras.Heading {
        level: 4
        visible: view.ready && view.card.cards.length > 0
        text: i18nd("plasma_applet_org.sparky.stereo.lights", "Profiles")
    }
    PlasmaComponents3.RadioButton {
        Layout.fillWidth: true
        visible: view.ready && view.card.cards.length > 0
        text: i18nd("plasma_applet_org.sparky.stereo.lights", "Default")
        checked: view.card.currentProfile.length === 0
        onToggled: {
            view.card.setProfile("");
            checked = Qt.binding(() => view.card.currentProfile.length === 0);
        }
    }
    Repeater {
        model: view.ready && view.card.cards.length > 0 ? view.card.profiles : []
        delegate: PlasmaComponents3.RadioButton {
            required property string modelData
            Layout.fillWidth: true
            text: modelData
            checked: view.card.currentProfile === modelData
            onToggled: {
                view.card.setProfile(modelData);
                checked = Qt.binding(() => view.card.currentProfile === modelData);
            }
        }
    }
    PlasmaComponents3.Label {
        Layout.fillWidth: true
        visible: view.ready && view.card.autoSwitch
        wrapMode: Text.Wrap
        opacity: 0.7
        text: i18nd("plasma_applet_org.sparky.stereo.lights", "LACT switches profiles by its own rules. Choosing one here turns that off, as in LACT.")
    }
    PlasmaComponents3.Label {
        Layout.fillWidth: true
        visible: view.card.problem.length > 0
        wrapMode: Text.Wrap
        color: Kirigami.Theme.negativeTextColor
        text: view.card.problem
    }
    Item {
        Layout.fillHeight: true
        visible: view.ready
    }
}
